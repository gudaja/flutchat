import 'dart:async';

import 'package:flutchat/src/video_conf/video_conf_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../room/fakes.dart';

/// Atrapa REST rozmów: bez dostawcy `capabilities` rzuca jak serwer 9.1.2
/// (`no-videoconf-provider-app`).
class _Api implements RcVideoConferenceApi {
  VideoConferenceCapabilities? capabilities;
  VideoConferenceStart started = const VideoConferenceStart(
    type: 'direct',
    callId: 'c1',
    calleeId: 'bob',
  );
  Uri url = Uri.parse('https://meet.example/c1');
  final calls = <String>[];

  @override
  Future<VideoConferenceCapabilities> videoConferenceCapabilities() async {
    calls.add('capabilities');
    return capabilities ??
        (throw const RcApiException(
          'no-videoconf-provider-app',
          code: 'no-videoconf-provider-app',
          statusCode: 400,
        ));
  }

  @override
  Future<VideoConferenceStart> startVideoConference(
    String roomId, {
    String? title,
  }) async {
    calls.add('start $roomId');
    return started;
  }

  @override
  Future<Uri> joinVideoConference(String callId, {bool? mic, bool? cam}) async {
    calls.add('join $callId mic=$mic cam=$cam');
    return url;
  }

  @override
  Future<void> cancelVideoConference(String callId) async =>
      calls.add('cancel $callId');

  @override
  Future<VideoConference> videoConferenceInfo(String callId) =>
      throw UnimplementedError();
}

class _Signals implements RcVideoConferenceSignals {
  final sent = <String>[];

  @override
  Future<void> sendVideoConferenceSignal(
    String toUserId,
    String action, {
    required String callId,
    required String uid,
    required String rid,
  }) async => sent.add('$toUserId $action $callId $uid $rid');
}

