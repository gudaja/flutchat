import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum RoomPreviewStatus { loading, ready, failed }

@immutable
final class RoomPreviewState {
  const RoomPreviewState({
    required this.rules,
    this.status = RoomPreviewStatus.loading,
    this.room,
    this.messages = const [],
    this.hasOlder = false,
    this.loadingOlder = false,
    this.failure,
    this.joining = false,
    this.joinFailure,
    this.joined = false,
  });

  final RoomPreviewStatus status;
  final Room? room;

  /// Historia tylko do odczytu, od najnowszej (jak oś pokoju); pusta bez prawa podglądu.
  final List<Message> messages;
  final bool hasOlder;
  final bool loadingOlder;

  /// Błąd pobrania pokoju albo historii.
  final Failure? failure;
  final bool joining;

  /// Błąd dołączenia. Hasło: [Failure.code] [RoomErrorCodes.joinCodeRequired] albo
  /// [RoomErrorCodes.joinCodeInvalid].
  final Failure? joinFailure;

  /// Należę do pokoju (dołączyłem albo już należałem): ekran otwiera zwykły pokój.
  final bool joined;
  final RoomAdminRules rules;

  bool get needsJoinCode => rules.needsJoinCode;

  bool get wrongJoinCode =>
      joinFailure?.code == RoomErrorCodes.joinCodeInvalid ||
      joinFailure?.code == RoomErrorCodes.joinCodeRequired;

  RoomPreviewState copyWith({
    RoomPreviewStatus? status,
    Room? Function()? room,
    List<Message>? messages,
    bool? hasOlder,
    bool? loadingOlder,
    Failure? Function()? failure,
    bool? joining,
    Failure? Function()? joinFailure,
    bool? joined,
    RoomAdminRules? rules,
  }) => RoomPreviewState(
    status: status ?? this.status,
    room: room != null ? room() : this.room,
    messages: messages ?? this.messages,
    hasOlder: hasOlder ?? this.hasOlder,
    loadingOlder: loadingOlder ?? this.loadingOlder,
    failure: failure != null ? failure() : this.failure,
    joining: joining ?? this.joining,
    joinFailure: joinFailure != null ? joinFailure() : this.joinFailure,
    joined: joined ?? this.joined,
    rules: rules ?? this.rules,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomPreviewState &&
      other.status == status &&
      other.room == room &&
      listEquals(other.messages, messages) &&
      other.hasOlder == hasOlder &&
      other.loadingOlder == loadingOlder &&
      other.failure == failure &&
      other.joining == joining &&
      other.joinFailure == joinFailure &&
      other.joined == joined &&
      other.rules == rules;

  @override
  int get hashCode => Object.hash(
    status,
    room,
    Object.hashAll(messages),
    hasOlder,
    loadingOlder,
    failure,
    joining,
    joinFailure,
    joined,
    rules,
  );

  @override
  String toString() =>
      'RoomPreviewState($status, ${room?.id}, ${messages.length} wiad., '
      'starsze: $hasOlder, $failure, dołączanie: $joining $joinFailure, '
      'dołączony: $joined)';
}

/// Kanał, do którego nie należę: informacje, historia tylko do odczytu (z
/// `preview-c-room`) i dołączenie, także z hasłem.
///
/// Gdy pokój pojawi się na lokalnej liście (dołączenie tu albo na innym urządzeniu),
/// [RoomPreviewState.joined] przechodzi w prawdę.
class RoomPreviewCubit extends Cubit<RoomPreviewState> {
  RoomPreviewCubit({
    required this.rid,
    required RoomRepository rooms,
    required this._operations,
    required Me me,
    StateStreamable<Permissions>? permissions,
    this.pageSize = 50,
  }) : super(
         RoomPreviewState(
           rules: RoomAdminRules(
             me: me,
             permissions: permissions?.state ?? Permissions.unknown,
           ),
         ),
       ) {
    _subscriptions.addAll([
      rooms.watchRoom(rid).listen(_onEntry, onError: (Object _) {}),
      if (permissions != null)
        permissions.stream.listen((value) {
          final hadPreview = state.rules.canPreview;
          _setRules(permissions: value);
          // Prawo podglądu przyszło dopiero teraz.
          if (!hadPreview &&
              state.rules.canPreview &&
              state.status == RoomPreviewStatus.ready &&
              state.messages.isEmpty) {
            unawaited(load());
          }
        }),
    ]);
    unawaited(load());
  }

  final String rid;
  final int pageSize;
  final RoomOperations _operations;
  final _subscriptions = <StreamSubscription<Object?>>[];
  String? _older;
  int _generation = 0;

  void _setRules({
    RoomEntry? Function()? entry,
    Room? room,
    Permissions? permissions,
  }) {
    final rules = state.rules;
    emit(
      state.copyWith(
        rules: RoomAdminRules(
          me: rules.me,
          entry: entry != null ? entry() : rules.entry,
          room: room ?? rules.room,
          permissions: permissions ?? rules.permissions,
          settings: rules.settings,
        ),
      ),
    );
  }

  void _onEntry(RoomEntry? entry) {
    if (isClosed) return;
    _setRules(entry: () => entry);
    if (entry != null && !state.joined) emit(state.copyWith(joined: true));
  }

  /// Pokój i pierwsza strona historii od nowa.
  Future<void> load() async {
    final generation = ++_generation;
    emit(
      state.copyWith(
        status: state.room == null ? RoomPreviewStatus.loading : state.status,
        failure: () => null,
      ),
    );
    try {
      final room = await _operations.fetchRoom(rid);
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(room: () => room));
      _setRules(room: room);
      if (!state.rules.canPreview) {
        emit(
          state.copyWith(
            status: RoomPreviewStatus.ready,
            messages: const [],
            hasOlder: false,
          ),
        );
        return;
      }
      final page = await _operations.previewHistory(rid, count: pageSize);
      if (isClosed || generation != _generation) return;
      _older = page.older;
      emit(
        state.copyWith(
          status: RoomPreviewStatus.ready,
          messages: page.messages,
          hasOlder: page.older != null,
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: state.room == null
              ? RoomPreviewStatus.failed
              : RoomPreviewStatus.ready,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  /// Starsza strona historii; powtórki z granicy strony są pomijane.
  Future<void> loadOlder() async {
    final older = _older;
    if (older == null || state.loadingOlder) return;
    final generation = _generation;
    emit(state.copyWith(loadingOlder: true, failure: () => null));
    try {
      final page = await _operations.previewHistory(
        rid,
        older: older,
        count: pageSize,
      );
      if (isClosed || generation != _generation) return;
      final known = {for (final m in state.messages) m.id};
      final added = [
        for (final m in page.messages)
          if (!known.contains(m.id)) m,
      ];
      // Strona bez nowych wiadomości nie posuwa się dalej.
      _older = added.isEmpty ? null : page.older;
      emit(
        state.copyWith(
          loadingOlder: false,
          messages: [...state.messages, ...added],
          hasOlder: _older != null,
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          loadingOlder: false,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  /// Dołącza; [joinCode] dla pokoju z hasłem. Zwraca, czy się udało.
  Future<bool> join({String? joinCode}) async {
    if (state.joining || state.joined) return state.joined;
    emit(state.copyWith(joining: true, joinFailure: () => null));
    try {
      await _operations.join(rid, joinCode: joinCode?.trim());
      if (!isClosed) emit(state.copyWith(joining: false, joined: true));
      return true;
    } on RcException catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            joining: false,
            joinFailure: () => Failure.fromRc(error),
          ),
        );
      }
      return false;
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
