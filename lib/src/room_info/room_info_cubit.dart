import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum RoomInfoStatus {
  /// Pierwsze pobranie `rooms.info`, bez pokoju w bazie.
  loading,

  /// Jest co pokazać (z bazy albo z serwera).
  ready,

  /// Nie udało się pobrać, a w bazie pokoju nie ma.
  failed,
}

/// Trwająca operacja na pokoju (ekran wyłącza przyciski i pokazuje postęp).
enum RoomInfoAction {
  save,
  favorite,
  hide,
  reopen,
  markRead,
  markUnread,
  leave,
  notifications,
}

@immutable
final class RoomInfoState {
  const RoomInfoState({
    required this.rules,
    this.status = RoomInfoStatus.loading,
    this.entry,
    this.fetched,
    this.failure,
    this.action,
    this.actionFailure,
    this.failedAction,
    this.left = false,
  });

  final RoomInfoStatus status;

  /// Pozycja z lokalnej listy (ze zmianami w toku); null, gdy nie należę do pokoju.
  final RoomEntry? entry;

  /// Pokój z ostatniego `rooms.info`.
  final Room? fetched;

  /// Błąd pobrania `rooms.info` (przy [RoomInfoStatus.ready] dane są z bazy).
  final Failure? failure;
  final RoomInfoAction? action;

  /// Błąd ostatniej operacji i jej rodzaj. Ostatni właściciel przy opuszczaniu:
  /// [Failure.code] równy [RoomErrorCodes.lastOwner] (patrz [isLastOwnerFailure]).
  final Failure? actionFailure;
  final RoomInfoAction? failedAction;

  /// Opuściłem pokój: ekran wraca do listy.
  final bool left;
  final RoomAdminRules rules;

  /// Pokój do pokazania: nowszy z bazy i z `rooms.info`. `joinCodeRequired` jest tylko w
  /// `rooms.info`.
  Room? get room {
    final local = entry?.room;
    final remote = fetched;
    if (local == null) return remote;
    if (remote == null) return local;
    final localAt = local.updatedAt;
    final remoteAt = remote.updatedAt;
    final newer =
        localAt != null && remoteAt != null && localAt.isAfter(remoteAt)
        ? local
        : remote;
    return newer.copyWith(
      joinCodeRequired: remote.joinCodeRequired,
      // Zdarzenia pokoju nie zawsze niosą liczbę członków.
      usersCount: newer.usersCount != 0
          ? newer.usersCount
          : (identical(newer, local) ? remote : local).usersCount,
    );
  }

  bool get isFavorite => entry?.subscription.favorite ?? false;
  bool get isHidden => !(entry?.subscription.open ?? true);
  bool get hasUnread => entry?.hasUnread ?? false;

  RoomNotificationSettings get notifications => entry == null
      ? const RoomNotificationSettings()
      : RoomNotificationSettings.of(entry!.subscription);

  bool get isLastOwnerFailure =>
      failedAction == RoomInfoAction.leave &&
      actionFailure?.code == RoomErrorCodes.lastOwner;

  RoomInfoState copyWith({
    RoomInfoStatus? status,
    RoomEntry? Function()? entry,
    Room? Function()? fetched,
    Failure? Function()? failure,
    RoomInfoAction? Function()? action,
    Failure? Function()? actionFailure,
    RoomInfoAction? Function()? failedAction,
    bool? left,
    RoomAdminRules? rules,
  }) => RoomInfoState(
    status: status ?? this.status,
    entry: entry != null ? entry() : this.entry,
    fetched: fetched != null ? fetched() : this.fetched,
    failure: failure != null ? failure() : this.failure,
    action: action != null ? action() : this.action,
    actionFailure: actionFailure != null ? actionFailure() : this.actionFailure,
    failedAction: failedAction != null ? failedAction() : this.failedAction,
    left: left ?? this.left,
    rules: rules ?? this.rules,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomInfoState &&
      other.status == status &&
      other.entry == entry &&
      other.fetched == fetched &&
      other.failure == failure &&
      other.action == action &&
      other.actionFailure == actionFailure &&
      other.failedAction == failedAction &&
      other.left == left &&
      other.rules == rules;

  @override
  int get hashCode => Object.hash(
    status,
    entry,
    fetched,
    failure,
    action,
    actionFailure,
    failedAction,
    left,
    rules,
  );

  @override
  String toString() =>
      'RoomInfoState($status, ${room?.id}, akcja: $action, $failure, '
      '$failedAction: $actionFailure, opuszczony: $left)';
}

/// Informacje o pokoju i operacje na nim: opis, temat, ogłoszenie, ulubiony, ukrycie,
/// przeczytanie, opuszczenie, ustawienia i powiadomienia pokoju.
///
/// Pozycja z bazy przychodzi na żywo ([RoomRepository.watchRoom]); [refresh] pobiera
/// `rooms.info` (temat, liczba członków, hasło). Odpowiedź starszego [refresh] po nowszym jest
/// odrzucana. Operacje na pozycji listy zmieniają ją od razu (repozytorium), błąd trafia do
/// [RoomInfoState.actionFailure].
class RoomInfoCubit extends Cubit<RoomInfoState> {
  RoomInfoCubit({
    required this.rid,
    required RoomRepository rooms,
    required this._operations,
    required Me me,
    StateStreamable<Permissions>? permissions,
    Stream<ServerSettings>? settings,
  }) : _rooms = rooms,
       super(
         RoomInfoState(
           rules: RoomAdminRules(
             me: me,
             permissions: permissions?.state ?? Permissions.unknown,
           ),
         ),
       ) {
    _subscriptions.addAll([
      rooms.watchRoom(rid).listen(_onEntry, onError: (Object _) {}),
      if (permissions != null)
        permissions.stream.listen(
          (value) => _emitRules(
            (rules) => RoomAdminRules(
              me: rules.me,
              entry: rules.entry,
              room: rules.room,
              permissions: value,
              settings: rules.settings,
            ),
          ),
        ),
      if (settings != null)
        settings.listen(
          (value) => _emitRules(
            (rules) => RoomAdminRules(
              me: rules.me,
              entry: rules.entry,
              room: rules.room,
              permissions: rules.permissions,
              settings: RoomAdminSettings.from(value),
            ),
          ),
          onError: (Object _) {},
        ),
    ]);
    unawaited(refresh());
  }

