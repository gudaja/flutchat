import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

@immutable
final class PreferencesState {
  const PreferencesState({
    this.preferences = UserPreferences.empty,
    this.status = const OwnStatus(),
    this.saving = 0,
    this.failure,
  });

  /// Preferencje razem ze zmianami w toku (te widać od razu).
  final UserPreferences preferences;
  final OwnStatus status;

  /// Ile zapisów trwa.
  final int saving;

  /// Ostatni nieudany zapis; zmiana już wróciła do poprzedniej wartości.
  final Failure? failure;

  bool get isSaving => saving > 0;

  PreferencesState copyWith({
    UserPreferences? preferences,
    OwnStatus? status,
    int? saving,
    Failure? Function()? failure,
  }) => PreferencesState(
    preferences: preferences ?? this.preferences,
    status: status ?? this.status,
    saving: saving ?? this.saving,
    failure: failure != null ? failure() : this.failure,
  );

  @override
  bool operator ==(Object other) =>
      other is PreferencesState &&
      other.preferences == preferences &&
      other.status == status &&
      other.saving == saving &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(preferences, status, saving, failure);

  @override
  String toString() =>
      'PreferencesState($preferences, $status, zapisy: $saving, $failure)';
}

/// Preferencje i własny status: odczyt na żywo z [PreferencesRepository] i zapis pojedynczych
/// ustawień. Zmiana widać od razu; po błędzie wraca poprzednia wartość, a [PreferencesState.failure]
/// mówi, co poszło nie tak.
class PreferencesCubit extends Cubit<PreferencesState> {
  PreferencesCubit(this._repository)
    : super(
        PreferencesState(
          preferences: _repository.preferences,
          status: _repository.status,
        ),
      ) {
    _subscriptions.addAll([
      _repository.watchPreferences().listen(
        (preferences) => emit(state.copyWith(preferences: preferences)),
        onError: (Object _) {},
      ),
      _repository.watchStatus().listen(
        (status) => emit(state.copyWith(status: status)),
        onError: (Object _) {},
      ),
    ]);
  }

  final PreferencesRepository _repository;
  final _subscriptions = <StreamSubscription<Object?>>[];

  /// Zapisuje zmienione klucze ([PreferenceKeys]); zwraca, czy serwer je przyjął.
  Future<bool> update(Map<String, Object?> changes) =>
      _save(() => _repository.updatePreferences(changes));

  Future<bool> setSortBy(RoomSortBy value) =>
      update({PreferenceKeys.sidebarSortby: value.name});

  Future<bool> setGroupByType({required bool enabled}) =>
      update({PreferenceKeys.sidebarGroupByType: enabled});

  Future<bool> setShowUnread({required bool enabled}) =>
      update({PreferenceKeys.sidebarShowUnread: enabled});

  Future<bool> setShowFavorites({required bool enabled}) =>
      update({PreferenceKeys.sidebarShowFavorites: enabled});

  Future<bool> setViewMode(SidebarViewMode value) =>
      update({PreferenceKeys.sidebarViewMode: value.name});

  Future<bool> setSidebarDisplayAvatar({required bool enabled}) =>
      update({PreferenceKeys.sidebarDisplayAvatar: enabled});

  Future<bool> setClockMode(ClockMode value) =>
      update({PreferenceKeys.clockMode: value.value});

  Future<bool> setSendOnEnter(SendOnEnter value) =>
      update({PreferenceKeys.sendOnEnter: value.name});

  Future<bool> setDesktopNotifications(NotificationLevel value) =>
      update({PreferenceKeys.desktopNotifications: value.value});

  Future<bool> setPushNotifications(NotificationLevel value) =>
      update({PreferenceKeys.pushNotifications: value.value});

  /// E-mail: tylko [NotificationLevel.mentions] albo [NotificationLevel.nothing].
  Future<bool> setEmailNotifications(NotificationLevel value) {
    if (value != NotificationLevel.mentions &&
        value != NotificationLevel.nothing) {
      throw ArgumentError.value(
        value,
        'value',
        'e-mail: mentions albo nothing',
      );
    }
    return update({PreferenceKeys.emailNotificationMode: value.value});
  }

  /// Dźwięk nowej wiadomości: id dźwięku albo `none`.
  Future<bool> setNewMessageSound(String sound) =>
      update({PreferenceKeys.newMessageNotification: sound});

  /// Dźwięk nowego pokoju: id dźwięku albo `none`.
  Future<bool> setNewRoomSound(String sound) =>
      update({PreferenceKeys.newRoomNotification: sound});

  /// Głośność powiadomień 0…100.
  Future<bool> setNotificationsVolume(int volume) =>
      update({PreferenceKeys.notificationsSoundVolume: volume.clamp(0, 100)});

  Future<bool> setMuteFocusedConversations({required bool enabled}) =>
      update({PreferenceKeys.muteFocusedConversations: enabled});

  Future<bool> setUnreadAlert({required bool enabled}) =>
      update({PreferenceKeys.unreadAlert: enabled});

  Future<bool> setAlsoSendThreadToChannel(ThreadToChannel value) =>
      update({PreferenceKeys.alsoSendThreadToChannel: value.value});

  /// Własny status i opis; [text] null zostawia opis bez zmian.
  Future<bool> setStatus(UserPresence presence, {String? text}) =>
      _save(() => _repository.setStatus(presence, text: text?.trim()));

  /// Własny opis statusu bez zmiany obecności.
  Future<bool> setStatusText(String text) =>
      setStatus(state.status.presence, text: text);

  void clearFailure() {
    if (state.failure != null) emit(state.copyWith(failure: () => null));
  }

  Future<bool> _save(Future<void> Function() action) async {
    emit(state.copyWith(saving: state.saving + 1, failure: () => null));
    try {
      await action();
      if (!isClosed) emit(state.copyWith(saving: state.saving - 1));
      return true;
    } on RcException catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            saving: state.saving - 1,
            failure: () => Failure.fromRc(error),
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
