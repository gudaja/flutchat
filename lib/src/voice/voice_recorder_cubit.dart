import 'dart:async';

import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/voice/voice_recorder_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Czy serwer pozwala nagrywać wiadomości głosowe (`Message_AudioRecorderEnabled` i
/// `FileUpload_Enabled`; w rozmowie bezpośredniej także `FileUpload_Enabled_Direct`).
bool voiceRecordingAllowed(ServerSettings settings, {bool direct = false}) =>
    settings.flag('Message_AudioRecorderEnabled', orElse: true) &&
    settings.flag('FileUpload_Enabled', orElse: true) &&
    (!direct || settings.flag('FileUpload_Enabled_Direct', orElse: true));

/// Limity nagrania.
@immutable
final class VoiceLimits {
  const VoiceLimits({
    this.maxDuration = const Duration(minutes: 10),
    this.minDuration = const Duration(seconds: 1),
    this.maxBytes,
  });

  /// Limit rozmiaru z `FileUpload_MaxFileSize` (−1 albo 0: bez limitu serwera).
  factory VoiceLimits.of(
    ServerSettings settings, {
    Duration maxDuration = const Duration(minutes: 10),
  }) {
    final size = settings.maxFileSize;
    return VoiceLimits(
      maxDuration: maxDuration,
      maxBytes: size > 0 ? size : null,
    );
  }

  /// Po tym czasie nagrywanie kończy się samo (wynik zostaje).
  final Duration maxDuration;

  /// Krótsze nagranie to raczej przypadkowe dotknięcie: jest odrzucane.
  final Duration minDuration;

  /// Największy plik, jaki przyjmie serwer; null: bez limitu.
  final int? maxBytes;

  @override
  bool operator ==(Object other) =>
      other is VoiceLimits &&
      other.maxDuration == maxDuration &&
      other.minDuration == minDuration &&
      other.maxBytes == maxBytes;

  @override
  int get hashCode => Object.hash(maxDuration, minDuration, maxBytes);
}

/// Gotowa wiadomość głosowa: plik do istniejącej wysyłki (`UploadsCubit.add`).
@immutable
final class VoiceRecording {
  const VoiceRecording({required this.source, required this.duration});

  final MediaSource source;
  final Duration duration;

  @override
  String toString() =>
      'VoiceRecording(${source.name}, ${source.length} B, $duration)';
}

enum VoiceStep {
  idle,

  /// Pytanie o zgodę na mikrofon.
  requestingPermission,

  recording,

  /// Kończenie nagrania i odczyt pliku.
  finishing,

  /// Nagranie gotowe ([VoiceRecorderState.recording]): odsłuch, wysłanie ([VoiceRecorderCubit.take])
  /// albo odrzucenie ([VoiceRecorderCubit.discard]).
  recorded,
}

enum VoiceProblem {
  /// Odmowa zgody; można spróbować ponownie.
  permissionDenied,

  /// Trwała odmowa: zgodę zmienia się w ustawieniach systemu.
  permissionPermanentlyDenied,

  /// Nie da się nagrywać (brak mikrofonu, brak `parecord`/`ffmpeg` na Linuksie, błąd).
  unavailable,

  /// Za krótkie nagranie (odrzucone).
  tooShort,

  /// Plik większy niż przyjmie serwer (odrzucony).
  tooLarge,

  /// System przerwał nagrywanie (rozmowa, odłączony mikrofon); nagrane do tej pory zostaje.
  interrupted,

  /// Nagrywanie skończyło się samo po [VoiceLimits.maxDuration] albo blisko
  /// [VoiceLimits.maxBytes]; wynik zostaje.
  limitReached,
}

@immutable
final class VoiceRecorderState {
  const VoiceRecorderState({
    this.step = VoiceStep.idle,
    this.elapsed = Duration.zero,
    this.level = 0,
    this.problem,
    this.recording,
  });

  final VoiceStep step;

  /// Czas nagrania (w kroku [VoiceStep.recording] rośnie).
  final Duration elapsed;

  /// Poziom głośności 0–1.
  final double level;
  final VoiceProblem? problem;
  final VoiceRecording? recording;

  @override
  bool operator ==(Object other) =>
      other is VoiceRecorderState &&
      other.step == step &&
      other.elapsed == elapsed &&
      other.level == level &&
      other.problem == problem &&
      other.recording == recording;

  @override
  int get hashCode => Object.hash(step, elapsed, level, problem, recording);

  @override
  String toString() =>
      'VoiceRecorderState(${step.name}, $elapsed, ${level.toStringAsFixed(2)}, '
      '${problem?.name}, $recording)';
}

/// Nagrywanie wiadomości głosowej (MED-07) bez wyglądu.
///
/// [start] pyta o zgodę i zaczyna; stan podaje czas i poziom głośności; [stop] daje
/// [VoiceRecording] z [MediaSource] (treść w pamięci, plik tymczasowy już usunięty), [cancel]
/// przerywa i usuwa. Limit czasu kończy nagrywanie samo, limit rozmiaru z serwera też
/// (z zapasem), a za duży albo za krótki wynik jest odrzucany.
///
/// Zamknięcie cubitu (wyjście z pokoju) przerywa nagrywanie, usuwa plik i zwalnia silnik
/// ([VoiceRecorderEngine.dispose]: cubit jest jego właścicielem). Przejście aplikacji
/// w tło ([onAppLifecycle]) kończy nagrywanie, a wynik czeka na powrót (jak przy limicie).
class VoiceRecorderCubit extends Cubit<VoiceRecorderState> {
  VoiceRecorderCubit(
    this._engine, {
    this.limits = const VoiceLimits(),
    DateTime Function()? clock,
    Stream<void> Function(Duration interval)? ticks,
    this.tick = const Duration(milliseconds: 100),
  }) : _clock = clock ?? DateTime.now,
       _ticks = ticks ?? _periodic,
       super(const VoiceRecorderState());

  static Stream<void> _periodic(Duration interval) =>
      Stream<void>.periodic(interval);

  final VoiceRecorderEngine _engine;
  final VoiceLimits limits;
  final Duration tick;
  final DateTime Function() _clock;
  final Stream<void> Function(Duration interval) _ticks;

  DateTime? _startedAt;
  VoiceFormat? _format;
  StreamSubscription<void>? _tickSubscription;
  StreamSubscription<double>? _levelSubscription;
  StreamSubscription<void>? _interruptSubscription;
  bool _checkingSize = false;

  /// Numer nagrania: przerwanie w trakcie startu unieważnia spóźniony start.
  int _take = 0;

  /// Trwający start nagrywarki (z ewentualnym sprzątaniem po przerwaniu).
  Future<void>? _engineStarting;

  /// Nagrywarka, która nagrywa albo właśnie zaczyna; nagranie jest jedno naraz (pole pokoju
  /// i pole wątku mają osobne).
  static VoiceRecorderCubit? _active;

  /// Zgoda na mikrofon i początek nagrywania. Nagrywanie w innym polu kończy się wtedy, a jego
  /// wynik zostaje tam do wysłania.
  Future<void> start() async {
    if (state.step != VoiceStep.idle && state.step != VoiceStep.recorded) {
      return;
    }
    final take = ++_take;
    final other = _active;
    _active = this;
    if (other != null && other != this && !other.isClosed) await other.stop();
    if (!_current(take)) return;
    emit(const VoiceRecorderState(step: VoiceStep.requestingPermission));
    final MicPermission permission;
    try {
      permission = await _engine.requestPermission();
      // Każdy błąd nagrywarki (wtyczka, system plików) to „nie da się nagrywać”; inaczej cubit
      // utknąłby w requestingPermission, a start() byłby już zawsze pomijany.
    } on Object {
      if (_current(take)) {
        emit(const VoiceRecorderState(problem: VoiceProblem.unavailable));
      }
      return;
    }
    if (!_current(take)) return;
    if (permission != MicPermission.granted) {
      emit(
        VoiceRecorderState(
          problem: permission == MicPermission.permanentlyDenied
              ? VoiceProblem.permissionPermanentlyDenied
              : VoiceProblem.permissionDenied,
        ),
      );
      return;
    }
    final format = await _startEngine(take);
    if (format == null) return;
    _format = format;
    _startedAt = _clock();
    emit(const VoiceRecorderState(step: VoiceStep.recording));
    _tickSubscription = _ticks(tick).listen((_) => _onTick());
    _levelSubscription = _engine.levels(tick).listen((level) {
      if (state.step == VoiceStep.recording) {
        emit(_recordingState(level: level));
      }
    }, onError: (Object _) {});
    _interruptSubscription = _engine.interruptions.listen(
      (_) => unawaited(_finish(VoiceProblem.interrupted)),
    );
  }

  /// Start nagrywarki dla nagrania [take]; null, gdy się nie udał albo go przerwano.
  ///
  /// Silnik ma jedno bieżące nagranie, więc nowy start czeka, aż poprzedni, przerwany start
  /// skończy się razem ze sprzątaniem: inaczej jego spóźnione `cancel()` zatrzymałoby nowe
  /// nagranie, a plik poprzedniego zostałby na dysku.
  Future<VoiceFormat?> _startEngine(int take) async {
    for (
      var previous = _engineStarting;
      previous != null;
      previous = _engineStarting
    ) {
      await previous;
    }
    if (!_current(take)) return null;
    final done = Completer<void>();
    _engineStarting = done.future;
    try {
      final VoiceFormat format;
      try {
        format = await _engine.start();
      } on Object {
        if (_current(take)) {
          emit(const VoiceRecorderState(problem: VoiceProblem.unavailable));
        }
        return null;
      }
      if (!_current(take)) {
        // Przerwano w trakcie startu (cancel, zamknięcie): nagrywarka już działa, więc stop.
        await _engine.cancel();
        return null;
      }
      return format;
    } finally {
      _engineStarting = null;
      done.complete();
    }
  }

  /// Koniec nagrywania: wynik w [VoiceRecorderState.recording].
  ///
  /// W trakcie pytania o zgodę (albo startu nagrywarki) przerywa start: nagrywanie nie rusza
  /// po zgodzie, a wynik to [VoiceProblem.tooShort] (np. puszczony przycisk „przytrzymaj”).
  Future<void> stop() async {
    if (state.step == VoiceStep.requestingPermission) {
      // Spóźniony start sam zatrzyma nagrywarkę (_startEngine).
      ++_take;
      emit(const VoiceRecorderState(problem: VoiceProblem.tooShort));
      return;
    }
    await _finish(null);
  }

  /// Przerwanie: nic nie zostaje, plik usunięty.
  Future<void> cancel() async {
    ++_take;
    _release();
    final wasActive =
        state.step == VoiceStep.recording ||
        state.step == VoiceStep.requestingPermission ||
        state.step == VoiceStep.finishing;
    await _stopListening();
    if (wasActive) await _engine.cancel();
    if (!isClosed) emit(const VoiceRecorderState());
  }

  /// Zabiera gotowe nagranie do wysłania; stan wraca do początku.
  VoiceRecording? take() {
    final recording = state.recording;
    if (recording == null) return null;
    emit(const VoiceRecorderState());
    return recording;
  }

  /// Odrzuca gotowe nagranie.
  void discard() {
    if (state.step == VoiceStep.recorded) emit(const VoiceRecorderState());
  }

  /// Zmiana cyklu życia aplikacji (np. z `AppLifecycleListener` ekranu): przejście w tło
  /// kończy nagrywanie, a w trakcie startu go przerywa (mikrofon nie włącza się w tle).
  void onAppLifecycle(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.detached) {
      if (state.step == VoiceStep.recording) unawaited(_finish(null));
      if (state.step == VoiceStep.requestingPermission) unawaited(cancel());
    }
  }

  bool _current(int take) => !isClosed && take == _take;

  Duration get _elapsed {
    final started = _startedAt;
    return started == null ? Duration.zero : _clock().difference(started);
  }

  VoiceRecorderState _recordingState({double? level}) => VoiceRecorderState(
    step: VoiceStep.recording,
    elapsed: _elapsed,
    level: level ?? state.level,
  );

  void _onTick() {
    if (state.step != VoiceStep.recording) return;
    if (_elapsed >= limits.maxDuration) {
      unawaited(_finish(VoiceProblem.limitReached));
      return;
    }
    emit(_recordingState());
    final maxBytes = limits.maxBytes;
    if (maxBytes != null && !_checkingSize) {
      _checkingSize = true;
      unawaited(
        _engine.recordedBytes().then((size) {
          _checkingSize = false;
          // Zapas 5 %: koniec kontenera dopisywany przy zatrzymaniu.
          if (size != null &&
              size >= maxBytes * 0.95 &&
              state.step == VoiceStep.recording) {
            unawaited(_finish(VoiceProblem.limitReached));
          }
        }, onError: (Object _) => _checkingSize = false),
      );
    }
  }

  Future<void> _finish(VoiceProblem? reason) async {
    if (state.step != VoiceStep.recording) return;
    _release();
    final take = _take;
    final duration = _elapsed;
    final format = _format;
    emit(VoiceRecorderState(step: VoiceStep.finishing, elapsed: duration));
    await _stopListening();
    RecordedAudio? audio;
    try {
      audio = await _engine.stop();
    } on VoiceRecorderException {
      audio = null;
    }
    if (!_current(take)) return;
    // Najpierw długość: za krótkie nagranie bywa puste (koder nie zapisał ani ramki), a to nie
    // znaczy, że urządzenie nie nagrywa.
    if (duration < limits.minDuration) {
      emit(const VoiceRecorderState(problem: VoiceProblem.tooShort));
      return;
    }
    if (audio == null || format == null) {
      emit(
        VoiceRecorderState(
          problem: reason == VoiceProblem.interrupted
              ? VoiceProblem.interrupted
              : VoiceProblem.unavailable,
        ),
      );
      return;
    }
    final maxBytes = limits.maxBytes;
    if (maxBytes != null && audio.bytes.length > maxBytes) {
      emit(const VoiceRecorderState(problem: VoiceProblem.tooLarge));
      return;
    }
    emit(
      VoiceRecorderState(
        step: VoiceStep.recorded,
        elapsed: duration,
        problem: reason,
        recording: VoiceRecording(
          source: BytesMediaSource(
            voiceFileName(_startedAt ?? _clock(), audio.format),
            audio.bytes,
            mimeType: audio.format.mimeType,
          ),
          duration: duration,
        ),
      ),
    );
  }

  Future<void> _stopListening() async {
    await _tickSubscription?.cancel();
    await _levelSubscription?.cancel();
    await _interruptSubscription?.cancel();
    _tickSubscription = null;
    _levelSubscription = null;
    _interruptSubscription = null;
  }

  void _release() {
    if (identical(_active, this)) _active = null;
  }

  @override
  Future<void> close() async {
    _release();
    if (state.step == VoiceStep.recording ||
        state.step == VoiceStep.requestingPermission ||
        state.step == VoiceStep.finishing) {
      ++_take;
      await _stopListening();
      await _engine.cancel();
    } else {
      await _stopListening();
    }
    // Cubit jest właścicielem silnika (tworzy się go razem z cubitem): zwalniamy nagrywarkę
    // wtyczki i mikrofon. Błąd zwalniania nie może zatrzymać zamknięcia.
    try {
      await _engine.dispose();
    } on Object {
      // Nic więcej do zrobienia: zamykamy ekran.
    }
    return super.close();
  }
}

/// Nazwa pliku nagrania, np. `nagranie-2026-12-23_14-05-09.m4a` (czas lokalny początku).
String voiceFileName(DateTime startedAt, VoiceFormat format) {
  final t = startedAt.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'nagranie-${t.year}-${two(t.month)}-${two(t.day)}_'
      '${two(t.hour)}-${two(t.minute)}-${two(t.second)}.${format.extension}';
}
