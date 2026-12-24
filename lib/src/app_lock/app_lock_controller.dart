import 'dart:async';

import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/biometric_auth.dart';
import 'package:flutchat/src/app_lock/lock_policy.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;

/// Stan blokady aplikacji.
enum AppLockStatus {
  /// Zapis blokady jeszcze się czyta: treść zakryta, bo nie wiadomo, czy jest kod.
  checking,

  /// Treść dostępna (blokada wyłączona albo kod wpisany).
  unlocked,

  /// Trzeba wpisać kod.
  locked,
}

/// Wynik próby odblokowania.
sealed class UnlockResult {
  const UnlockResult();
}

final class Unlocked extends UnlockResult {
  const Unlocked();
}

/// Zły kod; [retryAt] niepuste, gdy kolejna próba dopiero po przerwie.
final class WrongPin extends UnlockResult {
  const WrongPin({required this.failures, this.retryAt});

  final int failures;
  final DateTime? retryAt;
}

/// Przerwa po błędnych próbach jeszcze trwa; kod nie był sprawdzany.
final class MustWait extends UnlockResult {
  const MustWait(this.retryAt);

  final DateTime retryAt;
}

/// Blokada aplikacji kodem PIN (PRF-08), jedna dla całego urządzenia.
///
/// Zasady jak w aplikacji mobilnej Rocket.Chat (`localAuthentication.ts`,
/// `ScreenLockConfigView`, `Force_Screen_Lock*` w `getSettings.ts`):
/// * po starcie aplikacja jest zablokowana, jeśli kod jest ustawiony;
/// * blokuje się po wybranym czasie w tle albo bez użycia (0: od razu po wyjściu z aplikacji);
/// * serwer z `Force_Screen_Lock` wymusza blokadę: nie da się jej wyłączyć, a bez kodu trzeba
///   go ustawić; `Force_Screen_Lock_After` (> 0) skraca czas blokady. Gdy serwer przestanie
///   wymagać, blokada zostaje włączona, jak w oryginale;
/// * przy kilku kontach obowiązuje najsurowszy wymóg.
///
/// Inaczej niż w oryginale przerwa po błędnych próbach rośnie i przetrwa ponowne uruchomienie.
class AppLockController extends ChangeNotifier {
  AppLockController({
    required this._store,
    DateTime Function()? clock,
    this._iterations = pinIterations,
    this.biometrics,
  }) : _clock = clock ?? DateTime.now;

  /// Odcisk palca albo twarz (`local_auth`); null, gdy platforma ich nie ma (Linux, web).
  final BiometricAuth? biometrics;

  final AppLockStore _store;
  final DateTime Function() _clock;
  final int _iterations;

  AppLockStatus _status = AppLockStatus.checking;
  AppLockRecord? _record;
  bool _available = false;
  bool _corrupted = false;
  bool _unreadable = false;
  Future<bool>? _reading;

  /// Licznik złych prób jest tylko w pamięci, bo zapis się nie udał: do udanego zapisu
  /// kolejne sprawdzenie czeka co najmniej [unsavedPause] (restart zerowałby licznik).
  bool _unsaved = false;
  LockRequirement _requirement = const LockRequirement();
  Map<String, ServerLockRule> _rules = const {};
  bool _busy = false;
  bool _disposed = false;

  /// Ostatnie użycie i przejście w tło: zegar urządzenia oraz zegar monotoniczny, żeby
  /// przestawienie zegara nie wydłużało czasu do blokady (liczy się dłuższy z pomiarów).
  DateTime _lastActivity = DateTime.now();
  final _sinceActivity = Stopwatch()..start();
  DateTime? _backgroundAt;
  final _sinceBackground = Stopwatch();
  Timer? _idleTimer;

  final _pending = <VoidCallback>[];

  static const _recheck = Duration(seconds: 15);

  /// Najkrótsza przerwa po złym kodzie, którego licznika nie udało się zapisać.
  static const unsavedPause = Duration(seconds: 30);

  AppLockStatus get status => _status;

