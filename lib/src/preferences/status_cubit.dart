import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Najdłuższy opis statusu, jak w kliencie web (`USER_STATUS_TEXT_MAX_LENGTH`).
const statusTextMaxLength = 120;

/// Jak długo ma trwać status ustawiony w oknie „Własny status” (`STATUS_DURATION_OPTIONS`).
enum StatusDuration {
  /// Bez wygaśnięcia.
  forever,
  minutes30,
  hour1,

  /// Wybrana data i godzina.
  custom;

  /// Kiedy status wygaśnie przy wyborze o [now]; [custom] bierze [at].
  DateTime? expiresAt(DateTime now, {DateTime? at}) => switch (this) {
    forever => null,
    minutes30 => now.add(const Duration(minutes: 30)),
    hour1 => now.add(const Duration(hours: 1)),
    custom => at,
  };
}

@immutable
final class StatusState {
  const StatusState({
    this.status = const OwnStatus(),
    this.custom = const [],
    this.expiresAt,
    this.failure,
  });

  final OwnStatus status;

  /// Statusy administratora (`custom-user-status.list`).
  final List<CustomUserStatus> custom;

  /// Kiedy bieżący status wygasa; null: nigdy.
  final DateTime? expiresAt;
  final Failure? failure;

  StatusState copyWith({
    OwnStatus? status,
    List<CustomUserStatus>? custom,
    DateTime? Function()? expiresAt,
    Failure? Function()? failure,
  }) => StatusState(
    status: status ?? this.status,
    custom: custom ?? this.custom,
    expiresAt: expiresAt != null ? expiresAt() : this.expiresAt,
    failure: failure != null ? failure() : this.failure,
  );

  @override
  bool operator ==(Object other) =>
      other is StatusState &&
      other.status == status &&
      listEquals(other.custom, custom) &&
      other.expiresAt == expiresAt &&
      other.failure == failure;

  @override
  int get hashCode =>
      Object.hash(status, Object.hashAll(custom), expiresAt, failure);
}

/// Własny status w menu konta: obecność, opis, czas wygaśnięcia i statusy administratora.
///
/// Bez [RcStatusApi] (np. atrapa w testach) status idzie przez [PreferencesRepository],
/// bez wygaśnięcia i bez statusów administratora.
class StatusCubit extends Cubit<StatusState> {
  StatusCubit({required this._preferences, this._api})
    : super(StatusState(status: _preferences.status)) {
    _subscription = _preferences.watchStatus().listen((status) {
      final changed = status != state.status;
      emit(state.copyWith(status: status));
      if (changed) unawaited(_loadExpiry());
    }, onError: (Object _) {});
    // Menu konta powstaje z bieżącego stanu, więc dane muszą być gotowe przed pierwszym
    // otwarciem; otwarcie menu je tylko odświeża.
    unawaited(load());
  }

  final PreferencesRepository _preferences;
  final RcStatusApi? _api;
  late final StreamSubscription<OwnStatus> _subscription;

  /// Wczytuje statusy administratora i czas wygaśnięcia (na starcie i przy otwarciu menu).
  Future<void> load() async {
    final api = _api;
    if (api == null) return;
    try {
      final custom = await api.customUserStatuses();
      if (!isClosed) emit(state.copyWith(custom: custom));
    } on RcException catch (error) {
      debugPrint('Statusy administratora: ${error.runtimeType}');
    }
    await _loadExpiry();
  }

  Future<void> _loadExpiry() async {
    final api = _api;
    if (api == null) return;
    try {
      final expiresAt = await api.statusExpiresAt();
      if (!isClosed) emit(state.copyWith(expiresAt: () => expiresAt));
    } on RcException catch (error) {
      debugPrint('Wygaśnięcie statusu: ${error.runtimeType}');
    }
  }

  /// Gotowy status (dostępny, zaraz wracam…): bez opisu i bez wygaśnięcia.
  Future<bool> setPresence(UserPresence presence) => _set(presence, text: '');

  /// Status administratora: jego nazwa staje się opisem.
  Future<bool> setCustom(CustomUserStatus status) =>
      _set(status.presence, text: status.name);

  /// Okno „Własny status”.
  Future<bool> setOwn(
    UserPresence presence, {
    required String text,
    DateTime? expiresAt,
  }) => _set(presence, text: text.trim(), expiresAt: expiresAt);

  Future<bool> _set(
    UserPresence presence, {
    required String text,
    DateTime? expiresAt,
  }) async {
    emit(state.copyWith(failure: () => null));
    try {
      final api = _api;
      if (api == null) {
        await _preferences.setStatus(presence, text: text);
      } else {
        await api.setStatusUntil(presence, text: text, expiresAt: expiresAt);
        // Zdarzenie zmiany przyjdzie połączeniem; do tego czasu stan z odpowiedzi.
        if (!isClosed) {
          emit(
            state.copyWith(
              status: OwnStatus(presence: presence, text: text),
              expiresAt: () => expiresAt,
            ),
          );
        }
      }
      return true;
    } on RcException catch (error) {
      if (!isClosed) emit(state.copyWith(failure: () => Failure.fromRc(error)));
      return false;
    }
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
