import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/voice/voice_recorder_engine.dart';

/// [VoiceRecorderEngine] w pamięci; liczy wywołania i pozwala ustawić wyniki.
class FakeVoiceEngine implements VoiceRecorderEngine {
  MicPermission permission = MicPermission.granted;
  Completer<MicPermission>? permissionGate;
  VoiceFormat format = VoiceFormat.m4a;
  Exception? startError;

  /// Błąd `requestPermission` (np. `MissingPluginException`).
  Exception? permissionError;

  /// Gdy ustawione, kolejny `start` czeka na nie (bramka brana w chwili wywołania).
  Completer<void>? startGate;
  Uint8List? result = Uint8List.fromList(List.filled(2048, 7));
  int? bytesSoFar;

  int starts = 0;
  int stops = 0;
  int cancels = 0;
  bool recording = false;
  final levelController = StreamController<double>.broadcast();
  final interruptController = StreamController<void>.broadcast();

  @override
  Future<MicPermission> requestPermission() async {
    if (permissionError case final Exception error) throw error;
    return permissionGate?.future ?? Future.value(permission);
  }

  @override
  Future<VoiceFormat> start() async {
    starts++;
    final gate = startGate;
    startGate = null;
    await gate?.future;
    if (startError case final Exception error) throw error;
    recording = true;
    return format;
  }

  @override
  Future<RecordedAudio?> stop() async {
    stops++;
    recording = false;
    final bytes = result;
    return bytes == null ? null : RecordedAudio(bytes, format);
  }

  @override
  Future<void> cancel() async {
    cancels++;
    recording = false;
  }

  @override
  Stream<double> levels(Duration interval) => levelController.stream;

  @override
  Future<int?> recordedBytes() async => bytesSoFar;

  @override
  Stream<void> get interruptions => interruptController.stream;

  bool disposed = false;

  @override
  Future<void> dispose() async {
    disposed = true;
    recording = false;
  }
}
