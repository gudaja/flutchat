import 'dart:async';

import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum SessionStatus {
  /// Odczyt zapamiętanej sesji przy starcie.
  restoring,
  loggedOut,
  loggedIn,

  /// Serwer odrzucił token aktywnego konta; trzeba zalogować się ponownie.
  tokenRejected,
}

/// Powód, dla którego nie udało się wejść na konto.
enum SessionFailure {
  /// Nie dało się odczytać ani zapisać sesji.
  storage,

  /// Nie dało się otworzyć konta (baza, połączenie).
  accountOpen,
}

/// Stan jednego konta na liście kont.
enum AccountEntryStatus {
  /// Otwiera się w tle (start aplikacji, kolejne konta po aktywnym).
  opening,
  open,

  /// Serwer odrzucił token; konto jest zamknięte, a wpis czeka na ponowne logowanie.
  rejected,
}

/// Konto na liście kont: sesja i, gdy otwarte, złożone [Account].
@immutable
final class AccountEntry {
  const AccountEntry(
    this.session,
    this.status, {
    this.account,
    this.keysReset = false,
  });

  final Session session;
  final AccountEntryStatus status;
  final Account? account;

  /// Token odrzucony po resecie kluczy E2EE w tej sesji (serwer wylogowuje wtedy wszystkie
  /// sesje), a nie przez jej wygaśnięcie.
  final bool keysReset;

  String get key => session.accountKey;

  @override
  bool operator ==(Object other) =>
      other is AccountEntry &&
      other.session == session &&
      other.status == status &&
      identical(other.account, account) &&
      other.keysReset == keysReset;

  @override
  int get hashCode => Object.hash(session, status, account, keysReset);

  @override
  String toString() => 'AccountEntry($key, ${status.name})';
}

@immutable
final class SessionState {
  const SessionState({
    this.status = SessionStatus.restoring,
    this.account,
    this.rejected,
    this.persistent = true,
    this.failure,
    this.accounts = const [],
    this.activeKey,
    this.adding = false,
  });

  final SessionStatus status;

  /// Aktywne konto, gdy [status] to [SessionStatus.loggedIn]. Z niego korzystają ekrany.
  final Account? account;

  /// Sesja odrzucona przez serwer, gdy [status] to [SessionStatus.tokenRejected].
  final Session? rejected;

  /// Fałsz, gdy sesja nie przetrwa zamknięcia programu (brak systemowego magazynu haseł).
  final bool persistent;
  final SessionFailure? failure;

  /// Wszystkie konta w kolejności użytkownika (pasek serwerów).
  final List<AccountEntry> accounts;

  /// Klucz aktywnego konta (`Session.accountKey`); null bez kont.
  final String? activeKey;

  /// Użytkownik dodaje kolejne konto: ekrany serwera i logowania są dostępne mimo zalogowania.
  final bool adding;

  /// Więcej niż jedno konto: adresy wskazują konto, widać pasek serwerów.
  bool get multiple => accounts.length > 1;

  /// Otwarte konta w kolejności listy.
  Iterable<Account> get openAccounts => [
    for (final entry in accounts) ?entry.account,
  ];

  AccountEntry? entry(String key) =>
      accounts.where((e) => e.key == key).firstOrNull;

  /// Token aktywnego konta odrzucony po resecie jego kluczy E2EE: ekran logowania mówi
  /// o resecie zamiast o wygaśnięciu sesji.
  bool get keysReset => entry(activeKey ?? '')?.keysReset ?? false;

  @override
  bool operator ==(Object other) =>
      other is SessionState &&
      other.status == status &&
      identical(other.account, account) &&
      other.rejected == rejected &&
      other.persistent == persistent &&
      other.failure == failure &&
      listEquals(other.accounts, accounts) &&
      other.activeKey == activeKey &&
      other.adding == adding;

  @override
  int get hashCode => Object.hash(
    status,
    account,
    rejected,
    persistent,
    failure,
    Object.hashAll(accounts),
    activeKey,
    adding,
  );

  @override
  String toString() =>
      'SessionState($status, ${account?.session ?? rejected}, '
      'accounts: $accounts, adding: $adding, '
      'persistent: $persistent, failure: $failure)';
}

