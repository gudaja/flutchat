/// Aplikacja do sprawdzenia nagrania w przeglądarce (test/helpers/web_voice_check.sh): Chrome
/// bez okna ze sztucznym mikrofonem, [RecordVoiceEngine] nagrywa ok. 1,5 s, a wynik (format,
/// rozmiar, nagłówek pliku, zwolnienie adresu `blob:`) idzie zapytaniem GET do serwera, który
/// podał stronę.
///
///   flutter build web -t test/helpers/web_voice_app.dart -o build/web_voice
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutchat/src/voice/record_voice_engine.dart';
import 'package:flutchat/src/voice/voice_recorder_cubit.dart';
import 'package:flutchat/src/voice/voice_recorder_engine.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  final results = <String, String>{};
  try {
    await _check(results);
  } on Object catch (error) {
    results['error'] = '${error.runtimeType}';
  }
  await _report(results);
}

Future<void> _check(Map<String, String> results) async {
  final engine = _BlobWatchingEngine(RecordVoiceEngine());
  final cubit = VoiceRecorderCubit(engine);
  await cubit.start();
  results['step'] = cubit.state.step.name;
  results['problem'] = '${cubit.state.problem?.name}';
  await Future<void>.delayed(const Duration(milliseconds: 1500));
  await cubit.stop();
  final recording = cubit.state.recording;
  results['problemAfterStop'] = '${cubit.state.problem?.name}';
  if (recording != null) {
    final bytes = await recording.source.openRead().expand((c) => c).toList();
    results['name'] = recording.source.name;
    results['mime'] = '${recording.source.mimeType}';
    results['bytes'] = '${bytes.length}';
    results['head'] = bytes
        .take(4)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }
  // Drugi start i przerwanie: stan wraca do początku, mikrofon zwolniony.
  await cubit.start();
  await Future<void>.delayed(const Duration(milliseconds: 300));
  await cubit.cancel();
  results['afterCancel'] = cubit.state.step.name;
  await cubit.close();
  results['blobRevoked'] = '${engine.revokedAll}';
  results['blobUrls'] = '${engine.blobUrls}';
}

/// Sprawdza, czy adres `blob:` nagrania został zwolniony: po zwolnieniu `fetch` się nie udaje.
class _BlobWatchingEngine implements VoiceRecorderEngine {
  _BlobWatchingEngine(this._inner);

  final VoiceRecorderEngine _inner;
  bool revokedAll = true;
  int blobUrls = 0;

  @override
  Future<VoiceFormat> start() => _inner.start();

  @override
  Future<RecordedAudio?> stop() async {
    final urls = <String>[];
    final original = globalContext.getProperty<JSObject>('URL'.toJS);
    final create = original.getProperty<JSFunction>('createObjectURL'.toJS);
    original.setProperty(
      'createObjectURL'.toJS,
      ((JSAny blob) {
        final url = create.callAsFunction(original, blob)! as JSString;
        urls.add(url.toDart);
        return url;
      }).toJS,
    );
    try {
      return await _inner.stop();
    } finally {
      original.setProperty('createObjectURL'.toJS, create);
      blobUrls += urls.length;
      for (final url in urls) {
        try {
          await globalContext
              .callMethod<JSPromise<JSObject>>('fetch'.toJS, url.toJS)
              .toDart;
          revokedAll = false;
        } on Object {
          // Zwolniony adres: fetch kończy się błędem.
        }
      }
    }
  }

  @override
  Future<void> cancel() => _inner.cancel();

  @override
  Future<void> dispose() => _inner.dispose();

  @override
  Stream<void> get interruptions => _inner.interruptions;

  @override
  Stream<double> levels(Duration interval) => _inner.levels(interval);

  @override
  Future<int?> recordedBytes() => _inner.recordedBytes();

  @override
  Future<MicPermission> requestPermission() => _inner.requestPermission();
}

Future<void> _report(Map<String, String> results) async {
  final query = Uri(queryParameters: results).query;
  await globalContext
      .callMethod<JSPromise<JSObject>>('fetch'.toJS, '/result?$query'.toJS)
      .toDart;
}
