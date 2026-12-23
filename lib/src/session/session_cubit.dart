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

  /// Serwer odrzucił token; trzeba zalogować się ponownie.
  tokenRejected,
}

/// Powód, dla którego nie udało się wejść na konto.
enum SessionFailure {
  /// Nie dało się odczytać ani zapisać sesji.
  storage,

  /// Nie dało się otworzyć konta (baza, połączenie).
  accountOpen,
}

@immutable
final class SessionState {
  const SessionState({
    this.status = SessionStatus.restoring,
    this.account,
    this.rejected,
    this.persistent = true,
    this.failure,
    this.keysReset = false,
  });

  final SessionStatus status;

  /// Konto, gdy [status] to [SessionStatus.loggedIn].
  final Account? account;

  /// Sesja odrzucona przez serwer, gdy [status] to [SessionStatus.tokenRejected].
  final Session? rejected;

  /// Fałsz, gdy sesja nie przetrwa zamknięcia programu (brak systemowego magazynu haseł).
  final bool persistent;
  final SessionFailure? failure;

  /// Token odrzucony po resecie kluczy E2EE w tej sesji (serwer wylogowuje wtedy wszystkie
  /// sesje): ekran logowania mówi o resecie zamiast o wygaśnięciu sesji.
  final bool keysReset;

  @override
  bool operator ==(Object other) =>
      other is SessionState &&
      other.status == status &&
      identical(other.account, account) &&
      other.rejected == rejected &&
      other.persistent == persistent &&
      other.failure == failure &&
      other.keysReset == keysReset;

  @override
  int get hashCode =>
      Object.hash(status, account, rejected, persistent, failure, keysReset);

  @override
  String toString() =>
      'SessionState($status, ${account?.session ?? rejected}, '
      'persistent: $persistent, failure: $failure)';
}

/// Zalogowane konto: przywrócenie przy starcie, logowanie, wylogowanie i odrzucony token.
class SessionCubit extends Cubit<SessionState> {
  SessionCubit({
    required this._store,
    required this._accountFactory,
    this._preferredAccount,
    this._onAccountChanged,
  }) : super(const SessionState());

  final SessionStore _store;
  final AccountFactory _accountFactory;
  final String? _preferredAccount;
  final void Function(String? accountKey)? _onAccountChanged;
  bool _loggingOut = false;

  /// Zamykanie poprzedniego konta. Następne czeka, żeby nie otworzyć tego samego pliku bazy
  /// drugi raz.
  Future<void> _closing = Future.value();

  /// Wchodzi na zapamiętane konto (ostatnio używane, jeśli jest ich kilka).
  Future<void> restore() async {
    final List<Session> sessions;
    try {
      sessions = await _store.readAll();
    } on Exception {
      _emitIfOpen(
        SessionState(
          status: SessionStatus.loggedOut,
          persistent: _persistent,
          failure: SessionFailure.storage,
        ),
      );
      return;
    }
    if (sessions.isEmpty) {
      _emitIfOpen(
        SessionState(status: SessionStatus.loggedOut, persistent: _persistent),
      );
      return;
    }
    final session = sessions.firstWhere(
      (s) => s.accountKey == _preferredAccount,
      orElse: () => sessions.first,
    );
    await _open(session);
  }

  /// Wejście na konto po udanym logowaniu. Zwraca fałsz, gdy konta nie udało się otworzyć.
  Future<bool> signIn(Session session) async {
    try {
      await _store.write(session);
    } on Exception {
      // Bez zapisu sesja i tak działa do zamknięcia programu; informację niesie [persistent].
    }
    return _open(session);
  }

  /// Wylogowanie: koniec sesji na serwerze (tylko tej) i usunięcie danych konta z urządzenia.
  Future<void> logOut() async {
    final account = state.account;
    // Do końca wylogowania stan to nadal „zalogowany”, więc drugie wywołanie (np. ponowne
    // kliknięcie przy wolnej sieci) skasowałoby dane i wylogowało token drugi raz.
    if (account == null || _loggingOut) return;
    _loggingOut = true;
    try {
      final key = account.session.accountKey;
      await _ignoreRc(account.data.stop);
      // Bez sieci token zostaje ważny na serwerze, ale lokalnie i tak wylogowujemy.
      await _ignoreRc(account.api.logout);
      await _ignoreRc(account.wipe);
      await _deleteStored(key);
      _onAccountChanged?.call(null);
      _emitIfOpen(
        SessionState(status: SessionStatus.loggedOut, persistent: _persistent),
      );
      await _close(account, deleteDatabase: true);
    } finally {
      _loggingOut = false;
    }
  }

