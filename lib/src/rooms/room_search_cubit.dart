import 'dart:async';

import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/rooms/search_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Wynik szukania na serwerze, którego nie ma na liście pokoi.
@immutable
sealed class RoomSearchItem {
  const RoomSearchItem();
}

/// Kanał albo grupa z serwera, do których nie należę.
final class ServerRoomResult extends RoomSearchItem {
  const ServerRoomResult(this.room);

  final Room room;

  @override
  bool operator ==(Object other) =>
      other is ServerRoomResult && other.room == room;

  @override
  int get hashCode => room.hashCode;
}

/// Ukryty pokój, do którego należę: spotlight go nie zwraca, a lista go nie pokazuje.
final class HiddenRoomResult extends RoomSearchItem {
  const HiddenRoomResult(this.entry);

  final RoomEntry entry;

  @override
  bool operator ==(Object other) =>
      other is HiddenRoomResult && other.entry == entry;

  @override
  int get hashCode => entry.hashCode;
}

/// Osoba z serwera, z którą nie mam jeszcze rozmowy; wybór ją otwiera.
final class ServerUserResult extends RoomSearchItem {
  const ServerUserResult(this.user);

  final UserRef user;

  @override
  bool operator ==(Object other) =>
      other is ServerUserResult && other.user == user;

  @override
  int get hashCode => user.hashCode;
}

@immutable
final class RoomSearchState {
  const RoomSearchState({
    this.items = const [],
    this.loading = false,
    this.failed = false,
  });

  /// Ukryte pokoje, potem wyniki serwera bez pokoi i rozmów, które już mam.
  final List<RoomSearchItem> items;

  /// Serwer jeszcze nie odpowiedział na bieżące zapytanie.
  final bool loading;

  /// Serwer nie odpowiedział (np. brak sieci): widać tylko pokoje z listy.
  final bool failed;

  @override
  bool operator ==(Object other) =>
      other is RoomSearchState &&
      listEquals(other.items, items) &&
      other.loading == loading &&
      other.failed == failed;

  @override
  int get hashCode => Object.hash(Object.hashAll(items), loading, failed);
}

/// Część szukania pokoi (Ctrl+K) z serwera, jak `NavBarSearch` oryginału: `spotlight` po
/// [debounce] od ostatniej zmiany tekstu, dodawany pod pokojami z listy. `@` zawęża do osób,
/// `#` do pokoi (serwer rozumie te przedrostki). Nowe zapytanie przerywa poprzednie.
class RoomSearchCubit extends Cubit<RoomSearchState> {
  RoomSearchCubit({
    required AccountRepository account,
    required this._rest,
    required this._me,
    this._clock = const SystemRoomClock(),
    this.debounce = const Duration(milliseconds: 500),
  }) : super(const RoomSearchState()) {
    _rooms = account.rooms.watchRooms(includeHidden: true).listen((rooms) {
      _local = rooms;
      _publish();
    }, onError: (Object error) {});
  }

  final RcRestApi _rest;
  final Me _me;
  final RoomClock _clock;
  final Duration debounce;

  late final StreamSubscription<List<RoomEntry>> _rooms;
  List<RoomEntry> _local = const [];
  String _text = '';
  Timer? _timer;
  RcCancelToken? _cancel;

  /// Wyniki serwera i tekst, dla którego przyszły.
  ({String text, List<RoomSearchItem> items})? _server;
  var _loading = false;
  var _failed = false;

  void search(String text) {
    if (text == _text) return;
    _text = text;
    _timer?.cancel();
    _cancel?.cancel();
    _cancel = null;
    _failed = false;
    _loading = _parse(text).$2.isNotEmpty;
    if (_loading) {
      _timer = _clock.timer(debounce, () => unawaited(_fetch(text)));
    }
    _publish();
  }

  Future<void> _fetch(String text) async {
    final token = _cancel = RcCancelToken();
    try {
      final found = await _rest.spotlight(text.trim(), cancel: token);
      if (isClosed || token.isCancelled) return;
      _server = (
        text: text,
        items: [
          for (final user in found.users)
            if (user.id != _me.id && (user.username ?? '').isNotEmpty)
              ServerUserResult(user),
          for (final room in found.rooms) ServerRoomResult(room),
        ],
      );
    } on RcCancelledException {
      return;
    } on RcException catch (error) {
      if (isClosed || token.isCancelled) return;
      debugPrint('Szukanie na serwerze: ${error.runtimeType}');
      _failed = true;
    }
    _loading = false;
    _publish();
  }

  static (String?, String) _parse(String text) {
    final trimmed = text.trim();
    if (trimmed.startsWith('@') || trimmed.startsWith('#')) {
      return (trimmed[0], trimmed.substring(1).trim());
    }
    return (null, trimmed);
  }

  static bool _matches(String key, Iterable<String?> texts) => texts.any(
    (text) => text != null && text.isNotEmpty && searchKey(text).contains(key),
  );

  void _publish() {
    if (isClosed) return;
    final (mention, name) = _parse(_text);
    if (name.isEmpty) {
      return emit(RoomSearchState(loading: _loading, failed: _failed));
    }
    final key = searchKey(name);
    final hidden = [
      for (final entry in _local)
        if (!entry.subscription.open &&
            (mention != '@' || entry.type == RoomType.direct) &&
            (mention != '#' || entry.type != RoomType.direct) &&
            _matches(key, [
              entry.subscription.name,
              entry.subscription.friendlyName,
            ]))
          HiddenRoomResult(entry),
    ];
    final server = _server;
    if (server == null) {
      return emit(
        RoomSearchState(items: hidden, loading: _loading, failed: _failed),
      );
    }
    final current = server.text == _text;
    final rids = {for (final entry in _local) entry.rid};
    final directs = {
      for (final entry in _local)
        if (entry.type == RoomType.direct) entry.subscription.name,
    };
    // Wyniki poprzedniego zapytania zostają, dopóki pasują do bieżącego tekstu.
    bool fits(RoomSearchItem item) => switch (item) {
      HiddenRoomResult() => false,
      ServerRoomResult(:final room) =>
        !rids.contains(room.id) &&
            (current ||
                mention != '@' &&
                    _matches(key, [room.name, room.friendlyName])),
      ServerUserResult(:final user) =>
        !directs.contains(user.username) &&
            (current ||
                mention != '#' && _matches(key, [user.username, user.name])),
    };
    emit(
      RoomSearchState(
        items: [
          ...hidden,
          for (final item in server.items)
            if (fits(item)) item,
        ],
        loading: _loading,
        failed: _failed,
      ),
    );
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    _cancel?.cancel();
    await _rooms.cancel();
    return super.close();
  }
}
