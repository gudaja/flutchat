import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/voice/record_voice_engine.dart';
import 'package:flutchat/src/voice/voice_files_io.dart';
import 'package:flutchat/src/voice/voice_recorder_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:record/record.dart';

class _MockRecorder extends Mock implements AudioRecorder {}

void main() {
  late _MockRecorder recorder;
  late StreamController<RecordStop> stops;
  String? startedPath;
  RecordConfig? startedConfig;

  setUpAll(() {
    registerFallbackValue(const RecordConfig());
    registerFallbackValue(AudioEncoder.aacLc);
  });

  setUp(() {
    recorder = _MockRecorder();
    stops = StreamController<RecordStop>.broadcast();
    startedPath = null;
    startedConfig = null;
    when(() => recorder.onStopped()).thenAnswer((_) => stops.stream);
    when(() => recorder.isEncoderSupported(any()))
        .thenAnswer((_) async => true);
    when(() => recorder.start(any(), path: any(named: 'path')))
        .thenAnswer((invocation) async {
          startedConfig = invocation.positionalArguments.single as RecordConfig;
          startedPath = invocation.namedArguments[#path] as String;
          File(startedPath!).writeAsBytesSync(List.filled(1234, 9));
        });
    when(() => recorder.stop()).thenAnswer((_) async => startedPath);
    when(() => recorder.cancel()).thenAnswer((_) async {
      final path = startedPath;
      if (path != null && File(path).existsSync()) File(path).deleteSync();
    });
    when(() => recorder.dispose()).thenAnswer((_) async {});
  });

  RecordVoiceEngine engine({
    TargetPlatform platform = TargetPlatform.android,
  }) => RecordVoiceEngine(recorder: () => recorder, platform: platform);

  group('zgoda', () {
    test('już jest', () async {
      when(() => recorder.hasPermission(request: false))
          .thenAnswer((_) async => true);
      expect(await engine().requestPermission(), MicPermission.granted);
      verifyNever(() => recorder.hasPermission());
    });

    test('udzielona po pytaniu', () async {
      when(() => recorder.hasPermission(request: false))
          .thenAnswer((_) async => false);
      when(() => recorder.hasPermission()).thenAnswer((_) async => true);
      expect(await engine().requestPermission(), MicPermission.granted);
    });

    test(
      'Android: odmowa w oknie (wolna odpowiedź) to zwykła odmowa',
      () async {
        when(() => recorder.hasPermission(request: false))
            .thenAnswer((_) async => false);
        when(() => recorder.hasPermission()).thenAnswer((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          return false;
        });
        expect(await engine().requestPermission(), MicPermission.denied);
      },
    );

    test('Android: odpowiedź bez okna to odmowa trwała', () async {
      when(() => recorder.hasPermission(request: false))
          .thenAnswer((_) async => false);
      when(() => recorder.hasPermission()).thenAnswer((_) async => false);
      expect(
        await engine().requestPermission(),
        MicPermission.permanentlyDenied,
      );
    });

    test('iOS: każda odmowa jest trwała', () async {
      when(() => recorder.hasPermission(request: false))
          .thenAnswer((_) async => false);
      when(() => recorder.hasPermission()).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        return false;
      });
      expect(
        await engine(platform: TargetPlatform.iOS).requestPermission(),
        MicPermission.permanentlyDenied,
      );
    });
  });

  test('nagranie m4a do pliku tymczasowego, plik usunięty po stop', () async {
    final e = engine();
    expect(await e.start(), VoiceFormat.m4a);
    expect(startedConfig!.encoder, AudioEncoder.aacLc);
    expect(startedConfig!.numChannels, 1);
    final path = startedPath!;
    expect(path, endsWith('.m4a'));
    expect(File(path).parent.path, contains(voiceTempPrefix));
    expect(await e.recordedBytes(), 1234);
    final audio = await e.stop();
    expect(audio!.bytes, hasLength(1234));
    expect(audio.format, VoiceFormat.m4a);
    expect(File(path).existsSync(), isFalse);
    expect(File(path).parent.existsSync(), isFalse);
    await e.dispose();
  });

  test('przerwanie usuwa plik i katalog', () async {
    final e = engine();
    await e.start();
    final path = startedPath!;
    await e.cancel();
    expect(File(path).parent.existsSync(), isFalse);
  });

  test('bez AAC: WAV', () async {
    when(() => recorder.isEncoderSupported(AudioEncoder.aacLc))
        .thenAnswer((_) async => false);
    final e = engine();
    expect(await e.start(), VoiceFormat.wav);
    expect(startedPath, endsWith('.wav'));
    await e.cancel();
    expect(File(startedPath!).parent.existsSync(), isFalse);
  });

  test('brak kodeków: wyjątek, nic na dysku', () async {
    when(() => recorder.isEncoderSupported(any()))
        .thenAnswer((_) async => false);
    await expectLater(engine().start(), throwsA(isA<VoiceRecorderException>()));
    verifyNever(() => recorder.start(any(), path: any(named: 'path')));
  });

  test('błąd startu (np. brak parecord): wyjątek, katalog usunięty', () async {
    String? path;
    when(() => recorder.start(any(), path: any(named: 'path')))
        .thenAnswer((invocation) async {
          path = invocation.namedArguments[#path] as String;
          throw Exception('parecord not found');
        });
    await expectLater(engine().start(), throwsA(isA<VoiceRecorderException>()));
    expect(File(path!).parent.existsSync(), isFalse);
  });

  test('brak katalogu tymczasowego: VoiceRecorderException (przegląd f7)', () async {
    final missing = Directory(
      '${Directory.systemTemp.path}/flutchat-brak-${DateTime.now().microsecondsSinceEpoch}/x',
    );
    await IOOverrides.runZoned(() async {
      await expectLater(
        engine().start(),
        throwsA(isA<VoiceRecorderException>()),
      );
    }, getSystemTempDirectory: () => missing);
    verifyNever(() => recorder.start(any(), path: any(named: 'path')));
  });

  test('przerwanie przez system trafia do interruptions', () async {
    final e = engine();
    await e.start();
    final interrupted = expectLater(e.interruptions, emits(null));
    stops.add(const RecordStop(reason: RecordStopReason.interruption));
    await interrupted;
    await e.cancel();
  });

  test('poziom z dBFS', () {
    expect(levelFromDbfs(-160), 0);
    expect(levelFromDbfs(-50), 0);
    expect(levelFromDbfs(-25), 0.5);
    expect(levelFromDbfs(0), 1);
    expect(levelFromDbfs(double.nan), 0);
  });

  test('formaty według platformy', () {
    expect(preferredVoiceFormats(web: false).first, VoiceFormat.m4a);
    expect(preferredVoiceFormats(web: true).first, VoiceFormat.webm);
  });

  test('sprzątanie starych katalogów nagrań', () async {
    final old = await Directory.systemTemp.createTemp(voiceTempPrefix);
    File('${old.path}/voice.m4a').writeAsBytesSync([1, 2, 3]);
    final fresh = await Directory.systemTemp.createTemp(voiceTempPrefix);
    addTearDown(() {
      if (fresh.existsSync()) fresh.deleteSync(recursive: true);
      if (old.existsSync()) old.deleteSync(recursive: true);
    });
    final removed = await sweepVoiceTemp(olderThan: Duration.zero);
    expect(removed, greaterThanOrEqualTo(2));
    expect(old.existsSync(), isFalse);
    expect(fresh.existsSync(), isFalse);
  });

  group('sprzątanie nie rusza trwających nagrań (NAP-26)', () {
    test('nagranie w toku w tym procesie zostaje', () async {
      final path = await createVoiceTarget('m4a');
      File(path).writeAsBytesSync([1, 2, 3]);
      final dir = File(path).parent;
      addTearDown(() => discardRecording(path));
      await sweepVoiceTemp(olderThan: Duration.zero);
      expect(File(path).existsSync(), isTrue);
      await discardRecording(path);
      expect(dir.existsSync(), isFalse);
    });

    test('katalog z blokadą innej kopii aplikacji zostaje', () async {
      final dir = await Directory.systemTemp.createTemp(voiceTempPrefix);
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      File('${dir.path}/voice.m4a').writeAsBytesSync([1, 2, 3]);
      final lock = File('${dir.path}/.lock')..writeAsBytesSync([]);
      // Drugi proces z blokadą fcntl, jak RandomAccessFile.lock w drugiej kopii.
      final other = await Process.start('python3', [
        '-c',
        [
          'import fcntl, sys',
          'f = open(sys.argv[1], "a")',
          'fcntl.lockf(f, fcntl.LOCK_EX)',
          'print("ok", flush=True)',
          'sys.stdin.read()',
        ].join('\n'),
        lock.path,
      ]);
      addTearDown(other.kill);
      final ready = await other.stdout
          .transform(const SystemEncoding().decoder)
          .first;
      expect(ready.trim(), 'ok');
      await sweepVoiceTemp(olderThan: Duration.zero);
      expect(dir.existsSync(), isTrue);

      await other.stdin.close();
      await other.exitCode;
      await sweepVoiceTemp(olderThan: Duration.zero);
      expect(dir.existsSync(), isFalse);
    }, skip: Platform.isWindows ? 'blokada fcntl z python3' : false);

    test('świeży katalog (blokada jeszcze nie założona) zostaje', () async {
      final dir = await Directory.systemTemp.createTemp(voiceTempPrefix);
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      await sweepVoiceTemp();
      expect(dir.existsSync(), isTrue);
    });
  });

  test('takeRecording usuwa plik także bez treści', () async {
    final dir = await Directory.systemTemp.createTemp(voiceTempPrefix);
    final file = File('${dir.path}/voice.m4a')..writeAsBytesSync([]);
    expect(await takeRecording(file.path), isEmpty);
    expect(dir.existsSync(), isFalse);
    expect(await takeRecording(null), isNull);
  });
}
