import 'dart:async';

import 'package:flutchat/src/preferences/preferences_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/room_admin_fakes.dart';

void main() {
  late FakePreferencesRepository repository;

  setUp(() {
    repository = FakePreferencesRepository(
      const UserPreferences({'sidebarSortby': 'activity'}),
    );
  });

  PreferencesCubit cubit() {
    final created = PreferencesCubit(repository);
    addTearDown(created.close);
    return created;
  }

  test('stan początkowy i zmiany z serwera na żywo', () async {
    final prefs = cubit();
    expect(prefs.state.preferences.sortBy, RoomSortBy.activity);
    repository.serverChange({'sidebarSortby': 'alphabetical'});
    await pumpEventQueue();
    expect(prefs.state.preferences.sortBy, RoomSortBy.alphabetical);
  });

  test('zapis pojedynczych preferencji: klucze i wartości serwera', () async {
    final prefs = cubit();
    await prefs.setSortBy(RoomSortBy.alphabetical);
    await prefs.setGroupByType(enabled: false);
    await prefs.setShowUnread(enabled: true);
    await prefs.setShowFavorites(enabled: false);
    await prefs.setClockMode(ClockMode.h24);
    await prefs.setSendOnEnter(SendOnEnter.alternative);
    await prefs.setDesktopNotifications(NotificationLevel.mentions);
    await prefs.setPushNotifications(NotificationLevel.nothing);
    await prefs.setEmailNotifications(NotificationLevel.nothing);
    await prefs.setNewMessageSound('none');
    await prefs.setNewRoomSound('door');
    await prefs.setNotificationsVolume(150);
    await prefs.setMuteFocusedConversations(enabled: false);
    await prefs.setUnreadAlert(enabled: false);
    await prefs.setAlsoSendThreadToChannel(ThreadToChannel.never);
    await prefs.setViewMode(SidebarViewMode.condensed);
    await prefs.setSidebarDisplayAvatar(enabled: false);
    expect(repository.calls, [
      'update {sidebarSortby: alphabetical}',
      'update {sidebarGroupByType: false}',
      'update {sidebarShowUnread: true}',
      'update {sidebarShowFavorites: false}',
      'update {clockMode: 2}',
      'update {sendOnEnter: alternative}',
      'update {desktopNotifications: mentions}',
      'update {pushNotifications: nothing}',
      'update {emailNotificationMode: nothing}',
      'update {newMessageNotification: none}',
      'update {newRoomNotification: door}',
      'update {notificationsSoundVolume: 100}',
      'update {muteFocusedConversations: false}',
      'update {unreadAlert: false}',
      'update {alsoSendThreadToChannel: never}',
      'update {sidebarViewMode: condensed}',
      'update {sidebarDisplayAvatar: false}',
    ]);
    final p = prefs.state.preferences;
    expect(p.sortBy, RoomSortBy.alphabetical);
    expect(p.clockMode, ClockMode.h24);
    expect(p.sendOnEnter, SendOnEnter.alternative);
    expect(
      () => prefs.setEmailNotifications(NotificationLevel.all),
      throwsArgumentError,
    );
  });

  test('zmiana widać od razu; błąd: wraca i failure', () async {
    final prefs = cubit();
    final gate = Completer<void>();
    repository
      ..gate = gate
      ..error = const RcNetworkException('x');
    final saving = prefs.setClockMode(ClockMode.h12);
    await pumpEventQueue();
    expect(prefs.state.preferences.clockMode, ClockMode.h12);
    expect(prefs.state.isSaving, isTrue);
    gate.complete();
    expect(await saving, isFalse);
    await pumpEventQueue();
    expect(prefs.state.preferences.clockMode, ClockMode.byServer);
    expect(prefs.state.isSaving, isFalse);
    expect(prefs.state.failure?.kind.name, 'network');
    prefs.clearFailure();
    expect(prefs.state.failure, isNull);
  });

  test('status i opis', () async {
    final prefs = cubit();
    expect(
      await prefs.setStatus(UserPresence.busy, text: ' Spotkanie '),
      isTrue,
    );
    await pumpEventQueue();
    expect(
      prefs.state.status,
      const OwnStatus(presence: UserPresence.busy, text: 'Spotkanie'),
    );
    expect(await prefs.setStatusText('Obiad'), isTrue);
    await pumpEventQueue();
    expect(prefs.state.status.presence, UserPresence.busy);
    expect(prefs.state.status.text, 'Obiad');
    repository.error = const RcForbiddenException('nie');
    expect(await prefs.setStatus(UserPresence.away), isFalse);
    expect(prefs.state.failure?.kind.name, 'forbidden');
    expect(repository.calls, [
      'status busy Spotkanie',
      'status busy Obiad',
      'status away',
    ]);
  });
}
