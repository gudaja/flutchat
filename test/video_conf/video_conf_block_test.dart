import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import 'calls_fakes.dart';

/// Blok `video_conf` wiadomości w osi pokoju: stan z `video-conference.info`.
void main() {
  late RoomPageDeps deps;
  late FakeCallsApi api;

  Future<void> pump(
    WidgetTester tester,
    VideoConference? info, {
    DateTime? archivedAt,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1100, 700);
    addTearDown(tester.view.reset);
    api = FakeCallsApi();
    if (info != null) api.info[info.id] = info;
    deps = RoomPageDeps(
      restApi: api,
      messages: [
        videoConfMessage(message('a'), 'c1').copyWith(archivedAt: archivedAt),
      ],
    );
    await deps.start();
    await tester.pumpWidget(roomApp(deps, panels: roomPanels));
    await tester.pumpAndSettle();
  }

  testWidgets('bez danych rozmowy zostaje sama karta', (tester) async {
    await pump(tester, null);
    expect(find.byType(RcUiKitVideoConferenceCard), findsOneWidget);
    expect(find.byType(RcVideoConfMessage), findsNothing);
  });

  testWidgets('trwająca: uczestnicy z imionami dla czytnika, „Dołącz” wchodzi '
      'z mikrofonem bez kamery', (tester) async {
    await pump(tester, call('c1', users: ['anna', 'ewa', 'jan', 'ola']));
    expect(find.text('Trwa rozmowa'), findsOneWidget);
    expect(find.text('+1 dołączyło'), findsOneWidget);
    expect(find.bySemanticsLabel('Dołączyli: anna, ewa, jan'), findsOneWidget);
    await tester.tap(find.text('Dołącz'));
    await tester.pump();
    expect(api.joins, [('c1', true, false)]);
  });

  testWidgets('zmiana rozmowy w pokoju odświeża blok; zakończona rozmowa '
      'w DM pozwala oddzwonić', (tester) async {
    await pump(
      tester,
      call(
        'c1',
        type: 'direct',
        status: VideoConferenceStatus.calling,
        users: ['bob'],
      ),
    );
    expect(find.text('Dzwonię'), findsOneWidget);
    api.info['c1'] = call(
      'c1',
      type: 'direct',
      status: VideoConferenceStatus.expired,
      ended: true,
    );
    deps.realtime.emit(const VideoConferenceChanged('r1', 'c1'));
    await tester.pumpAndSettle();
    expect(find.text('Rozmowa zakończona'), findsOneWidget);
    expect(find.text('Nikt nie odebrał'), findsOneWidget);
    await tester.tap(find.text('Oddzwoń'));
    await tester.pump();
    expect(deps.account.videoConf!.state.startRid, 'r1');
  });

  testWidgets('wiadomość z archiwum: sama karta, serwer nie jest pytany ani '
      'teraz, ani po zmianie rozmowy', (tester) async {
    await pump(tester, call('c1'), archivedAt: DateTime.utc(2026, 12, 20));
    expect(find.byType(RcUiKitVideoConferenceCard), findsOneWidget);
    expect(find.text('Trwa rozmowa'), findsNothing);
    deps.realtime.emit(const VideoConferenceChanged('r1', 'c1'));
    await tester.pumpAndSettle();
    expect(api.infoCalls, isEmpty);
  });

  testWidgets('zmiana innej rozmowy nie odpytuje serwera', (tester) async {
    await pump(tester, call('c1'));
    api.info['c1'] = call('c1', ended: true);
    deps.realtime.emit(const VideoConferenceChanged('r1', 'c2'));
    await tester.pumpAndSettle();
    expect(find.text('Trwa rozmowa'), findsOneWidget);
  });
}