  /// Bieżący czas według zegara blokady (odliczanie przerwy na ekranie).
  DateTime get now => _clock();

  /// Treść zakryta: blokada albo jeszcze nie wiadomo.
  bool get isLocked => _status != AppLockStatus.unlocked;

  /// Kod jest ustawiony.
  bool get enabled => _record != null || _corrupted || _unreadable;

  /// Magazyn haseł pozwala włączyć blokadę.
  bool get available => _available;

  /// Zapis blokady jest uszkodzony: odblokować da się tylko przez „Nie pamiętam kodu”.
  bool get corrupted => _corrupted;

  /// Magazynu haseł nie dało się odczytać: treść zakryta do udanego [retryRead].
  bool get unreadable => _unreadable;

  /// Ostatnia zła próba jest policzona tylko w pamięci (zapis licznika się nie udał).
  bool get counterUnsaved => _unsaved;

  /// Wybrany czas blokady w sekundach.
  int get chosenTimeout => _record?.timeoutSeconds ?? defaultLockTimeout;

  /// Czas blokady po uwzględnieniu wymogów serwerów.
  int get timeout => _requirement.effectiveTimeout(chosenTimeout);

  LockRequirement get requirement => _requirement;

  /// Serwer wymaga blokady, a kodu nie ma: trzeba go ustawić, zanim pokaże się treść.
  bool get needsSetup =>
      _status != AppLockStatus.checking &&
      _requirement.forced &&
      _available &&
      !enabled;

  /// Kolejne błędne próby.
  int get failures => _record?.failures ?? 0;

  /// Odblokowanie odciskiem palca albo twarzą jest włączone.
  bool get biometricEnabled =>
      biometrics != null && (_record?.biometric ?? false);

  /// Od kiedy wolno spróbować znowu; null: od razu.
  DateTime? get retryAt {
    final record = _record;
    final last = record?.lastFailure;
    if (record == null || last == null) return null;
    var delay = retryDelay(record.failures);
    if (_unsaved && delay < unsavedPause) delay = unsavedPause;
    if (delay == Duration.zero) return null;
    final now = _clock();
    if (last.isAfter(now)) {
      // Zegar cofnięty po złej próbie: przerwa od teraz, a nie od czasu z przyszłości
      // (inaczej trwałaby, aż zegar dogoni, np. latami).
      final next = record.copyWith(lastFailure: () => now);
      _record = next;
      unawaited(_save(next));
      return now.add(delay);
    }
    final at = last.add(delay);
    return at.isAfter(now) ? at : null;
  }

  /// Wczytuje zapis. Do końca treść jest zakryta.
  Future<void> load() async {
    _available = await _store.available;
    await _readRecord();
    if (_disposed) return;
    _status = enabled ? AppLockStatus.locked : AppLockStatus.unlocked;
    _touch();
    _flushIfUnlocked();
    notifyListeners();
  }

  /// Ponawia odczyt magazynu, którego nie dało się odczytać ([unreadable]): przycisk
  /// „Spróbuj ponownie” i powrót aplikacji na wierzch. Prawda, gdy odczyt się udał. Treść
  /// zostaje zakryta, dopóki nie wiadomo, czy jest kod; po odczycie z kodem trzeba go wpisać.
  Future<bool> retryRead() {
    if (!_unreadable) return Future.value(true);
    return _reading ??= _retryRead().whenComplete(() => _reading = null);
  }

  Future<bool> _retryRead() async {
    await _readRecord();
    if (_disposed) return false;
    if (_unreadable) {
      notifyListeners();
      return false;
    }
    if (!enabled && _status == AppLockStatus.locked) {
      _status = AppLockStatus.unlocked;
      _touch();
    }
    notifyListeners();
    _flushIfUnlocked();
    return true;
  }

  Future<void> _readRecord() async {
    try {
      _record = await _store.read();
      _unreadable = false;
      _corrupted = false;
    } on AppLockStoreCorrupted {
      _corrupted = true;
      _unreadable = false;
    } on AppLockStoreUnreadable {
      _unreadable = true;
    }
  }

