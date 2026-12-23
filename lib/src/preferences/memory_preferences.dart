import 'dart:async';

import 'package:rc_core/rc_core.dart';

/// [PreferencesRepository] w pamięci, bez serwera: start z preferencji i statusu z logowania,
/// każda zmiana od razu przyjęta. Dla kont, których dane nie mają synchronizacji preferencji.
class MemoryPreferences implements PreferencesRepository {
  MemoryPreferences(Me me)
    : _preferences = UserPreferences(me.preferences),
      _status = OwnStatus(
        presence: me.status == UserPresence.offline
            ? UserPresence.online
            : me.status,
        text: me.statusText ?? '',
      );

  UserPreferences _preferences;
  OwnStatus _status;
  final _preferenceChanges = StreamController<UserPreferences>.broadcast();
  final _statusChanges = StreamController<OwnStatus>.broadcast();

  @override
  UserPreferences get preferences => _preferences;

  @override
  OwnStatus get status => _status;

  @override
  Stream<UserPreferences> watchPreferences() async* {
    yield _preferences;
    yield* _preferenceChanges.stream;
  }

  @override
  Stream<OwnStatus> watchStatus() async* {
    yield _status;
    yield* _statusChanges.stream;
  }

  @override
  Future<void> updatePreferences(Map<String, Object?> changes) async {
    _preferences = _preferences.merge(changes);
    _preferenceChanges.add(_preferences);
  }

  @override
  Future<void> setStatus(UserPresence presence, {String? text}) async {
    _status = _status.copyWith(presence: presence, text: text);
    _statusChanges.add(_status);
  }

  @override
  Future<void> refresh() async {}
}
