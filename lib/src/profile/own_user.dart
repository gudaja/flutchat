import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Dane zalogowanego użytkownika na bieżąco (NAP-15). Sesja zapamiętuje je przy logowaniu,
/// a imię, nazwa i awatar mogą się potem zmienić, także na innym urządzeniu: przychodzą
/// wtedy zdarzeniami `userData` i `updateAvatar`. Zmian z czasu bez połączenia zdarzenia nie
/// niosą, więc po każdym połączeniu dane są pobierane od nowa. Role globalne zmieniają się
/// zdarzeniem `roles-change`.
class OwnUser extends ValueNotifier<Me> {
  OwnUser(
    super.me, {
    required Stream<RealtimeEvent> events,
    required Stream<RealtimeStatus> status,
    required this._fetch,
  }) {
    _subscriptions.addAll([
      events.listen(_onEvent, onError: (Object _) {}),
      status.listen((status) {
        if (status == RealtimeStatus.connected) unawaited(_refresh());
      }, onError: (Object _) {}),
    ]);
  }

  final Future<Me> Function() _fetch;
  final _subscriptions = <StreamSubscription<Object?>>[];
  bool _disposed = false;

  Future<void> _refresh() async {
    try {
      final me = await _fetch();
      if (!_disposed && me.id == value.id) value = me;
    } on RcException catch (error) {
      debugPrint('Dane konta: ${error.runtimeType}');
    }
  }

  void _onEvent(RealtimeEvent event) {
    switch (event) {
      case OwnUserChanged(:final diff):
        var me = value;
        if (diff.containsKey('name')) {
          me = me.copyWith(name: _text(diff['name']));
        }
        if (_text(diff['username']) case final username?) {
          me = me.copyWith(username: username);
        }
        if (diff.containsKey('avatarETag')) {
          me = me.copyWith(avatarETag: _text(diff['avatarETag']));
        }
        value = me;
      // Rola globalna nadana albo odebrana na serwerze (NAP-30); `userData` jej nie niesie.
      case UserRoleChanged(
            :final userId,
            :final role,
            :final added,
            scope: null,
          )
          when userId == value.id:
        final roles = [
          for (final mine in value.roles)
            if (mine != role) mine,
          if (added) role,
        ];
        value = value.copyWith(roles: roles);
      case AvatarChanged(:final username, :final etag)
          when username != null && username == value.username:
        value = value.copyWith(avatarETag: etag);
      default:
    }
  }

  static String? _text(Object? value) =>
      value is String && value.isNotEmpty ? value : null;

  @override
  void dispose() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