  final String rid;
  final RoomRepository _rooms;
  final RoomOperations _operations;
  final _subscriptions = <StreamSubscription<Object?>>[];
  int _generation = 0;

  void _emitRules(RoomAdminRules Function(RoomAdminRules) change) {
    if (isClosed) return;
    emit(state.copyWith(rules: change(state.rules)));
  }

  RoomAdminRules _rulesFor(RoomEntry? entry, Room? fetched) => RoomAdminRules(
    me: state.rules.me,
    entry: entry,
    room: fetched,
    permissions: state.rules.permissions,
    settings: state.rules.settings,
  );

  void _onEntry(RoomEntry? entry) {
    if (isClosed) return;
    emit(
      state.copyWith(
        entry: () => entry,
        status: entry != null || state.fetched != null
            ? RoomInfoStatus.ready
            : state.status,
        rules: _rulesFor(entry, state.fetched),
      ),
    );
  }

  /// Pobiera `rooms.info`. Błąd przy pokoju w bazie zostawia dane z bazy.
  Future<void> refresh() async {
    final generation = ++_generation;
    if (state.status == RoomInfoStatus.failed) {
      emit(state.copyWith(status: RoomInfoStatus.loading, failure: () => null));
    }
    try {
      final room = await _operations.fetchRoom(rid);
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: RoomInfoStatus.ready,
          fetched: () => room,
          failure: () => null,
          rules: _rulesFor(state.entry, room),
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      final hasData = state.entry != null || state.fetched != null;
      emit(
        state.copyWith(
          status: hasData ? RoomInfoStatus.ready : RoomInfoStatus.failed,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  /// Wykonuje operację; zwraca, czy się udała. Druga operacja w trakcie innej czeka na swoją
  /// kolej w repozytorium, ale [RoomInfoState.action] pokazuje ostatnią.
  Future<bool> _run(RoomInfoAction action, Future<void> Function() run) async {
    emit(
      state.copyWith(
        action: () => action,
        actionFailure: () => null,
        failedAction: () => null,
      ),
    );
    try {
      await run();
      if (!isClosed && state.action == action) {
        emit(state.copyWith(action: () => null));
      }
      return true;
    } on RcException catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            action: () => state.action == action ? null : state.action,
            actionFailure: () => Failure.fromRc(error),
            failedAction: () => action,
          ),
        );
      }
      return false;
    }
  }

  /// Zapisuje zmienione ustawienia, potem odświeża pokój. Także po błędzie: serwer zapisuje
  /// pola po kolei, więc błąd jednego (np. zajęta nazwa) zostawia zapisane wcześniejsze.
  Future<bool> save(RoomSettingsChange change) async {
    if (change.isEmpty) return true;
    final saved = await _run(
      RoomInfoAction.save,
      () => _operations.saveSettings(rid, change),
    );
    if (!isClosed) await refresh();
    return saved;
  }

  Future<bool> setFavorite({required bool favorite}) => _run(
    RoomInfoAction.favorite,
    () => _rooms.setFavorite(rid, favorite: favorite),
  );

  Future<bool> toggleFavorite() => setFavorite(favorite: !state.isFavorite);

  Future<bool> hide() => _run(RoomInfoAction.hide, () => _rooms.hide(rid));

  Future<bool> reopen() =>
      _run(RoomInfoAction.reopen, () => _operations.reopen(rid));

  Future<bool> markRead() =>
      _run(RoomInfoAction.markRead, () => _rooms.markRead(rid));

  Future<bool> markUnread() =>
      _run(RoomInfoAction.markUnread, () => _rooms.markUnread(rid));

  /// Opuszcza pokój; po sukcesie [RoomInfoState.left].
  /// [forgetHistory]: usuwa też historię pokoju z urządzenia (ARC-09).
  Future<bool> leave({bool forgetHistory = false}) async {
    final done = await _run(
      RoomInfoAction.leave,
      () => _operations.leave(rid, forgetHistory: forgetHistory),
    );
    if (done && !isClosed) emit(state.copyWith(left: true));
    return done;
  }

  Future<bool> saveNotifications(RoomNotificationSettings settings) => _run(
    RoomInfoAction.notifications,
    () => _operations.saveNotifications(rid, settings),
  );

  void clearActionFailure() {
    if (state.actionFailure != null) {
      emit(state.copyWith(actionFailure: () => null, failedAction: () => null));
    }
  }

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
