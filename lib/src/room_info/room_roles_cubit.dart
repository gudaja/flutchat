import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Wiadomości systemowe, po których role w pokoju trzeba pobrać od nowa.
const _roleMessages = {
  'subscription-role-added',
  'subscription-role-removed',
  'new-owner',
  'owner-removed',
  'new-moderator',
  'moderator-removed',
  'new-leader',
  'leader-removed',
};

/// Role w pokoju według użytkownika (`rooms.roles`): tagi przy nazwisku w wiadomościach
/// i akcje karty użytkownika.
@immutable
final class RoomRolesState {
  const RoomRolesState([this.byUser = const {}]);

  /// Role (`owner`, `moderator`, `leader`) według id użytkownika.
  final Map<String, List<String>> byUser;

  List<String> of(String userId) => byUser[userId] ?? const [];

  @override
  bool operator ==(Object other) =>
      other is RoomRolesState &&
      mapEquals(
        other.byUser.map((k, v) => MapEntry(k, v.join(','))),
        byUser.map((k, v) => MapEntry(k, v.join(','))),
      );

  @override
  int get hashCode => Object.hashAllUnordered(
    byUser.entries.map((e) => Object.hash(e.key, e.value.join(','))),
  );
}

/// Pobiera role w pokoju na starcie, na żądanie (`refresh`, np. po zmianie roli tutaj)
/// i po każdej nowej wiadomości systemowej o zmianie roli z `systemMessages`: tak zmiany
/// z innych urządzeń przychodzą na żywo bez osobnej subskrypcji. Bez `api` stan jest pusty.
class RoomRolesCubit extends Cubit<RoomRolesState> {
  RoomRolesCubit({
    required this.rid,
    required RcRoomModerationApi? api,
    Stream<Iterable<Message>>? systemMessages,
    bool fetchNow = true,
  }) : _api = api,
       super(const RoomRolesState()) {
    if (api == null) return;
    _subscription = systemMessages?.listen(_onMessages);
    if (fetchNow) unawaited(refresh());
  }

  final String rid;
  final RcRoomModerationApi? _api;
  StreamSubscription<Iterable<Message>>? _subscription;
  final _seen = <String>{};
  bool _first = true;
  int _generation = 0;

  void _onMessages(Iterable<Message> messages) {
    final fresh = [
      for (final message in messages)
        if (_roleMessages.contains(message.systemType) && _seen.add(message.id))
          message,
    ];
    // Wiadomości z historii przy otwarciu pokoju nie są zmianą.
    if (_first) {
      _first = false;
      return;
    }
    if (fresh.isNotEmpty) unawaited(refresh());
  }

  /// Pobiera role od nowa; błąd zostawia poprzednie (tagi są tylko dodatkiem).
  Future<void> refresh() async {
    final api = _api;
    if (api == null) return;
    final generation = ++_generation;
    try {
      final holders = await api.roomRoles(rid);
      if (isClosed || generation != _generation) return;
      emit(
        RoomRolesState({
          for (final holder in holders)
            if (holder.user.id.isNotEmpty) holder.user.id: holder.roles,
        }),
      );
    } on RcException {
      // Następna próba przy kolejnej zmianie.
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