  /// Czy treść powiadomień ma być ukryta: aplikacja zablokowana albo zablokuje się, gdy
  /// użytkownik do niej wróci.
  bool get hidesContent => isLocked || (enabled && _expired());

  /// Wykonuje [action] od razu albo po odblokowaniu (linki, kliknięte powiadomienia).
  void whenUnlocked(VoidCallback action) {
    if (!isLocked && !needsSetup) return action();
    _pending.add(action);
  }

  /// Ręczna blokada (menu, skrót).
  void lockNow() {
    if (!enabled || _status == AppLockStatus.locked) return;
    _status = AppLockStatus.locked;
    _idleTimer?.cancel();
    notifyListeners();
  }

  /// Użycie aplikacji (dotyk, mysz, klawiatura): odlicza czas bez użycia od nowa.
  void reportActivity() {
    if (_status != AppLockStatus.unlocked) return;
    // Po uśpieniu komputera licznik czasu jeszcze nie zadziałał (stoi razem z zegarem
    // monotonicznym), więc pierwszy ruch nie może liczyć od nowa.
    if (enabled && _expired()) return _lock();
    _touch();
  }

  /// Zmiana stanu aplikacji z systemu.
  void lifecycleChanged(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (_unreadable) unawaited(retryRead());
        final wasAway = _backgroundAt != null;
        if (enabled && _status == AppLockStatus.unlocked && _expired()) {
          _lock();
        }
        _backgroundAt = null;
        _sinceBackground
          ..stop()
          ..reset();
        if (wasAway && _status == AppLockStatus.unlocked) _touch();
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        if (_backgroundAt != null) return;
        _backgroundAt = _clock();
        _sinceBackground
          ..reset()
          ..start();
        if (enabled && timeout == 0) _lock();
      // Android: „wstecz” zamknęło okno, a silnik (jeden na proces) działa dalej. Powrót to
      // dla użytkownika nowe uruchomienie, więc z blokadą, bez czekania na jej czas.
      case AppLifecycleState.detached:
        if (enabled && _status == AppLockStatus.unlocked) _lock();
      case AppLifecycleState.inactive:
        break;
    }
  }

  /// Wymogi serwerów otwartych kont (klucz konta → ustawienia).
  void setServerRules(Map<String, ServerLockRule> rules) {
    if (mapEquals(rules, _rules)) return;
    _rules = Map.unmodifiable(rules);
    final next = LockRequirement.combine(_rules);
    if (next == _requirement) return;
    _requirement = next;
    _scheduleIdle();
    notifyListeners();
    _flushIfUnlocked();
  }

  /// Próba odblokowania kodem [pin].
  Future<UnlockResult> unlock(String pin) async {
    if (_record == null || _busy) {
      return WrongPin(failures: failures, retryAt: retryAt);
    }
    _busy = true;
    try {
      // Najpierw licznik z magazynu: inna karta albo kopia programu mogła już policzyć
      // złe próby, a jej licznik w pamięci nie dodaje nam darmowych prób.
      await _syncCounter();
      if (_disposed) return const Unlocked();
      final wait = retryAt;
      if (wait != null) {
        notifyListeners();
        return MustWait(wait);
      }
      final record = _record!;
      final ok = isValidPin(pin) && await record.pin.matches(pin);
      if (_disposed) return const Unlocked();
      if (!ok) {
        final next = record.copyWith(
          failures: record.failures + 1,
          lastFailure: _clock,
        );
        _record = next;
        _unsaved = !await _save(next);
        notifyListeners();
        return WrongPin(failures: next.failures, retryAt: retryAt);
      }
      if (record.failures > 0 || _unsaved) {
        final next = record.copyWith(failures: 0, lastFailure: () => null);
        _record = next;
        await _save(next);
        _unsaved = false;
      }
      _status = AppLockStatus.unlocked;
      _touch();
      notifyListeners();
      _flushIfUnlocked();
      return const Unlocked();
    } finally {
      _busy = false;
    }
  }

  /// Odblokowanie po udanym sprawdzeniu odcisku palca albo twarzy ([biometrics]). Tylko
  /// przy włączonej opcji i czytelnym zapisie kodu. Licznik złych kodów zostaje: zeruje go
  /// wyłącznie poprawny kod, bo odcisk dopisany w systemie (przez kogoś, kto zna kod
  /// urządzenia) nie może dawać nowych prób zgadywania kodu aplikacji. Fałsz, gdy nie
  /// odblokowano.
  bool unlockWithBiometrics() {
    if (_status != AppLockStatus.locked ||
        _record == null ||
        !biometricEnabled ||
        _corrupted ||
        _unreadable) {
      return false;
    }
    _status = AppLockStatus.unlocked;
    _touch();
    notifyListeners();
    _flushIfUnlocked();
    return true;
  }

  /// Włącza albo wyłącza odblokowanie odciskiem palca lub twarzą (włączenie po sprawdzeniu
  /// kodu i odcisku przez wołającego).
  Future<void> setBiometric({required bool enabled}) async {
    final record = _record;
    if (record == null || record.biometric == enabled) return;
    if (enabled && biometrics == null) return;
    final next = record.copyWith(biometric: enabled);
    await _store.write(next);
    if (_disposed) return;
    _record = next;
    notifyListeners();
  }

  /// Sprawdza [pin] bez odblokowania i bez liczenia prób (zmiana i wyłączenie kodu w
  /// odblokowanej aplikacji).
  Future<bool> verify(String pin) async {
    final record = _record;
    if (record == null || !isValidPin(pin)) return false;
    return record.pin.matches(pin);
  }

  /// Ustawia nowy kod (włącza blokadę albo zmienia kod). Aplikacja zostaje odblokowana.
  Future<void> setPin(String pin, {int? timeoutSeconds}) async {
    if (!isValidPin(pin)) throw ArgumentError('zły kod');
    if (!_available) throw StateError('brak magazynu haseł');
    final record = AppLockRecord(
      pin: await PinHash.create(pin, iterations: _iterations),
      timeoutSeconds: timeoutSeconds ?? chosenTimeout,
      // Zmiana kodu zostawia wybór odcisku palca; nowy kod zaczyna bez niego.
      biometric: _record?.biometric ?? false,
    );
    await _store.write(record);
    if (_disposed) return;
    _record = record;
    _corrupted = false;
    _unreadable = false;
    _unsaved = false;
    if (_status == AppLockStatus.checking) _status = AppLockStatus.unlocked;
    _touch();
    notifyListeners();
    _flushIfUnlocked();
  }

  /// Nowy czas blokady.
  Future<void> setTimeout(int seconds) async {
    final record = _record;
    if (record == null || record.timeoutSeconds == seconds) return;
    final next = record.copyWith(timeoutSeconds: seconds);
    await _store.write(next);
    _record = next;
    _scheduleIdle();
    notifyListeners();
  }

  /// Wyłącza blokadę (po sprawdzeniu kodu przez wołającego). Nie, gdy serwer jej wymaga.
  Future<bool> disable() async {
    if (_requirement.forced) return false;
    await _store.delete();
    _record = null;
    _corrupted = false;
    // Blokada mogła zadziałać w trakcie (wyjście z aplikacji przy „od razu”); bez kodu
    // nie byłoby czym jej zdjąć.
    if (_status == AppLockStatus.locked) _status = AppLockStatus.unlocked;
    _idleTimer?.cancel();
    notifyListeners();
    _flushIfUnlocked();
    return true;
  }

  /// Po „Nie pamiętam kodu” i wylogowaniu wszystkich kont: kod usunięty, aplikacja
  /// otwarta (bez kont nie ma czego chronić). Odłożone akcje przepadają: dotyczyły kont.
  Future<void> reset() async {
    _pending.clear();
    await _store.delete();
    _record = null;
    _corrupted = false;
    _unreadable = false;
    _unsaved = false;
    _status = AppLockStatus.unlocked;
    _idleTimer?.cancel();
    _touch();
    notifyListeners();
  }

  /// Dociąga licznik złych prób z magazynu (większy wygrywa, późniejsza próba wygrywa).
  /// Gdy wcześniejszy zapis licznika się nie udał, najpierw próbuje go zapisać jeszcze raz.
  Future<void> _syncCounter() async {
    final current = _record;
    if (current == null) return;
    if (_unsaved) {
      if (!await _save(current)) return;
      _unsaved = false;
    }
    final AppLockRecord? stored;
    try {
      stored = await _store.read();
    } on Object catch (error) {
      // Bez odczytu liczy się licznik w pamięci (nie mniejszy niż zapisany przez nas).
      debugPrint('Blokada: odczyt licznika (${error.runtimeType})');
      return;
    }
    // Kod wyłączony gdzie indziej: zostaje nasz zapis (ostrożniej, niż otworzyć bez kodu).
    if (stored == null || _disposed) return;
    final mine = _record ?? current;
    if (!_sameHash(stored.pin, mine.pin)) {
      // Kod zmieniony w innym oknie: obowiązuje nowy zapis razem z jego licznikiem.
      _record = stored;
      return;
    }
    final last = switch ((stored.lastFailure, mine.lastFailure)) {
      (final a?, final b?) => a.isAfter(b) ? a : b,
      (final a, final b) => a ?? b,
    };
    _record = mine.copyWith(
      failures: stored.failures > mine.failures
          ? stored.failures
          : mine.failures,
      lastFailure: () => last,
      timeoutSeconds: stored.timeoutSeconds,
      biometric: stored.biometric,
    );
  }

  static bool _sameHash(PinHash a, PinHash b) =>
      a.iterations == b.iterations &&
      listEquals(a.salt, b.salt) &&
      listEquals(a.hash, b.hash);

  void _lock() {
    _status = AppLockStatus.locked;
    _idleTimer?.cancel();
    notifyListeners();
  }

  /// Czy od ostatniego użycia albo od wyjścia z aplikacji minął czas blokady.
  bool _expired() {
    final limit = Duration(seconds: timeout);
    if (_backgroundAt case final away?) {
      if (timeout == 0) return true;
      if (_elapsed(away, _sinceBackground) >= limit) return true;
    }
    return timeout > 0 && _elapsed(_lastActivity, _sinceActivity) >= limit;
  }

  Duration _elapsed(DateTime since, Stopwatch watch) {
    final wall = _clock().difference(since);
    return wall > watch.elapsed ? wall : watch.elapsed;
  }

  void _touch() {
    _lastActivity = _clock();
    _sinceActivity
      ..reset()
      ..start();
    _scheduleIdle();
  }

  /// Blokada po czasie bez użycia (0: tylko przy wyjściu z aplikacji).
  void _scheduleIdle() {
    _idleTimer?.cancel();
    _idleTimer = null;
    if (!enabled || _status != AppLockStatus.unlocked || timeout == 0) return;
    final left =
        Duration(seconds: timeout) - _elapsed(_lastActivity, _sinceActivity);
    // Licznik czasu stoi w czasie uśpienia komputera, więc po wybudzeniu czekałby jeszcze
    // resztę czasu z treścią na wierzchu. Dlatego zegar ścienny sprawdzamy co chwilę.
    final wait = left.isNegative
        ? Duration.zero
        : left < _recheck
        ? left
        : _recheck;
    _idleTimer = Timer(wait, () {
      _idleTimer = null;
      if (_disposed || _status != AppLockStatus.unlocked || !enabled) return;
      if (_expired()) {
        _lock();
      } else {
        _scheduleIdle();
      }
    });
  }

  void _flushIfUnlocked() {
    if (isLocked || needsSetup) return;
    final actions = [..._pending];
    _pending.clear();
    for (final action in actions) {
      action();
    }
  }

  /// Zapis licznika; fałsz, gdy się nie udał (licznik zostaje w pamięci).
  Future<bool> _save(AppLockRecord record) async {
    try {
      await _store.write(record);
      return true;
    } catch (error) {
      debugPrint('Blokada: zapis licznika (${error.runtimeType})');
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _idleTimer?.cancel();
    super.dispose();
  }
}