void main() {
  late _Api api;
  late _Signals signals;
  late StreamController<RealtimeEvent> events;
  late FakeClock clock;
  late VideoConfCubit calls;
  late List<Uri> opened;
  late List<VideoConfError> errors;

  Future<void> create({bool provider = true}) async {
    if (provider) {
      api.capabilities = const VideoConferenceCapabilities(
        mic: true,
        cam: true,
      );
    }
    calls = VideoConfCubit(
      api: api,
      signals: signals,
      myId: 'me',
      events: events.stream,
      clock: clock,
    );
    calls.opens.listen(opened.add);
    calls.errors.listen(errors.add);
    await pumpEventQueue();
  }

  void signal(String action, {String callId = 'c9', String uid = 'ann'}) =>
      events.add(
        VideoConferenceSignal(
          action: action,
          callId: callId,
          uid: uid,
          rid: 'dm',
        ),
      );

  setUp(() {
    api = _Api();
    signals = _Signals();
    events = StreamController<RealtimeEvent>.broadcast();
    clock = FakeClock();
    opened = [];
    errors = [];
  });

  tearDown(() async {
    await calls.close();
    await events.close();
  });

  test('bez dostawcy rozmowy są ukryte, a próba to komunikat', () async {
    await create(provider: false);
    expect(calls.state.available, isFalse);
    await calls.requestStart('r1');
    await pumpEventQueue();
    expect(calls.state.startRid, isNull);
    expect(errors, [VideoConfError.noProvider]);
  });

  test('instalacja dostawcy (zmiana aplikacji) odsłania rozmowy', () async {
    await create(provider: false);
    api.capabilities = const VideoConferenceCapabilities();
    events.add(const AppsChanged('app/added'));
    await pumpEventQueue();
    expect(calls.state.available, isTrue);
  });

  group('dzwonię', () {
    test('rozmowa bezpośrednia: call co 3 s, odebranie i dołączenie', () async {
      await create();
      await calls.requestStart('dm');
      expect(calls.state.startRid, 'dm');
      calls.setDevices(cam: true);
      await calls.start('dm');
      expect(calls.state.calling?.callId, 'c1');
      expect(signals.sent, ['bob call c1 me dm']);
      clock.advance(const Duration(seconds: 3));
      expect(signals.sent, hasLength(2));

      signal('accepted', callId: 'c1', uid: 'bob');
      await pumpEventQueue();
      expect(calls.state.calling, isNull);
      expect(calls.state.startRid, isNull, reason: 'okienko znika');
      expect(signals.sent.last, 'bob confirmed c1 me dm');
      expect(api.calls, contains('join c1 mic=true cam=true'));
      expect(opened.single.toString(), 'https://meet.example/c1');
      clock.advance(const Duration(seconds: 30));
      expect(signals.sent, hasLength(3), reason: 'bez dalszego dzwonienia');
    });

    test('po 10 próbach: canceled i anulowanie na serwerze', () async {
      await create();
      await calls.start('dm');
      clock.advance(const Duration(seconds: 27));
      expect(signals.sent.where((s) => s.contains(' call ')), hasLength(10));
      clock.advance(const Duration(seconds: 3));
      await pumpEventQueue();
      expect(signals.sent.last, 'bob canceled c1 me dm');
      expect(api.calls.last, 'cancel c1');
      expect(calls.state.calling, isNull);
    });

    test('odrzucenie: koniec dzwonienia i anulowanie', () async {
      await create();
      await calls.start('dm');
      signal('rejected', callId: 'c1', uid: 'bob');
      await pumpEventQueue();
      expect(calls.state.calling, isNull);
      expect(api.calls.last, 'cancel c1');
      expect(opened, isEmpty);
    });

    test('rozmowa grupowa: od razu dołączenie', () async {
      await create();
      api.started = const VideoConferenceStart(
        type: 'videoconference',
        callId: 'g1',
      );
      await calls.start('room');
      await pumpEventQueue();
      expect(calls.state.calling, isNull);
      expect(opened.single.path, '/c1');
    });

    test('adres spoza http i https nie jest otwierany', () async {
      await create();
      api
        ..started = const VideoConferenceStart(
          type: 'videoconference',
          callId: 'g1',
        )
        ..url = Uri.parse('javascript:alert(1)');
      await calls.start('room');
      await pumpEventQueue();
      expect(opened, isEmpty);
      expect(errors, [VideoConfError.failed]);
    });
  });

  group('dzwonią do mnie', () {
    test('call: okienko; wygasa po 10 s bez kolejnego sygnału', () async {
      await create();
      signal('call');
      await pumpEventQueue();
      expect(calls.state.popups.single.callId, 'c9');
      expect(calls.state.ringing, isTrue);
      clock.advance(const Duration(seconds: 9));
      signal('call');
      await pumpEventQueue();
      clock.advance(const Duration(seconds: 9));
      expect(calls.state.popups, hasLength(1), reason: 'sygnał przedłuża');
      clock.advance(const Duration(seconds: 1));
      expect(calls.state.incoming, isEmpty);
    });

    test('odebranie: accepted, potem confirmed i dołączenie', () async {
      await create();
      signal('call');
      await pumpEventQueue();
      calls.accept('c9');
      expect(calls.state.popups, isEmpty, reason: 'okienko chowa się od razu');
      expect(signals.sent.single, 'ann accepted c9 me dm');
      signal('confirmed');
      await pumpEventQueue();
      expect(api.calls.last, 'join c9 mic=true cam=false');
      expect(opened, hasLength(1));
      expect(calls.state.incoming, isEmpty);
    });

    test('odebranie bez potwierdzenia: po 5 s błąd', () async {
      await create();
      signal('call');
      await pumpEventQueue();
      calls.accept('c9');
      clock.advance(const Duration(seconds: 5));
      await pumpEventQueue();
      expect(errors, [VideoConfError.acceptTimeout]);
      expect(calls.state.incoming, isEmpty);
      expect(opened, isEmpty);
    });

    test('odrzucenie: rejected; ten sam call już nie dzwoni', () async {
      await create();
      signal('call');
      await pumpEventQueue();
      calls.reject('c9');
      expect(signals.sent.single, 'ann rejected c9 me dm');
      signal('call');
      await pumpEventQueue();
      expect(calls.state.incoming, isEmpty);
    });

    test('wyciszenie: bez sygnału i bez okienka', () async {
      await create();
      signal('call');
      await pumpEventQueue();
      calls.dismiss('c9');
      expect(signals.sent, isEmpty);
      expect(calls.state.popups, isEmpty);
      expect(calls.state.ringing, isFalse);
    });

    test('anulowanie przez dzwoniącego chowa okienko', () async {
      await create();
      signal('call');
      await pumpEventQueue();
      signal('canceled');
      await pumpEventQueue();
      expect(calls.state.incoming, isEmpty);
    });
  });
}
