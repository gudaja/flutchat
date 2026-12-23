import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

/// W przeglądarce `record` nagrywa do pamięci i zwraca adres `blob:`; ścieżki nie ma.
Future<String> createVoiceTarget(String extension) async => '';

/// Treść nagrania spod adresu `blob:`; adres jest zawsze zwalniany.
Future<Uint8List?> takeRecording(String? path) async {
  if (path == null || !path.startsWith('blob:')) return null;
  try {
    final response = await globalContext
        .callMethod<JSPromise<JSObject>>('fetch'.toJS, path.toJS)
        .toDart;
    final buffer = await response
        .callMethod<JSPromise<JSArrayBuffer>>('arrayBuffer'.toJS)
        .toDart;
    return buffer.toDart.asUint8List();
  } finally {
    await discardRecording(path);
  }
}

/// Zwalnia adres `blob:` (inaczej nagranie zostaje w pamięci karty).
Future<void> discardRecording(String? path) async {
  if (path == null || !path.startsWith('blob:')) return;
  final url = globalContext.getProperty<JSObject?>('URL'.toJS);
  url?.callMethod<JSAny?>('revokeObjectURL'.toJS, path.toJS);
}

/// Rozmiaru nagrania w toku przeglądarka nie podaje.
Future<int?> recordingSize(String? path) async => null;

Future<int> sweepVoiceTemp({Duration olderThan = Duration.zero}) async => 0;