/// Właściciel wszystkich kont (KS-06): przywrócenie przy starcie (ostatnio używane od razu,
/// reszta w tle), logowanie i dodawanie kont, przełączanie, kolejność, wylogowanie jednego
/// konta i odrzucony token jednego konta. Pozostałe konta działają w tym czasie dalej.
///
/// [SessionState.account] to zawsze konto aktywne, więc ekrany nie muszą wiedzieć o innych.
class SessionCubit extends Cubit<SessionState> {
  SessionCubit({
    required this._store,
    required this._accountFactory,
    this._preferredAccount,
    this._onAccountChanged,
    this._order = const [],
    this._onOrderChanged,
    this._onLoggedOut,
    this._onSessionsRead,
  }) : super(const SessionState());

  final SessionStore _store;
  final AccountFactory _accountFactory;
  final String? _preferredAccount;
  final void Function(String? accountKey)? _onAccountChanged;
  final void Function(List<String> order)? _onOrderChanged;

  /// Po wylogowaniu konta (dane usunięte, konto zamknięte), np. sprzątanie plików
  /// tymczasowych nagrań.
  final void Function(String accountKey)? _onLoggedOut;

  /// Przy starcie po odczycie zapamiętanych sesji (ich klucze), przed otwarciem kont, np.
  /// dokończenie usuwania baz wylogowanych kont. Bez wywołania, gdy odczyt się nie udał.
  final Future<void> Function(Set<String> accountKeys)? _onSessionsRead;

  /// Zapamiętana kolejność kont (klucze); nieznane na końcu.
  final List<String> _order;

  /// Konta w trakcie wylogowania albo usuwania.
  final _loggingOut = <String>{};

  /// Zamykanie kont. Otwarcie konta czeka na zamknięcie tego samego klucza, żeby nie otworzyć
  /// tego samego pliku bazy drugi raz.
  final _closing = <String, Future<void>>{};

  bool _restored = false;

  /// Wchodzi na zapamiętane konta: ostatnio używane od razu, pozostałe po nim, w tle.
  Future<void> restore() async {
    final List<Session> sessions;
    try {
      sessions = await _store.readAll();
    } on Exception {
      _restored = true;
      _emitIfOpen(
        SessionState(
          status: SessionStatus.loggedOut,
          persistent: _persistent,
          failure: SessionFailure.storage,
        ),
      );
      return;
    }
    try {
      await _onSessionsRead?.call({for (final s in sessions) s.accountKey});
    } on Object catch (error) {
      debugPrint('Po odczycie sesji: ${error.runtimeType}');
    }
    if (isClosed) return;
    final ordered = _sorted(sessions);
    // Ostatnio używane pierwsze; gdy się nie otworzy, następne w kolejności.
    final queue = [
      ...ordered.where((s) => s.accountKey == _preferredAccount),
      ...ordered.where((s) => s.accountKey != _preferredAccount),
    ];
    var failed = false;
    String? activeKey;
    for (final session in queue) {
      final account = await _openAccount(session);
      if (isClosed) return;
      if (account == null) {
        failed = true;
        continue;
      }
      activeKey = session.accountKey;
      _restored = true;
      _onAccountChanged?.call(activeKey);
      _emitAccounts(
        [
          for (final s in ordered)
            if (s.accountKey == activeKey)
              AccountEntry(s, AccountEntryStatus.open, account: account)
            else if (queue.indexOf(s) > queue.indexOf(session))
              AccountEntry(s, AccountEntryStatus.opening),
        ],
        activeKey: activeKey,
        failure: failed ? SessionFailure.accountOpen : null,
      );
      _started(account);
      break;
    }
    _restored = true;
    if (activeKey == null) {
      _emitIfOpen(
        SessionState(
          status: SessionStatus.loggedOut,
          persistent: _persistent,
          failure: failed ? SessionFailure.accountOpen : null,
        ),
      );
      return;
    }
    // Reszta w tle, po kolei: pierwsza klatka ma już aktywne konto.
    for (final entry in state.accounts.toList()) {
      if (entry.status != AccountEntryStatus.opening) continue;
      await _openInBackground(entry.session);
      if (isClosed) return;
    }
  }

