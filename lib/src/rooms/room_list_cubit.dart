import 'dart:async';

import 'package:flutchat/src/rooms/search_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum RoomListStatus { loading, ready, failed }

/// Grupy listy w kolejności oryginału przy domyślnych preferencjach (ulubione i podział
/// według rodzaju, bez osobnej grupy nieprzeczytanych).
enum RoomGroup { favorites, teams, discussions, channels, direct, other }

@immutable
final class RoomListState {
  const RoomListState({
    this.status = RoomListStatus.loading,
    this.rooms = const [],
    this.query = '',
    this.useRealName = false,
  });

  final RoomListStatus status;

  /// Wszystkie pokoje w kolejności z repozytorium (od ostatnio aktywnego).
  final List<RoomEntry> rooms;
  final String query;

  /// Ustawienie serwera `UI_Use_Real_Name`: wpływa na tytuły rozmów bezpośrednich.
  final bool useRealName;

  String titleOf(RoomEntry entry) => entry.title(useRealName: useRealName);

  /// Pokoje pasujące do [query] (bez rozróżniania wielkości liter i znaków diakrytycznych).
  List<RoomEntry> get visible {
    final key = searchKey(query.trim());
    if (key.isEmpty) return rooms;
    return [
      for (final entry in rooms)
        if (searchKey(titleOf(entry)).contains(key) ||
            searchKey(entry.subscription.name).contains(key))
          entry,
    ];
  }

  /// Niepuste grupy widocznych pokoi, każda w kolejności z repozytorium.
  List<(RoomGroup, List<RoomEntry>)> get groups {
    final byGroup = <RoomGroup, List<RoomEntry>>{};
    for (final entry in visible) {
      (byGroup[groupOf(entry)] ??= []).add(entry);
    }
    return [
      for (final group in RoomGroup.values)
        if (byGroup[group] case final rooms?) (group, rooms),
    ];
  }

  /// Grupa pokoju (`useRoomList` w kliencie web).
  static RoomGroup groupOf(RoomEntry entry) {
    final room = entry.room;
    if (entry.subscription.favorite) return RoomGroup.favorites;
    if (room?.teamMain ?? false) return RoomGroup.teams;
    if (room?.parentRoomId != null) return RoomGroup.discussions;
    return switch (entry.type) {
      RoomType.channel ||
      RoomType.privateGroup ||
      RoomType.unknown => RoomGroup.channels,
      RoomType.direct => RoomGroup.direct,
      RoomType.omnichannel => RoomGroup.other,
    };
  }

  static final _index = Expando<Map<String, RoomEntry>>('RoomListState');

  /// Pokój o identyfikatorze [rid] (słownik budowany raz na listę).
  RoomEntry? entry(String rid) =>
      (_index[rooms] ??= {for (final e in rooms) e.rid: e})[rid];

  RoomListState copyWith({
    RoomListStatus? status,
    List<RoomEntry>? rooms,
    String? query,
    bool? useRealName,
  }) => RoomListState(
    status: status ?? this.status,
    rooms: rooms ?? this.rooms,
    query: query ?? this.query,
    useRealName: useRealName ?? this.useRealName,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomListState &&
      other.status == status &&
      listEquals(other.rooms, rooms) &&
      other.query == query &&
      other.useRealName == useRealName;

  @override
  int get hashCode =>
      Object.hash(status, Object.hashAll(rooms), query, useRealName);

  @override
  String toString() =>
      'RoomListState($status, ${rooms.length} pokoi, "$query", '
      'realName: $useRealName)';
}

/// Lista pokoi konta z filtrem po nazwie.
class RoomListCubit extends Cubit<RoomListState> {
  RoomListCubit(this._account) : super(const RoomListState()) {
    _listen();
  }

  final AccountRepository _account;
  StreamSubscription<List<RoomEntry>>? _rooms;
  StreamSubscription<ServerSettings>? _settings;

  // Ustawiane na początku [close]; samo `isClosed` zmienia się dopiero po anulowaniu
  // subskrypcji, więc nie chroni przed [retry], które czeka w tym samym czasie.
  bool _closing = false;

  void search(String query) => emit(state.copyWith(query: query));

  /// Ponowna próba po błędzie odczytu.
  Future<void> retry() async {
    // Stan zmieniany przed czekaniem: drugie wywołanie w tym czasie nie założy drugiej pary
    // subskrypcji, której nikt by nie anulował (emitowałaby po zamknięciu cubita).
    if (state.status != RoomListStatus.failed) return;
    emit(state.copyWith(status: RoomListStatus.loading));
    await _cancel();
    if (_closing) return;
    _listen();
  }

  void _listen() {
    _rooms = _account.rooms.watchRooms().listen(
      (rooms) =>
          emit(state.copyWith(status: RoomListStatus.ready, rooms: rooms)),
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Lista pokoi: ${error.runtimeType}');
        // Treść błędu bazy bywa z danymi rozmów, więc tylko w wersji deweloperskiej.
        if (kDebugMode) debugPrint('$error\n$stackTrace');
        emit(state.copyWith(status: RoomListStatus.failed));
      },
    );
    _settings = _account.watchSettings().listen(
      (settings) => emit(state.copyWith(useRealName: settings.useRealName)),
      // Bez ustawień serwera zostają domyślne; lista działa dalej.
      onError: (Object error) {},
    );
  }

  Future<void> _cancel() async {
    await _rooms?.cancel();
    await _settings?.cancel();
  }

  @override
  Future<void> close() async {
    _closing = true;
    await _cancel();
    return super.close();
  }
}