  /// Usunięcie własnego konta (KS-16): [delete] woła serwer, a po sukcesie jak [logOut]. Do
  /// tego czasu odrzucenie tokenu (konto już usunięte) nie zostawia danych na urządzeniu.
  /// Błąd [delete] leci dalej, a sesja zostaje. Fałsz: [delete] nie ruszyło, bo konta już nie
  /// ma albo właśnie trwa wylogowanie.
  Future<bool> deleteAccount(Future<void> Function() delete) async {
    if (state.account == null || _loggingOut) return false;
    _loggingOut = true;
    try {
      await delete();
    } finally {
      _loggingOut = false;
    }
    await logOut();
    return true;
  }

  bool get _persistent => switch (_store) {
    final PersistenceAware store => store.isPersistent,
    _ => true,
  };

  Future<bool> _open(Session session) async {
    final Account account;
    Account? opened;
    await _closing;
    try {
      account = await _accountFactory(
        session,
        // Zgłoszenie dotyczy tylko tego konta: spóźnione 401 od konta sprzed ponownego
        // logowania (ten sam accountKey) nie może odrzucić nowego tokenu.
        onTokenRejected: () {
          if (opened != null) unawaited(_tokenRejected(opened));
        },
      );
      opened = account;
      // Fabryka składa konto z kilku pakietów; dowolny jej błąd znaczy to samo.
    } catch (error) {
      debugPrint('Nie udało się otworzyć konta: ${error.runtimeType}');
      _emitIfOpen(
        SessionState(
          status: SessionStatus.loggedOut,
          persistent: _persistent,
          failure: SessionFailure.accountOpen,
        ),
      );
      return false;
    }
    if (isClosed) {
      await _close(account);
      return false;
    }
    _onAccountChanged?.call(session.accountKey);
    emit(
      SessionState(
        status: SessionStatus.loggedIn,
        account: account,
        persistent: _persistent,
      ),
    );
    account.me.addListener(() => unawaited(_rememberMe(account)));
    unawaited(_start(account));
    return true;
  }

  /// Nowe imię, nazwa albo awatar trafiają do zapamiętanej sesji, żeby po ponownym
  /// uruchomieniu od razu były aktualne.
  Future<void> _rememberMe(Account account) async {
    if (!identical(state.account, account) || _loggingOut) return;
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
    // Przy wylogowaniu 401 z `logout` jest spodziewane; wylogowanie samo kończy sesję.
    if (!identical(state.account, account) || _loggingOut) return;
    // Najpierw stan, żeby kolejne zgłoszenia tego samego tokenu nic nie robiły.
    _emitIfOpen(
      SessionState(
        status: SessionStatus.tokenRejected,
        rejected: account.session,
        persistent: _persistent,
        keysReset: account.e2eKeysWereReset,
      ),
    );
    // Przed zamknięciem konta: ponowne logowanie w tym czasie zapisze nowy token pod tym samym kluczem.
    await _deleteStored(account.session.accountKey);
    await _close(account);
  }

  /// Zwalnia konto po zmianie stanu, gdy ekrany przestały już z niego korzystać. Kolejne
  /// otwarcie czeka także na usunięcie bazy ([deleteDatabase]), żeby nie trafić na usuwaną.
  Future<void> _close(Account account, {bool deleteDatabase = false}) =>
      _closing = _closing.then((_) async {
        await _ignoreRc(account.close);
        if (!deleteDatabase) return;
        try {
          await account.deleteDatabase();
        } on Object catch (error) {
          // Dane są już usunięte z bazy ([Account.wipe]); zostaje najwyżej pusta baza.
          debugPrint('Usuwanie bazy konta: ${error.runtimeType}');
        }
      });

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
    final account = state.account;
    if (account != null) await _close(account);
    return super.close();
  }
}
