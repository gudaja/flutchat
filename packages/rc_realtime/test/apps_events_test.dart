import 'package:rc_core/rc_core.dart';
import 'package:rc_realtime/src/event_parser.dart';
import 'package:test/test.dart';

typedef Frame = Map<String, Object?>;

Frame _frame(String collection, String eventName, List<Object?> args) => {
  'msg': 'changed',
  'collection': collection,
  'id': 'id',
  'fields': {'eventName': eventName, 'args': args},
};

RealtimeEvent? _event(Frame frame) => switch (parseChanged(frame)) {
  EventItem(:final event) => event,
  _ => null,
};

/// Zdarzenia aplikacji i rozmów wideo w kształcie z serwera 9.1.2.
void main() {
  test('stream-apps: klucz zmiany (actions/changed, app/added)', () {
    // Serwer: `streamApps.emitWithoutBroadcast('apps', ['actions/changed', []])`, więc
    // pierwszy argument zdarzenia to lista [klucz, argumenty].
    final changed = _event(
      _frame('stream-apps', 'apps', [
        ['actions/changed', <Object?>[]],
      ]),
    );
    expect((changed! as AppsChanged).key, 'actions/changed');
    final added = _event(
      _frame('stream-apps', 'apps', [
        [
          'app/added',
          ['app-1'],
        ],
      ]),
    );
    expect((added! as AppsChanged).key, 'app/added');
    expect(_event(_frame('stream-apps', 'apps', [])), isNull);
    expect(_event(_frame('stream-apps', 'apps', ['actions/changed'])), isNull);
  });

  test('notify-room videoconf: id rozmowy w pokoju', () {
    final event =
        _event(_frame('stream-notify-room', 'R1/videoconf', ['C1']))!
            as VideoConferenceChanged;
    expect((event.rid, event.callId), ('R1', 'C1'));
    expect(_event(_frame('stream-notify-room', 'R1/videoconf', [3])), isNull);
  });

  test('notify-user video-conference: sygnał rozmowy bezpośredniej', () {
    Frame frame(Object? data) =>
        _frame('stream-notify-user', 'U1/video-conference', [data]);
    final event =
        _event(
              frame({
                'action': 'call',
                'params': {'callId': 'C1', 'uid': 'U2', 'rid': 'R1'},
              }),
            )!
            as VideoConferenceSignal;
    expect(
      (event.action, event.callId, event.uid, event.rid),
      ('call', 'C1', 'U2', 'R1'),
    );
    // Jak web: bez akcji albo z niepełnymi parametrami sygnał jest pomijany.
    expect(
      _event(
        frame({
          'params': {'callId': 'C1', 'uid': 'U2', 'rid': 'R1'},
        }),
      ),
      isNull,
    );
    expect(
      _event(
        frame({
          'action': 'call',
          'params': {'callId': 'C1', 'uid': '', 'rid': 'R1'},
        }),
      ),
      isNull,
    );
    expect(_event(frame('tekst')), isNull);
  });
}