  Future<void> _openInBackground(Session session) async {
    final account = await _openAccount(session);
    if (isClosed) {
      if (account != null) await _close(account);
      return;
    }
    final current = state.entry(session.accountKey);
    if (account == null) {
      // Sesja zostaje w magazynie: kolejne uruchomienie spróbuje znowu.
      _emitAccounts([
        for (final e in state.accounts)
          if (e.key != session.accountKey) e,
      ], failure: SessionFailure.accountOpen);
      return;
    }
    if (current == null || current.status != AccountEntryStatus.opening) {
      // W międzyczasie wylogowane albo zastąpione nowym logowaniem.
      await _close(account);
      return;
    }
    _replaceEntry(
      AccountEntry(session, AccountEntryStatus.open, account: account),
    );
    _started(account);
  }

  /// Wejście na konto po udanym logowaniu: nowe konto dochodzi do listy i staje się aktywne,
  /// a to samo konto (ponowne logowanie) zastępuje poprzednią sesję. Zwraca fałsz, gdy konta
  /// nie udało się otworzyć.
  Future<bool> signIn(Session session) async {
    _restored = true;
    final key = session.accountKey;
    if (state.entry(key)?.status == AccountEntryStatus.open) {
      // To samo konto jest już otwarte (np. dodane drugi raz): wystarczy na nie przejść.
      activate(key);
      return true;
    }
    try {
      await _store.write(session);
    } on Exception {
      // Bez zapisu sesja i tak działa do zamknięcia programu; informację niesie [persistent].
    }
    final account = await _openAccount(session);
    if (isClosed) {
      if (account != null) await _close(account);
      return false;
    }
    if (account == null) {
      final rest = [
        for (final e in state.accounts)
          if (e.key != key || e.status == AccountEntryStatus.rejected) e,
      ];
      final active = rest.any((e) => e.key == state.activeKey)
          ? state.activeKey
          : _firstOpen(rest);
      _emitAccounts(
        rest,
        activeKey: active,
        adding: state.adding,
        failure: SessionFailure.accountOpen,
      );
      return false;
    }
    final entry = AccountEntry(
      session,
      AccountEntryStatus.open,
      account: account,
    );
    final known = state.accounts.any((e) => e.key == key);
    final next = known
        ? [
            for (final e in state.accounts)
              if (e.key == key) entry else e,
          ]
        : [...state.accounts, entry];
    _onAccountChanged?.call(key);
    _emitAccounts(next, activeKey: key);
    if (!known) _saveOrder();
    _started(account);
    return true;
  }

  /// Przełącza na konto [key]. Przerywa dodawanie konta.
  void activate(String key) {
    final entry = state.entry(key);
    // Konto otwierane w tle nie ma jeszcze czego pokazać.
    if (entry == null || isClosed) return;
    if (entry.status == AccountEntryStatus.opening) return;
    if (key == state.activeKey && !state.adding) return;
    _onAccountChanged?.call(key);
    _emitAccounts(state.accounts, activeKey: key);
  }

  /// Dodawanie kolejnego konta: ekrany wyboru serwera i logowania mimo zalogowania.
  void startAdding() {
    if (isClosed || state.adding || state.accounts.isEmpty) return;
    _emitAccounts(state.accounts, adding: true);
  }

  /// Rezygnacja z dodawania konta albo z ponownego logowania: powrót do otwartego konta.
  void cancelAdding() {
    if (isClosed) return;
    final active = state.entry(state.activeKey ?? '');
    final target = active?.status == AccountEntryStatus.open
        ? active!.key
        : _firstOpen(state.accounts);
    if (!state.adding && target == state.activeKey) return;
    if (target != state.activeKey) _onAccountChanged?.call(target);
    _emitAccounts(state.accounts, activeKey: target);
  }

  /// Nowa kolejność kont (klucze); nieznane klucze są pomijane, brakujące idą na koniec.
  void reorder(List<String> keys) {
    if (isClosed) return;
    final byKey = {for (final e in state.accounts) e.key: e};
    final next = [for (final key in keys) ?byKey.remove(key), ...byKey.values];
    if (listEquals(next, state.accounts)) return;
    _emitAccounts(next, adding: state.adding);
    _saveOrder();
  }

  /// Wylogowanie aktywnego konta.
  Future<void> logOut() async {
    final key = state.activeKey;
    if (key != null) await logOutAccount(key);
  }

