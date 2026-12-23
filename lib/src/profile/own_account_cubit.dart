import 'package:flutchat/src/app/failures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Operacja na własnym koncie w toku.
enum OwnAccountAction { verifyEmail, logoutOthers, delete }

/// Wynik [OwnAccountCubit.deleteAccount].
sealed class DeleteAccountResult {
  const DeleteAccountResult();
}

/// Konto usunięte, sesja wylogowana z usunięciem danych.
final class AccountDeleted extends DeleteAccountResult {
  const AccountDeleted();
}

/// Złe hasło albo nazwa użytkownika.
final class DeleteCredentialRejected extends DeleteAccountResult {
  const DeleteCredentialRejected();
}

/// Konto jest jedynym właścicielem pokoi: serwer czeka na zgodę.
final class DeleteNeedsRelinquish extends DeleteAccountResult {
  const DeleteNeedsRelinquish(this.changeOwner, this.removed);

  final List<String> changeOwner;
  final List<String> removed;
}

/// Usunięcie nie ruszyło: w tym czasie trwa wylogowanie albo konto jest już zamknięte.
final class DeleteNotStarted extends DeleteAccountResult {
  const DeleteNotStarted();
}

final class DeleteFailed extends DeleteAccountResult {
  const DeleteFailed(this.failure);

  final Failure failure;
}

/// Ponowne wysłanie linku potwierdzającego adres, wylogowanie innych sesji i usunięcie konta
/// (PRF-03, PRF-07, KS-16). Stan: operacja w toku. Hasła nie zapamiętuje.
class OwnAccountCubit extends Cubit<OwnAccountAction?> {
  OwnAccountCubit({required this._api, required this._runDeletion})
    : super(null);

  final RcOwnAccountApi _api;

  /// Usunięcie w sesji (`SessionCubit.deleteAccount`): po sukcesie wylogowuje i czyści dane.
  /// Fałsz: sesja nie wywołała usunięcia.
  final Future<bool> Function(Future<void> Function() delete) _runDeletion;

  /// Null: wysłane.
  Future<Failure?> sendVerificationEmail(String email) => _run(
    OwnAccountAction.verifyEmail,
    () => _api.sendVerificationEmail(email),
  );

  /// Null: inne sesje zakończone.
  Future<Failure?> logoutOtherClients() =>
      _run(OwnAccountAction.logoutOthers, _api.logoutOtherClients);

  /// Propozycje awatara z usług konta; przy błędzie pusta lista (to tylko podpowiedź).
  Future<List<AvatarSuggestion>> avatarSuggestions() async {
    try {
      return await _api.avatarSuggestions();
    } on RcException {
      return const [];
    }
  }

  /// [credential]: hasło, a przy koncie bez hasła nazwa użytkownika.
  Future<DeleteAccountResult> deleteAccount(
    String credential, {
    bool confirmRelinquish = false,
  }) async {
    if (state != null || credential.trim().isEmpty) {
      return const DeleteCredentialRejected();
    }
    emit(OwnAccountAction.delete);
    try {
      final started = await _runDeletion(
        () => _api.deleteOwnAccount(
          credential,
          confirmRelinquish: confirmRelinquish,
        ),
      );
      return started ? const AccountDeleted() : const DeleteNotStarted();
    } on RcLastOwnerException catch (error) {
      return DeleteNeedsRelinquish(error.changeOwner, error.removed);
    } on RcException catch (error) {
      return switch (error) {
        RcApiException(
          code: 'error-invalid-password' || 'error-invalid-username',
        ) =>
          const DeleteCredentialRejected(),
        _ => DeleteFailed(Failure.fromRc(error)),
      };
    } finally {
      if (!isClosed) emit(null);
    }
  }

  Future<Failure?> _run(
    OwnAccountAction action,
    Future<void> Function() call,
  ) async {
    if (state != null) return null;
    emit(action);
    try {
      await call();
      return null;
    } on RcException catch (error) {
      return Failure.fromRc(error);
    } finally {
      if (!isClosed) emit(null);
    }
  }
}
