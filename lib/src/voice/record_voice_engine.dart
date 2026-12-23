import 'dart:async';

import 'package:flutchat/src/voice/voice_files.dart';
import 'package:flutchat/src/voice/voice_recorder_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

/// Kolejność formatów: na platformach natywnych m4a (AAC), w przeglądarce Opus/WebM
/// (Chrome, Firefox), potem AAC (Safari), na końcu WAV.
List<VoiceFormat> preferredVoiceFormats({required bool web}) => web
    ? const [VoiceFormat.webm, VoiceFormat.m4a, VoiceFormat.wav]
    : const [VoiceFormat.m4a, VoiceFormat.wav];

AudioEncoder _encoder(VoiceFormat format) => switch (format) {
  VoiceFormat.m4a => AudioEncoder.aacLc,
  VoiceFormat.webm => AudioEncoder.opus,
  VoiceFormat.wav => AudioEncoder.wav,
};

/// Poziom 0–1 z amplitudy w dBFS (−160…0): cisza poniżej −50 dB to 0.
double levelFromDbfs(double dbfs) {
  if (dbfs.isNaN) return 0;
  const floor = -50.0;
  return ((dbfs - floor) / -floor).clamp(0.0, 1.0);
}

/// Krócej niż tyle trwa odpowiedź na prośbę o zgodę bez okna systemu: odmowa była trwała.
const _promptlessAnswer = Duration(milliseconds: 300);

/// [VoiceRecorderEngine] na `record` 7.x.
///
/// Platformy: Android i iOS (mikrofon z zgodą systemu), macOS (zgoda i uprawnienie
/// `audio-input`), Windows (bez pytania), Linux (`parecord`, `pactl` i `ffmpeg` muszą być
/// zainstalowane), web (zgoda przeglądarki, tylko https albo localhost).
///
/// Trwała odmowa: `record` mówi tylko „jest zgoda” albo „nie ma”. Uznajemy ją za trwałą,
/// gdy system odpowiedział bez okna (szybciej niż 300 ms) albo na iOS i macOS (tam system
/// pyta tylko raz).
class RecordVoiceEngine implements VoiceRecorderEngine {
  RecordVoiceEngine({
    AudioRecorder Function()? recorder,
    TargetPlatform? platform,
  }) : _factory = recorder ?? AudioRecorder.new,
       _platform = platform ?? defaultTargetPlatform;

  final AudioRecorder Function() _factory;
  final TargetPlatform _platform;
  AudioRecorder? _recorder;
  String? _path;
  VoiceFormat? _format;
  final _interruptions = StreamController<void>.broadcast();
  StreamSubscription<RecordStop>? _stops;

  AudioRecorder get _instance {
    final existing = _recorder;
    if (existing != null) return existing;
    final created = _factory();
    _stops = created.onStopped().listen((stop) {
      if (stop.reason != RecordStopReason.stop) _interruptions.add(null);
    });
    return _recorder = created;
  }

  @override
  Future<MicPermission> requestPermission() async {
    try {
      if (await _instance.hasPermission(request: false)) {
        return MicPermission.granted;
      }
      final watch = Stopwatch()..start();
      if (await _instance.hasPermission()) return MicPermission.granted;
      final askOnce =
          _platform == TargetPlatform.iOS || _platform == TargetPlatform.macOS;
      return askOnce || watch.elapsed < _promptlessAnswer
          ? MicPermission.permanentlyDenied
          : MicPermission.denied;
    } on PlatformException {
      return MicPermission.denied;
    }
  }

  @override
  Future<VoiceFormat> start() async {
    final recorder = _instance;
    VoiceFormat? format;
    try {
      for (final candidate in preferredVoiceFormats(web: kIsWeb)) {
        if (await recorder.isEncoderSupported(_encoder(candidate))) {
          format = candidate;
          break;
        }
      }
    } on PlatformException catch (error) {
      throw VoiceRecorderException('sprawdzenie kodeków: ${error.code}');
    }
    if (format == null) {
      throw const VoiceRecorderException('brak obsługiwanego formatu nagrania');
    }
    final String path;
    try {
      path = await createVoiceTarget(format.extension);
    } on Object catch (error) {
      // Pełny dysk, brak katalogu tymczasowego: umowa interfejsu to VoiceRecorderException.
      throw VoiceRecorderException('plik tymczasowy: ${error.runtimeType}');
    }
    try {
      await recorder.start(
        RecordConfig(
          encoder: _encoder(format),
          // AAC 44,1 kHz/64 kb/s (wartości, które przyjmuje każdy koder AAC platform),
          // Opus 48 kHz/32 kb/s, WAV 16 kHz (32 KB/s; bitRate nieużywany).
          bitRate: format == VoiceFormat.webm ? 32000 : 64000,
          sampleRate: switch (format) {
            VoiceFormat.m4a => 44100,
            VoiceFormat.webm => 48000,
            VoiceFormat.wav => 16000,
          },
          numChannels: 1,
          autoGain: true,
          echoCancel: true,
          noiseSuppress: true,
        ),
        path: path,
      );
    } on Object catch (error) {
      await discardRecording(path);
      throw VoiceRecorderException('start nagrywania: ${error.runtimeType}');
    }
    _path = path;
    _format = format;
    return format;
  }

  @override
  Future<RecordedAudio?> stop() async {
    final format = _format;
    final target = _path;
    _format = null;
    _path = null;
    if (format == null) return null;
    String? result;
    try {
      result = await _instance.stop();
    } on Object {
      result = null;
    }
    try {
      // Na web wynik to adres blob:, na pozostałych ścieżka pliku (ta sama co [target]).
      final bytes = await takeRecording(result ?? target);
      if (bytes == null || bytes.isEmpty) return null;
      return RecordedAudio(bytes, format);
    } finally {
      if (result != target) await discardRecording(target);
    }
  }

  @override
  Future<void> cancel() async {
    final target = _path;
    _format = null;
    _path = null;
    try {
      await _recorder?.cancel();
    } on Object {
      // Nagrywanie mogło się już zakończyć; plik i tak usuwamy niżej.
    }
    await discardRecording(target);
  }

  @override
  Stream<double> levels(Duration interval) => _instance
      .onAmplitudeChanged(interval)
      .map((amplitude) => levelFromDbfs(amplitude.current));

  @override
  Future<int?> recordedBytes() => recordingSize(_path);

  @override
  Stream<void> get interruptions => _interruptions.stream;

  @override
  Future<void> dispose() async {
    await cancel();
    await _stops?.cancel();
    final recorder = _recorder;
    _recorder = null;
    await recorder?.dispose();
    await _interruptions.close();
  }
}