  /// Wylogowanie konta [key]: koniec sesji na serwerze (tylko tej) i usunięcie danych konta
  /// z urządzenia. Pozostałe konta działają dalej; gdy wylogowane było aktywne, aktywne staje
  /// się pierwsze otwarte z listy.
  Future<void> logOutAccount(String key) async {
    final entry = state.entry(key);
    // Do końca wylogowania stan to nadal „zalogowany”, więc drugie wywołanie (np. ponowne
    // kliknięcie przy wolnej sieci) skasowałoby dane i wylogowało token drugi raz.
    if (entry == null || _loggingOut.contains(key)) return;
    final account = entry.account;
    if (account == null) {
      // Odrzucony token: na serwerze nie ma już czego kończyć.
      await _deleteStored(key);
      _removeEntry(key);
      _onLoggedOut?.call(key);
      return;
    }
    _loggingOut.add(key);
    try {
      await _ignoreRc(account.data.stop);
      // Bez sieci token zostaje ważny na serwerze, ale lokalnie i tak wylogowujemy.
      await _ignoreRc(account.api.logout);
      await _ignoreRc(account.wipe);
      await _deleteStored(key);
      _removeEntry(key);
      await _close(account, deleteDatabase: true);
    } finally {
      _loggingOut.remove(key);
    }
    _onLoggedOut?.call(key);
  }

  /// Usunięcie własnego konta (KS-16) na aktywnym koncie: [delete] woła serwer, a po sukcesie
  /// jak [logOut]. Do tego czasu odrzucenie tokenu (konto już usunięte) nie zostawia danych na
  /// urządzeniu. Błąd [delete] leci dalej, a sesja zostaje. Fałsz: [delete] nie ruszyło, bo
  /// konta już nie ma albo właśnie trwa wylogowanie.
  Future<bool> deleteAccount(Future<void> Function() delete) async {
    final key = state.activeKey;
    if (state.account == null || key == null || _loggingOut.contains(key)) {
      return false;
    }
    _loggingOut.add(key);
    try {
      await delete();
    } finally {
      _loggingOut.remove(key);
    }
    await logOutAccount(key);
    return true;
  }

  bool get _persistent => switch (_store) {
    final PersistenceAware store => store.isPersistent,
    _ => true,
  };

  List<Session> _sorted(List<Session> sessions) {
    final rank = {for (final (i, key) in _order.indexed) key: i};
    return [...sessions]..sort(
      (a, b) => (rank[a.accountKey] ?? _order.length).compareTo(
        rank[b.accountKey] ?? _order.length,
      ),
    );
  }

  static String? _firstOpen(List<AccountEntry> entries) =>
      entries
          .where((e) => e.status == AccountEntryStatus.open)
          .firstOrNull
          ?.key ??
      entries.firstOrNull?.key;

  void _saveOrder() =>
      _onOrderChanged?.call([for (final e in state.accounts) e.key]);

  /// Otwiera konto; null, gdy się nie udało.
  Future<Account?> _openAccount(Session session) async {
    Account? opened;
    await (_closing[session.accountKey] ?? Future<void>.value());
    try {
      return opened = await _accountFactory(
        session,
        // Zgłoszenie dotyczy tylko tego konta: spóźnione 401 od konta sprzed ponownego
        // logowania (ten sam accountKey) nie może odrzucić nowego tokenu.
        onTokenRejected: () {
          final account = opened;
          if (account != null) unawaited(_tokenRejected(account));
        },
      );
      // Fabryka składa konto z kilku pakietów; dowolny jej błąd znaczy to samo.
    } catch (error) {
      debugPrint('Nie udało się otworzyć konta: ${error.runtimeType}');
      return null;
    }
  }

  void _started(Account account) {
    account.me.addListener(() => unawaited(_rememberMe(account)));
    unawaited(_start(account));
  }

  /// Nowe imię, nazwa albo awatar trafiają do zapamiętanej sesji, żeby po ponownym
  /// uruchomieniu od razu były aktualne.
  Future<void> _rememberMe(Account account) async {
    final key = account.session.accountKey;
    if (!identical(state.entry(key)?.account, account) ||
        _loggingOut.contains(key)) {
      return;
    }
    try {
      await _store.write(account.session.copyWith(me: account.me.value));
    } on Exception {
      // Dane odświeżą się i tak przy następnym połączeniu.
    }
  }

