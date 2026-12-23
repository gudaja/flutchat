import 'package:flutchat/src/account_access/invite_cubits.dart';
import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

@immutable
final class InviteFlowState {
  const InviteFlowState({
    this.accept,
    this.joinAfterLogin = false,
    this.joinAttempted = false,
  });

  /// Zaproszenie w toku; null, gdy nie ma żadnego.
  final InviteAcceptCubit? accept;

  /// Użytkownik wybrał „Zaloguj się i dołącz” albo „Załóż konto i dołącz”: po wejściu na
  /// konto ekran dołącza sam.
  final bool joinAfterLogin;

  /// Była już próba dołączenia (ponowienie po błędzie dołącza, a nie sprawdza tokenu).
  final bool joinAttempted;

  @override
  bool operator ==(Object other) =>
      other is InviteFlowState &&
      identical(other.accept, accept) &&
      other.joinAfterLogin == joinAfterLogin &&
      other.joinAttempted == joinAttempted;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(accept), joinAfterLogin, joinAttempted);

  @override
  String toString() =>
      'InviteFlowState(${accept != null}, $joinAfterLogin, $joinAttempted)';
}

/// Zaproszenie przyjmowane przez użytkownika (KS-09), wspólne dla ekranu zaproszenia
/// i ekranów logowania: przeżywa przejście do logowania albo rejestracji i powrót.
/// Naraz jedno; nowe zastępuje poprzednie.
class InviteFlow extends Cubit<InviteFlowState> {
  InviteFlow({required this._api}) : super(const InviteFlowState());

  final RcServerApi _api;

  /// Zaczyna przyjmowanie [link]. [serverConfirmed]: użytkownik zgodził się już na obcy
  /// serwer (okno zgody kolejki linków), więc ekran nie pyta drugi raz.
  void start(InviteLink link, {bool serverConfirmed = false}) {
    if (isClosed) return;
    final previous = state.accept;
    final accept = InviteAcceptCubit(api: _api, link: link);
    emit(InviteFlowState(accept: accept));
    if (serverConfirmed) accept.validate();
    previous?.close();
  }

  /// Po wejściu na konto dołączyć bez pytania.
  void joinAfterLogin() {
    if (isClosed || state.accept == null) return;
    emit(
      InviteFlowState(
        accept: state.accept,
        joinAfterLogin: true,
        joinAttempted: state.joinAttempted,
      ),
    );
  }

  /// Dołącza klientem konta zalogowanego na serwerze zaproszenia.
  Future<void> join(RcRestApi rest) async {
    final accept = state.accept;
    if (isClosed || accept == null) return;
    emit(InviteFlowState(accept: accept, joinAttempted: true));
    await accept.join(rest);
  }

  /// Ponowienie po błędzie: dołączenie, jeśli już było, inaczej sprawdzenie tokenu.
  Future<void> retry(RcRestApi? rest) async {
    final accept = state.accept;
    if (accept == null) return;
    if (state.joinAttempted && rest != null) {
      await join(rest);
    } else {
      await accept.validate();
    }
  }

  /// Koniec zaproszenia (dołączono, zrezygnowano).
  void clear() {
    if (isClosed) return;
    final previous = state.accept;
    emit(const InviteFlowState());
    previous?.close();
  }

  @override
  Future<void> close() async {
    await state.accept?.close();
    return super.close();
  }
}
