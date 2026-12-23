import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/room_info/room_members_cubit.dart'
    show PagedStatus;
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

export 'package:flutchat/src/room_info/room_members_cubit.dart'
    show PagedStatus;

/// Co się udało w panelu: komunikat dla użytkownika po akcji.
enum TeamChannelsNotice { added, removed, deleted, autoJoinOn, autoJoinOff }

@immutable
final class TeamChannelsState {
  const TeamChannelsState({
    this.status = PagedStatus.idle,
    this.rooms = const [],
    this.total = 0,
    this.filter = '',
    this.type = TeamRoomFilter.all,
    this.loadingMore = false,
    this.failure,
    this.busy = const {},
    this.actionFailure,
    this.notice,
    this.noticeRoom,
  });

  final PagedStatus status;

  /// Kanały w kolejności serwera (bez głównego pokoju zespołu).
  final List<TeamRoom> rooms;

  /// Liczba wszystkich pasujących na serwerze.
  final int total;

  /// Szukany tekst (nazwa kanału), jak wpisany.
  final String filter;
  final TeamRoomFilter type;
  final bool loadingMore;

  /// Błąd pierwszej albo kolejnej strony.
  final Failure? failure;

  /// Id kanałów, na których trwa akcja.
  final Set<String> busy;

  /// Błąd ostatniej akcji.
  final Failure? actionFailure;

  /// Ostatnia udana akcja i nazwa jej kanału (do komunikatu); zeruje `TeamChannelsCubit.clearNotice`.
  final TeamChannelsNotice? notice;
  final String? noticeRoom;

  bool get hasMore => status == PagedStatus.ready && rooms.length < total;

