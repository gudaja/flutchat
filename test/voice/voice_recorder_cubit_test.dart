import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/voice/voice_recorder_cubit.dart';
import 'package:flutchat/src/voice/voice_recorder_engine.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/voice_fakes.dart';

void main() {
  late FakeVoiceEngine engine;
  late DateTime now;
  late StreamController<void> ticks;

  setUp(() {
    engine = FakeVoiceEngine();
    now = DateTime(2026, 12, 23, 14, 5, 9);
    ticks = StreamController<void>.broadcast();
  });

  VoiceRecorderCubit cubit({VoiceLimits limits = const VoiceLimits()}) {
    final c = VoiceRecorderCubit(
      engine,
      limits: limits,
      clock: () => now,
      ticks: (_) => ticks.stream,
    );
    addTearDown(c.close);
    return c;
  }

  Future<void> advance(Duration by) async {
    now = now.add(by);
    ticks.add(null);
    await pumpEventQueue();
  }

  test('nagranie: czas, poziom, wynik jako MediaSource m4a', () async {
    final c = cubit();
    await c.start();
    expect(c.state.step, VoiceStep.recording);
    expect(engine.starts, 1);
    await advance(const Duration(milliseconds: 1500));
    expect(c.state.elapsed, const Duration(milliseconds: 1500));
    engine.levelController.add(0.7);
    await pumpEventQueue();
    expect(c.state.level, 0.7);
    await advance(const Duration(seconds: 2));
    await c.stop();
    expect(c.state.step, VoiceStep.recorded);
    final recording = c.state.recording!;
    expect(recording.duration, const Duration(milliseconds: 3500));
    expect(recording.source.name, 'nagranie-2026-12-23_14-05-09.m4a');
    expect(recording.source.mimeType, 'audio/mp4');
    expect(recording.source.length, 2048);
    final bytes = await recording.source.openRead().expand((c) => c).toList();
    expect(bytes, hasLength(2048));
    // Ponowne czytanie (ponowna wysyłka) daje to samo.
    expect(
      await recording.source.openRead().expand((c) => c).toList(),
      hasLength(2048),
    );
    expect(c.take(), same(recording));
    expect(c.state.step, VoiceStep.idle);
  });

  test('jedno nagranie naraz: start w drugim polu kończy pierwsze', () async {
    final room = cubit();
    final threadEngine = FakeVoiceEngine();
    final thread = VoiceRecorderCubit(
      threadEngine,
      clock: () => now,
      ticks: (_) => ticks.stream,
    );
    addTearDown(thread.close);
    await room.start();
    await advance(const Duration(seconds: 2));
    await thread.start();
    expect(thread.state.step, VoiceStep.recording);
    // Pierwsze nagranie skończone, wynik czeka w swoim polu.
    expect(room.state.step, VoiceStep.recorded);
    expect(engine.recording, isFalse);
    expect(threadEngine.recording, isTrue);
    await advance(const Duration(seconds: 2));
    await thread.stop();
    // Po zakończeniu można nagrywać znowu w pierwszym.
    room.discard();
    await room.start();
    expect(room.state.step, VoiceStep.recording);
    expect(thread.state.step, VoiceStep.recorded);
  });

  test('odmowa zgody i odmowa trwała', () async {
    engine.permission = MicPermission.denied;
    final c = cubit();
    await c.start();
    expect(c.state.step, VoiceStep.idle);
    expect(c.state.problem, VoiceProblem.permissionDenied);
    expect(engine.starts, 0);
    engine.permission = MicPermission.permanentlyDenied;
    await c.start();
    expect(c.state.problem, VoiceProblem.permissionPermanentlyDenied);
  });

  test('brak możliwości nagrywania', () async {
    engine.startError = const VoiceRecorderException('brak ffmpeg');
    final c = cubit();
    await c.start();
    expect(c.state.problem, VoiceProblem.unavailable);
  });

  test('przerwanie usuwa nagranie', () async {
    final c = cubit();
    await c.start();
    await advance(const Duration(seconds: 3));
    await c.cancel();
    expect(engine.cancels, 1);
    expect(engine.stops, 0);
    expect(c.state, const VoiceRecorderState());
  });

  test('przerwanie w trakcie pytania o zgodę: start się nie zaczyna', () async {
    engine.permissionGate = Completer();
    final c = cubit();
    final starting = c.start();
    expect(c.state.step, VoiceStep.requestingPermission);
    await c.cancel();
    engine.permissionGate!.complete(MicPermission.granted);
    await starting;
    expect(engine.starts, 0);
    expect(c.state.step, VoiceStep.idle);
  });

  test('stop w trakcie pytania o zgodę: nagrywanie nie rusza po zgodzie '
      '(przegląd f7)', () async {
    // Przycisk „przytrzymaj, aby nagrać” puszczony, gdy system pyta o mikrofon: po zgodzie
    // nagrywanie nie może ruszyć bez nikogo, kto je zatrzyma.
    engine.permissionGate = Completer();
    final c = cubit();
    final starting = c.start();
    await c.stop();
    engine.permissionGate!.complete(MicPermission.granted);
    await starting;
    expect(engine.starts, 0);
    expect(engine.recording, isFalse);
    expect(c.state.step, VoiceStep.idle);
    expect(c.state.problem, VoiceProblem.tooShort);
  });

  test('limit czasu kończy nagrywanie, wynik zostaje', () async {
    final c = cubit(
      limits: const VoiceLimits(maxDuration: Duration(seconds: 5)),
    );
    await c.start();
    await advance(const Duration(seconds: 4));
    expect(c.state.step, VoiceStep.recording);
    await advance(const Duration(seconds: 1));
    await pumpEventQueue();
    expect(c.state.step, VoiceStep.recorded);
    expect(c.state.problem, VoiceProblem.limitReached);
    expect(engine.stops, 1);
  });

  test('blisko limitu rozmiaru: koniec nagrywania', () async {
    final c = cubit(limits: const VoiceLimits(maxBytes: 4000));
    await c.start();
    engine.bytesSoFar = 1000;
    await advance(const Duration(seconds: 2));
    expect(c.state.step, VoiceStep.recording);
    engine.bytesSoFar = 3900;
    await advance(const Duration(seconds: 1));
    await pumpEventQueue();
    expect(c.state.step, VoiceStep.recorded);
    expect(c.state.problem, VoiceProblem.limitReached);
  });

  test('za duży wynik: odrzucony', () async {
    engine.result = Uint8List.fromList(List.filled(5000, 1));
    final c = cubit(limits: const VoiceLimits(maxBytes: 4000));
    await c.start();
    await advance(const Duration(seconds: 2));
    await c.stop();
    expect(c.state.problem, VoiceProblem.tooLarge);
    expect(c.state.recording, isNull);
  });

  test('za krótkie: odrzucone', () async {
    final c = cubit();
    await c.start();
    await advance(const Duration(milliseconds: 400));
    await c.stop();
    expect(c.state.problem, VoiceProblem.tooShort);
    expect(c.state.recording, isNull);
    expect(engine.stops, 1);
  });

  test('przejście w tło kończy nagrywanie', () async {
    final c = cubit();
    await c.start();
    await advance(const Duration(seconds: 2));
    c.onAppLifecycle(AppLifecycleState.inactive);
    expect(c.state.step, VoiceStep.recording);
    c.onAppLifecycle(AppLifecycleState.paused);
    await pumpEventQueue();
    expect(c.state.step, VoiceStep.recorded);
  });

  test(
    'tło w trakcie startu: nagrywanie nie rusza w tle (przegląd f7)',
    () async {
      engine.permissionGate = Completer();
      final c = cubit();
      final starting = c.start();
      // Pytanie o zgodę daje tylko `inactive`; to nie przerywa startu.
      c.onAppLifecycle(AppLifecycleState.inactive);
      expect(c.state.step, VoiceStep.requestingPermission);
      c.onAppLifecycle(AppLifecycleState.paused);
      engine.permissionGate!.complete(MicPermission.granted);
      await starting;
      await pumpEventQueue();
      expect(engine.recording, isFalse);
      expect(c.state.step, VoiceStep.idle);
    },
  );

  test('zamknięcie pokoju (close) przerywa i usuwa', () async {
    final c = VoiceRecorderCubit(
      engine,
      clock: () => now,
      ticks: (_) => ticks.stream,
    );
    await c.start();
    await advance(const Duration(seconds: 2));
    await c.close();
    expect(engine.cancels, 1);
    expect(engine.recording, isFalse);
    expect(ticks.hasListener, isFalse);
  });

  test('system przerwał: nagrane zostaje z informacją', () async {
    final c = cubit();
    await c.start();
    await advance(const Duration(seconds: 3));
    engine.interruptController.add(null);
    await pumpEventQueue();
    expect(c.state.step, VoiceStep.recorded);
    expect(c.state.problem, VoiceProblem.interrupted);
  });

  test('pusty wynik: nagrywanie nie działa', () async {
    engine.result = null;
    final c = cubit();
    await c.start();
    await advance(const Duration(seconds: 3));
    await c.stop();
    expect(c.state.problem, VoiceProblem.unavailable);
  });

  group('przegląd f7', () {
    test(
      'nieoczekiwany błąd startu nagrywarki: unavailable, można ponowić',
      () async {
        // Np. brak miejsca na katalog tymczasowy albo błąd wtyczki spoza
        // VoiceRecorderException: cubit nie może utknąć w requestingPermission.
        engine.startError = const FileSystemException('brak miejsca');
        final c = cubit();
        await c.start();
        expect(c.state.step, VoiceStep.idle);
        expect(c.state.problem, VoiceProblem.unavailable);
        engine.startError = null;
        await c.start();
        expect(c.state.step, VoiceStep.recording);
      },
    );

    test('błąd pytania o zgodę: unavailable, nie utyka', () async {
      engine.permissionError = MissingPluginException('record');
      final c = cubit();
      await c.start();
      expect(c.state.step, VoiceStep.idle);
      expect(c.state.problem, VoiceProblem.unavailable);
    });

    test(
      'za krótkie i puste (szybkie dotknięcie): tooShort, nie unavailable',
      () async {
        // Android i iOS dla nagrania krótszego niż ramka kodera dają pusty plik albo błąd stop.
        engine.result = null;
        final c = cubit();
        await c.start();
        await advance(const Duration(milliseconds: 200));
        await c.stop();
        expect(c.state.problem, VoiceProblem.tooShort);
      },
    );

    test('ponowny start zaraz po przerwaniu startu: spóźnione sprzątanie nie zatrzymuje nowego nagrania', () async {
      final firstStart = Completer<void>();
      engine.startGate = firstStart;
      final c = cubit();
      final first = c.start();
      await pumpEventQueue();
      expect(engine.starts, 1);
      await c.cancel();
      final second = c.start();
      await pumpEventQueue();
      // Pierwszy start nagrywarki kończy się dopiero teraz.
      firstStart.complete();
      await first;
      await second;
      await pumpEventQueue();
      expect(c.state.step, VoiceStep.recording);
      expect(
        engine.recording,
        isTrue,
        reason: 'nagrywarka zatrzymana pod nagrywającym cubitem',
      );
      await advance(const Duration(seconds: 2));
      await c.stop();
      expect(c.state.step, VoiceStep.recorded);
    });
  });

  test(
    'zamknięcie zwalnia nagrywarkę (dispose), także bez nagrywania',
    () async {
      // Silnik tworzy się razem z cubitem (`VoiceRecorderCubit(RecordVoiceEngine())`), więc
      // nikt inny go nie zwolni; bez tego `AudioRecorder` wtyczki zostaje po każdym pokoju.
      final c = VoiceRecorderCubit(engine, clock: () => now);
      await c.start();
      await c.cancel();
      expect(engine.disposed, isFalse);
      await c.close();
      expect(engine.disposed, isTrue);
    },
  );

  test('odrzucenie gotowego nagrania', () async {
    final c = cubit();
    await c.start();
    await advance(const Duration(seconds: 3));
    await c.stop();
    c.discard();
    expect(c.state.step, VoiceStep.idle);
    expect(c.take(), isNull);
  });

  test('limity i zgoda z ustawień serwera', () {
    expect(
      VoiceLimits.of(const ServerSettings({'FileUpload_MaxFileSize': 1000})),
      const VoiceLimits(maxBytes: 1000),
    );
    expect(
      VoiceLimits.of(const ServerSettings({'FileUpload_MaxFileSize': -1})),
      const VoiceLimits(),
    );
    expect(voiceRecordingAllowed(const ServerSettings({})), isTrue);
    expect(
      voiceRecordingAllowed(
        const ServerSettings({'Message_AudioRecorderEnabled': false}),
      ),
      isFalse,
    );
    expect(
      voiceRecordingAllowed(
        const ServerSettings({'FileUpload_Enabled_Direct': false}),
        direct: true,
      ),
      isFalse,
    );
  });

  test('nazwa pliku według formatu', () {
    expect(
      voiceFileName(DateTime(2027, 1, 2, 3, 4, 5), VoiceFormat.webm),
      'nagranie-2027-01-02_03-04-05.webm',
    );
  });
}
