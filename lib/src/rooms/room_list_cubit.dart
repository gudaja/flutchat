import 'dart:async';

import 'package:flutchat/src/preferences/room_list_order.dart';
import 'package:flutchat/src/rooms/search_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum RoomListStatus { loading, ready, failed }

@immutable
final class RoomListState {
  const RoomListState({
    this.status = RoomListStatus.loading,
    this.rooms = const [],
    this.query = '',
    this.preferences = UserPreferences.empty,
    this.settings = const ServerSettings({}),
  });

  final RoomListStatus status;

  /// Wszystkie pokoje w kolejności z repozytorium (od ostatnio aktywnego).
  final List<RoomEntry> rooms;
  final String query;

  /// Preferencje konta: sortowanie, grupowanie, gęstość i awatary listy.
  final UserPreferences preferences;

  /// Ustawienia serwera (`UI_Use_Real_Name`, `Favorite_Rooms`, `Discussion_enabled`).
  final ServerSettings settings;

  /// Ustawienie serwera `UI_Use_Real_Name`: wpływa na tytuły rozmów bezpośrednich.
  bool get useRealName => settings.useRealName;

  RoomListOrder get order => RoomListOrder.from(preferences, settings);

  String titleOf(RoomEntry entry) => entry.title(useRealName: useRealName);

  /// Pokoje pasujące do [query] (bez rozróżniania wielkości liter i znaków diakrytycznych).
  /// Przedrostek `@` zawęża do rozmów bezpośrednich, `#` do pozostałych pokoi.
  List<RoomEntry> get visible {
    final text = query.trim();
    final mention = text.startsWith('@') || text.startsWith('#')
        ? text[0]
        : null;
    final key = searchKey(mention == null ? text : text.substring(1).trim());
    if (key.isEmpty && mention == null) return rooms;
    return [
      for (final entry in rooms)
        if ((mention != '@' || entry.type == RoomType.direct) &&
            (mention != '#' || entry.type != RoomType.direct) &&
            (searchKey(titleOf(entry)).contains(key) ||
                searchKey(entry.subscription.name).contains(key)))
          entry,
    ];
  }

  /// Niepuste sekcje widocznych pokoi według preferencji ([groupRooms]).
  List<RoomSection> get groups => groupRooms(visible, order);

  static final _index = Expando<Map<String, RoomEntry>>('RoomListState');

  /// Pokój o identyfikatorze [rid] (słownik budowany raz na listę).
  RoomEntry? entry(String rid) =>
      (_index[rooms] ??= {for (final e in rooms) e.rid: e})[rid];

  RoomListState copyWith({
    RoomListStatus? status,
    List<RoomEntry>? rooms,
    String? query,
    UserPreferences? preferences,
    ServerSettings? settings,
  }) => RoomListState(
    status: status ?? this.status,
    rooms: rooms ?? this.rooms,
    query: query ?? this.query,
    preferences: preferences ?? this.preferences,
    settings: settings ?? this.settings,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomListState &&
      other.status == status &&
      listEquals(other.rooms, rooms) &&
      other.query == query &&
      other.preferences == preferences &&
      other.settings == settings;

  @override
  int get hashCode =>
      Object.hash(status, Object.hashAll(rooms), query, preferences, settings);

  @override
  String toString() =>
      'RoomListState($status, ${rooms.length} pokoi, "$query", '
      'realName: $useRealName)';
}

/// Lista pokoi konta z filtrem po nazwie, ułożona według preferencji konta.
class RoomListCubit extends Cubit<RoomListState> {
  RoomListCubit(this._account, {this._preferences})
    : super(
        RoomListState(
          preferences: _preferences?.preferences ?? UserPreferences.empty,
        ),
      ) {
    _listen();
  }

  final AccountRepository _account;
  final PreferencesRepository? _preferences;
  StreamSubscription<UserPreferences>? _preferenceChanges;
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
      (settings) => emit(state.copyWith(settings: settings)),
      // Bez ustawień serwera zostają domyślne; lista działa dalej.
      onError: (Object error) {},
    );
    _preferenceChanges = _preferences?.watchPreferences().listen(
      (preferences) => emit(state.copyWith(preferences: preferences)),
      onError: (Object error) {},
    );
  }

  Future<void> _cancel() async {
    await _rooms?.cancel();
    await _settings?.cancel();
    await _preferenceChanges?.cancel();
  }

  @override
  Future<void> close() async {
    _closing = true;
    await _cancel();
    return super.close();
  }
}