  TeamChannelsState copyWith({
    PagedStatus? status,
    List<TeamRoom>? rooms,
    int? total,
    String? filter,
    TeamRoomFilter? type,
    bool? loadingMore,
    Failure? Function()? failure,
    Set<String>? busy,
    Failure? Function()? actionFailure,
    (TeamChannelsNotice, String?)? Function()? notice,
  }) {
    final next = notice?.call();
    return TeamChannelsState(
      status: status ?? this.status,
      rooms: rooms ?? this.rooms,
      total: total ?? this.total,
      filter: filter ?? this.filter,
      type: type ?? this.type,
      loadingMore: loadingMore ?? this.loadingMore,
      failure: failure != null ? failure() : this.failure,
      busy: busy ?? this.busy,
      actionFailure: actionFailure != null
          ? actionFailure()
          : this.actionFailure,
      notice: notice == null ? this.notice : next?.$1,
      noticeRoom: notice == null ? noticeRoom : next?.$2,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TeamChannelsState &&
      other.status == status &&
      listEquals(other.rooms, rooms) &&
      other.total == total &&
      other.filter == filter &&
      other.type == type &&
      other.loadingMore == loadingMore &&
      other.failure == failure &&
      setEquals(other.busy, busy) &&
      other.actionFailure == actionFailure &&
      other.notice == notice &&
      other.noticeRoom == noticeRoom;

  @override
  int get hashCode => Object.hash(
    status,
    Object.hashAll(rooms),
    total,
    filter,
    type,
    loadingMore,
    failure,
    Object.hashAllUnordered(busy),
    actionFailure,
    notice,
    noticeRoom,
  );

  @override
  String toString() =>
      'TeamChannelsState($status, ${rooms.length}/$total, "$filter", '
      '${type.name}, więcej: $loadingMore, $failure, $notice)';
}

/// Kanały zespołu [teamId] stronami (`TeamsChannels` oryginału): szukanie po nazwie (po
/// [searchDelay]), filtr wszystkie / automatyczne dołączanie, przełącznik autoJoin,
/// wyjęcie z zespołu, usunięcie kanału i dodanie istniejących.
///
/// Oryginał odświeża listę tylko po własnych akcjach. Tu dodatkowo `changes` (zdarzenia
/// z serwera, np. wiadomość systemowa „dodał kanał do zespołu” albo zmiana pokoju z listy)
/// po [refreshDelay] pobierają od nowa tyle kanałów, ile jest na ekranie, bez czyszczenia
/// listy. Odpowiedzi na nieaktualny filtr są odrzucane.
class TeamChannelsCubit extends Cubit<TeamChannelsState> {
  TeamChannelsCubit({
    required this.teamId,
    required this._api,
    this._deleteRoom,
    Stream<void>? changes,
    this.pageSize = 25,
    this.searchDelay = const Duration(milliseconds: 300),
    this.refreshDelay = const Duration(milliseconds: 300),
  }) : super(const TeamChannelsState()) {
    _changes = changes?.listen((_) => _scheduleRefresh());
  }

  final String teamId;
  final int pageSize;
  final Duration searchDelay;
  final Duration refreshDelay;
  final RcTeamsApi _api;

  /// Usuwa pokój (`rooms.delete`); null: bez usuwania z panelu.
  final Future<void> Function(String rid)? _deleteRoom;
  StreamSubscription<void>? _changes;
  int _generation = 0;
  Timer? _debounce;
  Timer? _refreshTimer;

  Future<TeamRoomPage> _fetch(int offset, int count) => _api.teamRooms(
    teamId,
    filter: state.filter.trim(),
    type: state.type,
    offset: offset,
    count: count,
  );

  /// Pierwsza strona od nowa.
  Future<void> load() async {
    _debounce?.cancel();
    _refreshTimer?.cancel();
    final generation = ++_generation;
    emit(
      state.copyWith(
        status: PagedStatus.loading,
        loadingMore: false,
        failure: () => null,
      ),
    );
    try {
      final page = await _fetch(0, pageSize);
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: PagedStatus.ready,
          rooms: page.rooms,
          total: page.total,
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: PagedStatus.failed,
          rooms: const [],
          total: 0,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  /// Pobiera od nowa tyle kanałów, ile jest na ekranie, bez czyszczenia listy. Błąd
  /// zostawia listę bez zmian.
  Future<void> refresh() async {
    _refreshTimer?.cancel();
    if (state.status != PagedStatus.ready || (_debounce?.isActive ?? false)) {
      if (state.status == PagedStatus.failed) await load();
      return;
    }
    final generation = ++_generation;
    final count = state.rooms.length < pageSize ? pageSize : state.rooms.length;
    try {
      final page = await _fetch(0, count);
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          rooms: page.rooms,
          total: page.total,
          loadingMore: false,
        ),
      );
    } on RcException {
      // Lista zostaje; kolejne zdarzenie albo akcja spróbuje jeszcze raz.
    }
  }

  void _scheduleRefresh() {
    if (isClosed) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer(refreshDelay, () => unawaited(refresh()));
  }

  /// Kolejna strona; nic nie robi, gdy trwa, stron już nie ma albo czeka nowy filtr.
  Future<void> loadMore() async {
    if (!state.hasMore || state.loadingMore || (_debounce?.isActive ?? false)) {
      return;
    }
    final generation = _generation;
    final offset = state.rooms.length;
    emit(state.copyWith(loadingMore: true, failure: () => null));
    try {
      final page = await _fetch(offset, pageSize);
      if (isClosed || generation != _generation) return;
      final known = {for (final room in state.rooms) room.id};
      final added = [
        for (final room in page.rooms)
          if (!known.contains(room.id)) room,
      ];
      final rooms = [...state.rooms, ...added];
      emit(
        state.copyWith(
          loadingMore: false,
          rooms: rooms,
          total: added.isEmpty ? rooms.length : page.total,
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          loadingMore: false,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  /// Szukany tekst; pobiera po [searchDelay] od ostatniej zmiany.
  void setFilter(String text) {
    if (text == state.filter) return;
    _generation++;
    emit(state.copyWith(filter: text));
    _debounce?.cancel();
    _debounce = Timer(searchDelay, () => unawaited(load()));
  }

  /// Wszystkie albo tylko z automatycznym dołączaniem; pobiera od razu.
  Future<void> setType(TeamRoomFilter type) async {
    if (type == state.type) return;
    emit(state.copyWith(type: type, rooms: const [], total: 0));
    await load();
  }

  Future<bool> _onRoom(
    TeamRoom room,
    Future<TeamChannelsState Function(TeamChannelsState)> Function() action,
    TeamChannelsNotice? notice,
  ) async {
    if (state.busy.contains(room.id)) return false;
    emit(
      state.copyWith(
        busy: {...state.busy, room.id},
        actionFailure: () => null,
        notice: () => null,
      ),
    );
    try {
      final update = await action();
      if (!isClosed) {
        emit(
          update(state).copyWith(
            busy: {...state.busy}..remove(room.id),
            notice: notice == null ? null : () => (notice, room.title),
          ),
        );
      }
      return true;
    } on RcException catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            busy: {...state.busy}..remove(room.id),
            actionFailure: () => Failure.fromRc(error),
          ),
        );
      }
      return false;
    }
  }

  TeamChannelsState _without(TeamChannelsState state, String id) {
    final rooms = [
      for (final room in state.rooms)
        if (room.id != id) room,
    ];
    return state.copyWith(
      rooms: rooms,
      total: rooms.length < state.rooms.length ? state.total - 1 : state.total,
    );
  }

  /// Włącza albo wyłącza automatyczne dołączanie nowych członków zespołu do [room].
  Future<bool> setAutoJoin(
    TeamRoom room, {
    required bool autoJoin,
  }) => _onRoom(room, () async {
    final updated = await _api.setTeamRoomAutoJoin(room.id, autoJoin: autoJoin);
    return (TeamChannelsState state) {
      // Filtr „automatyczne dołączanie”: wyłączony kanał już do niego nie pasuje.
      if (!updated.autoJoin && state.type == TeamRoomFilter.autoJoin) {
        return _without(state, room.id);
      }
      return state.copyWith(
        rooms: [
          for (final r in state.rooms)
            if (r.id == room.id)
              r.copyWith(
                autoJoin: updated.autoJoin,
                usersCount: updated.usersCount == 0
                    ? r.usersCount
                    : updated.usersCount,
              )
            else
              r,
        ],
      );
    };
  }, autoJoin ? TeamChannelsNotice.autoJoinOn : TeamChannelsNotice.autoJoinOff);

  /// Wyjmuje [room] z zespołu; kanał zostaje w przestrzeni roboczej.
  Future<bool> remove(TeamRoom room) => _onRoom(room, () async {
    await _api.removeTeamRoom(teamId, room.id);
    return (TeamChannelsState state) => _without(state, room.id);
  }, TeamChannelsNotice.removed);

  /// Usuwa kanał [room] razem z wiadomościami.
  Future<bool> delete(TeamRoom room) => _onRoom(room, () async {
    final delete = _deleteRoom;
    if (delete == null) {
      throw const RcApiException('Usuwanie pokoi niedostępne');
    }
    await delete(room.id);
    return (TeamChannelsState state) => _without(state, room.id);
  }, TeamChannelsNotice.deleted);

  /// Dodaje istniejące pokoje do zespołu, potem pobiera listę od nowa (także po błędzie:
  /// część mogła już zostać dodana).
  Future<bool> addRooms(List<String> roomIds) async {
    if (roomIds.isEmpty) return true;
    emit(state.copyWith(actionFailure: () => null, notice: () => null));
    Failure? failure;
    try {
      await _api.addTeamRooms(teamId, roomIds);
    } on RcException catch (error) {
      failure = Failure.fromRc(error);
    }
    if (isClosed) return failure == null;
    await load();
    if (isClosed) return failure == null;
    emit(
      state.copyWith(
        actionFailure: () => failure,
        notice: failure == null ? () => (TeamChannelsNotice.added, null) : null,
      ),
    );
    return failure == null;
  }

  void clearActionFailure() {
    if (state.actionFailure != null) {
      emit(state.copyWith(actionFailure: () => null));
    }
  }

  void clearNotice() {
    if (state.notice != null) emit(state.copyWith(notice: () => null));
  }

  @override
  Future<void> close() async {
    _debounce?.cancel();
    _refreshTimer?.cancel();
    await _changes?.cancel();
    return super.close();
  }
}
