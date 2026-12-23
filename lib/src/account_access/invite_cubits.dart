import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

@immutable
final class InviteCreateState {
  const InviteCreateState({
    this.days = 1,
    this.maxUses = 0,
    this.invite,
    this.busy = false,
    this.failure,
  });

  /// Ważność w dniach z [inviteDays]; 0 to bez końca.
  final int days;

  /// Limit użyć z [inviteMaxUses]; 0 to bez limitu.
  final int maxUses;
  final Invite? invite;
  final bool busy;
  final Failure? failure;

  @override
  bool operator ==(Object other) =>
      other is InviteCreateState &&
      other.days == days &&
      other.maxUses == maxUses &&
      other.invite == invite &&
      other.busy == busy &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(days, maxUses, invite, busy, failure);

  @override
  String toString() =>
      'InviteCreateState($days, $maxUses, ${invite != null}, $busy, $failure)';
}

/// Tworzenie linku zaproszenia do pokoju (KS-09, `findOrCreateInvite`). Serwer zwraca
/// istniejące zaproszenie o tych samych ustawieniach, więc powtórzenie jest bezpieczne.
/// Wymaga uprawnienia `create-invite-links` (inaczej [Failure] z kodem `not_authorized`).
class InviteCreateCubit extends Cubit<InviteCreateState> {
  InviteCreateCubit({required this._rest, required this._rid})
    : super(const InviteCreateState());

  final RcRestApi _rest;
  final String _rid;
  var _generation = 0;

  /// Zmiana ustawień unieważnia pokazany link (dotyczył poprzednich).
  void setDays(int days) {
    if (!inviteDays.contains(days) || days == state.days) return;
    _generation++;
    emit(InviteCreateState(days: days, maxUses: state.maxUses));
  }

  void setMaxUses(int maxUses) {
    if (!inviteMaxUses.contains(maxUses) || maxUses == state.maxUses) return;
    _generation++;
    emit(InviteCreateState(days: state.days, maxUses: maxUses));
  }

  Future<void> create() async {
    if (state.busy) return;
    final generation = ++_generation;
    final days = state.days;
    final maxUses = state.maxUses;
    emit(InviteCreateState(days: days, maxUses: maxUses, busy: true));
    try {
      final invite = await _rest.createInvite(
        _rid,
        days: days,
        maxUses: maxUses,
      );
      if (isClosed || generation != _generation) return;
      emit(InviteCreateState(days: days, maxUses: maxUses, invite: invite));
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        InviteCreateState(
          days: days,
          maxUses: maxUses,
          failure: Failure.fromRc(error),
        ),
      );
    }
  }
}

enum InviteAcceptStatus {
  /// Obcy serwer: ekran pyta, czy go dodać, i woła [InviteAcceptCubit.validate].
  confirmServer,
  validating,

  /// Token ważny: po zalogowaniu na [InviteLink.target] ekran woła [InviteAcceptCubit.join].
  valid,

  /// Nieznany, wygasły albo wykorzystany token.
  invalid,
  joining,
  joined,

  /// Użytkownik jest zbanowany w pokoju.
  banned,
  failed,
}

@immutable
final class InviteAcceptState {
  const InviteAcceptState(this.link, this.status, {this.room, this.failure});

  final InviteLink link;
  final InviteAcceptStatus status;

  /// Pokój, do którego dołączono ([InviteAcceptStatus.joined]); ekran go otwiera.
  final InviteRoom? room;
  final Failure? failure;

  @override
  bool operator ==(Object other) =>
      other is InviteAcceptState &&
      other.link == link &&
      other.status == status &&
      other.room == room &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(link, status, room, failure);

  @override
  String toString() => 'InviteAcceptState($link, $status, $room, $failure)';
}

/// Przyjęcie zaproszenia z linku (KS-09): sprawdzenie tokenu bez logowania, potem po
/// zalogowaniu dołączenie do pokoju. Link do obcego serwera zaczyna od
/// [InviteAcceptStatus.confirmServer]: do potwierdzenia przez użytkownika nic nie idzie
/// na ten serwer.
class InviteAcceptCubit extends Cubit<InviteAcceptState> {
  InviteAcceptCubit({required this._api, required InviteLink link})
    : super(
        InviteAcceptState(
          link,
          link.isKnownServer
              ? InviteAcceptStatus.validating
              : InviteAcceptStatus.confirmServer,
        ),
      ) {
    if (link.isKnownServer) _validate();
  }

  final RcServerApi _api;

  /// Sprawdza token (po potwierdzeniu obcego serwera albo ponownie po błędzie).
  Future<void> validate() async {
    final status = state.status;
    if (status != InviteAcceptStatus.confirmServer &&
        status != InviteAcceptStatus.failed) {
      return;
    }
    _emit(InviteAcceptStatus.validating);
    await _validate();
  }

  Future<void> _validate() async {
    try {
      final valid = await _api.validateInviteToken(
        state.link.target,
        state.link.token,
      );
      _emit(valid ? InviteAcceptStatus.valid : InviteAcceptStatus.invalid);
    } on RcException catch (error) {
      _emit(InviteAcceptStatus.failed, failure: Failure.fromRc(error));
    }
  }

  /// Dołącza do pokoju klientem zalogowanym na [InviteLink.target].
  Future<void> join(RcRestApi rest) async {
    final status = state.status;
    if (status != InviteAcceptStatus.valid &&
        !(status == InviteAcceptStatus.failed && state.room == null)) {
      return;
    }
    _emit(InviteAcceptStatus.joining);
    try {
      final room = await rest.useInvite(state.link.token);
      _emit(InviteAcceptStatus.joined, room: room);
    } on RcApiException catch (error) {
      _emit(switch (error.code) {
        AccountAccessErrorCodes.invalidToken ||
        AccountAccessErrorCodes.inviteExpired ||
        AccountAccessErrorCodes.invalidRoom => InviteAcceptStatus.invalid,
        AccountAccessErrorCodes.userBanned => InviteAcceptStatus.banned,
        _ => InviteAcceptStatus.failed,
      }, failure: Failure.fromRc(error));
    } on RcException catch (error) {
      _emit(InviteAcceptStatus.failed, failure: Failure.fromRc(error));
    }
  }

  void _emit(InviteAcceptStatus status, {InviteRoom? room, Failure? failure}) {
    if (isClosed) return;
    emit(InviteAcceptState(state.link, status, room: room, failure: failure));
  }
}