  Future<void> _start(Account account) async {
    try {
      await account.data.start();
    } on RcUnauthorizedException {
      await _tokenRejected(account);
    } on RcException catch (error) {
      // Synchronizacja sama ponawia połączenie; konto działa na danych z bazy.
      debugPrint('Start synchronizacji: ${error.runtimeType}');
    }
  }

  Future<void> _tokenRejected(Account account) async {
    final key = account.session.accountKey;
    // Przy wylogowaniu 401 z `logout` jest spodziewane; wylogowanie samo kończy sesję.
    if (!identical(state.entry(key)?.account, account) ||
        _loggingOut.contains(key)) {
      return;
    }
    // Najpierw stan, żeby kolejne zgłoszenia tego samego tokenu nic nie robiły.
    _replaceEntry(
      AccountEntry(
        account.session,
        AccountEntryStatus.rejected,
        keysReset: account.e2eKeysWereReset,
      ),
    );
    // Przed zamknięciem konta: ponowne logowanie w tym czasie zapisze nowy token pod tym samym kluczem.
    await _deleteStored(key);
    await _close(account);
  }

  void _replaceEntry(AccountEntry entry) => _emitAccounts([
    for (final e in state.accounts)
      if (e.key == entry.key) entry else e,
  ], adding: state.adding);

  void _removeEntry(String key) {
    final rest = [
      for (final e in state.accounts)
        if (e.key != key) e,
    ];
    final wasActive = state.activeKey == key;
    final active = wasActive ? _firstOpen(rest) : state.activeKey;
    if (wasActive) _onAccountChanged?.call(active);
    _emitAccounts(rest, activeKey: active, adding: !wasActive && state.adding);
    _saveOrder();
  }

  /// Stan z listy kont: [activeKey] (domyślnie bieżący) wyznacza konto ekranów i status.
  void _emitAccounts(
    List<AccountEntry> accounts, {
    String? activeKey,
    bool adding = false,
    SessionFailure? failure,
  }) {
    if (isClosed) return;
    final key = activeKey ?? state.activeKey;
    final active = accounts.where((e) => e.key == key).firstOrNull;
    final status = !_restored
        ? SessionStatus.restoring
        : switch (active?.status) {
            null => SessionStatus.loggedOut,
            AccountEntryStatus.open => SessionStatus.loggedIn,
            AccountEntryStatus.rejected => SessionStatus.tokenRejected,
            // Aktywne konto otwiera się przed pokazaniem; tu tylko na wszelki wypadek.
            AccountEntryStatus.opening => SessionStatus.restoring,
          };
    emit(
      SessionState(
        status: status,
        account: active?.account,
        rejected: status == SessionStatus.tokenRejected
            ? active?.session
            : null,
        persistent: _persistent,
        failure: failure,
        accounts: List.unmodifiable(accounts),
        activeKey: active?.key,
        adding: adding && accounts.isNotEmpty,
      ),
    );
  }

  /// Zwalnia konto po zmianie stanu, gdy ekrany przestały już z niego korzystać. Kolejne
  /// otwarcie tego konta czeka także na usunięcie bazy ([deleteDatabase]), żeby nie trafić
  /// na usuwaną.
  Future<void> _close(Account account, {bool deleteDatabase = false}) {
    final key = account.session.accountKey;
    return _closing[key] = (_closing[key] ?? Future<void>.value()).then((
      _,
    ) async {
      await _ignoreRc(account.close);
      if (!deleteDatabase) return;
      try {
        await account.deleteDatabase();
      } on Object catch (error) {
        // Dane są już usunięte z bazy ([Account.wipe]); zostaje najwyżej pusta baza.
        debugPrint('Usuwanie bazy konta: ${error.runtimeType}');
      }
    });
  }

  Future<void> _deleteStored(String accountKey) async {
    try {
      await _store.delete(accountKey);
    } on Exception {
      // Wpis zostanie nadpisany przy kolejnym logowaniu.
    }
  }

  Future<void> _ignoreRc(Future<void> Function() action) async {
    try {
      await action();
    } on RcException catch (error) {
      debugPrint('Pominięty błąd: ${error.runtimeType}');
    }
  }

  void _emitIfOpen(SessionState next) {
    if (!isClosed) emit(next);
  }

  @override
  Future<void> close() async {
    final accounts = state.openAccounts.toList();
    for (final account in accounts) {
      await _close(account);
    }
    await Future.wait(_closing.values);
    return super.close();
  }
}
