import 'dart:async';

import 'package:flutchat/src/room/presence_registry.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Rozmówca w rozmowie bezpośredniej jeden na jeden: z `uids` pokoju, a bez nich z `rid`
/// (sklejone identyfikatory obu osób). Null dla innych pokoi i rozmów grupowych.
String? directPeerId(RoomEntry entry, String myId) {
  if (entry.type != RoomType.direct) return null;
  final uids = entry.room?.uids ?? const [];
  if (uids.isNotEmpty) {
    final others = {...uids}..remove(myId);
    return others.length == 1 ? others.single : null;
  }
  final rid = entry.rid;
  if (!rid.contains(myId)) return null;
  final other = rid.replaceFirst(myId, '');
  return other.isEmpty || other == myId ? null : other;
}

/// Wersja awatara przywróconego do domyślnego (zdarzenie bez etagu). Adres bez etagu
/// pamięć podręczna trzyma godzinę, więc pokazałaby jeszcze stare zdjęcie; domyślny awatar
/// jest zawsze taki sam, więc jedna stała wersja wystarcza.
const defaultAvatarEtag = 'default';

@immutable
final class RoomListPeersState {
  const RoomListPeersState({
    this.presence = const {},
    this.avatarEtags = const {},
  });

  /// Obecność według identyfikatora użytkownika.
  final Map<String, UserPresence> presence;

  /// Etagi awatarów zmienionych w czasie pracy, według nazwy użytkownika albo `rid`.
  final Map<String, String> avatarEtags;

  RoomListPeersState copyWith({
    Map<String, UserPresence>? presence,
    Map<String, String>? avatarEtags,
  }) => RoomListPeersState(
    presence: presence ?? this.presence,
    avatarEtags: avatarEtags ?? this.avatarEtags,
  );
}

/// Obecność rozmówców z listy pokoi i własna (do awatara w górnym pasku).
class RoomListPeersCubit extends Cubit<RoomListPeersState> {
  RoomListPeersCubit({
    required this._rest,
    required RcRealtime realtime,
    required this._registry,
    required this._myId,
  }) : super(const RoomListPeersState()) {
    _subscriptions = [
      realtime.statusChanges.listen((status) {
        final was = _connected;
        _connected = status == RealtimeStatus.connected;
        // Po zerwaniu zdarzenia mogły przepaść, więc stan od nowa. Przed połączeniem nie
        // pytamy wcale: pierwsze połączenie i tak pobierze wszystkich naraz.
        if (_connected && !was) unawaited(_load(_ids));
      }),
      realtime.events.listen(_onEvent),
    ];
  }

  final RcRestApi _rest;
  final PresenceRegistry _registry;
  final String _myId;
  late final List<StreamSubscription<Object?>> _subscriptions;
  Set<String> _ids = const {};
  bool _connected = false;
  void Function()? _release;

  /// Śledzi rozmówców z [rooms]; wołane przy każdej zmianie listy.
  void track(List<RoomEntry> rooms) {
    final ids = {_myId, for (final entry in rooms) ?directPeerId(entry, _myId)};
    if (setEquals(ids, _ids)) return;
    final added = ids.difference(_ids);
    final previous = _release;
    // Najpierw nowe, potem zwolnienie starych: wspólni nie wypadają na chwilę ze zbioru.
    _release = _registry.watch(ids);
    previous?.call();
    _ids = ids;
    if (_connected) unawaited(_load(added));
  }

  Future<void> _load(Set<String> ids) async {
    if (ids.isEmpty) return;
    try {
      final loaded = await _rest.presence(ids);
      if (isClosed || loaded.isEmpty) return;
      emit(state.copyWith(presence: {...state.presence, ...loaded}));
    } on RcException catch (error) {
      debugPrint('Obecność na liście pokoi: ${error.runtimeType}');
    }
  }

  void _onEvent(RealtimeEvent event) {
    switch (event) {
      case PresenceChanged(:final userId, :final presence)
          when _ids.contains(userId) && state.presence[userId] != presence:
        emit(state.copyWith(presence: {...state.presence, userId: presence}));
      case AvatarChanged(:final username, :final rid, :final etag):
        final key = username ?? rid;
        if (key == null) return;
        emit(
          state.copyWith(
            avatarEtags: {...state.avatarEtags, key: etag ?? defaultAvatarEtag},
          ),
        );
      default:
    }
  }

  @override
  Future<void> close() async {
    _release?.call();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
