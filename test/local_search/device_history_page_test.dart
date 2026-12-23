import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/device_history_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart' show testRoom;
import '../login/entry_harness.dart' show setView;
import 'local_search_harness.dart';

const _day = Duration.millisecondsPerDay;

ServerSettings _retention({int days = 90}) => ServerSettings({
  'RetentionPolicy_Enabled': true,
  'RetentionPolicy_AppliesToChannels': true,
  'RetentionPolicy_TTL_Channels': days * _day,
  'RetentionPolicy_AppliesToGroups': true,
  'RetentionPolicy_TTL_Groups': 30 * _day,
  // Nieobjęte rozmowy bezpośrednie nie liczą się do terminu.
  'RetentionPolicy_TTL_DMs': _day,
});

ArchiveDownloadProgress _progress({
  int done = 1,
  bool paused = false,
  bool waiting = false,
}) => ArchiveDownloadProgress(
  paused: paused,
  waitingForNetwork: waiting,
  rooms: {
    for (final (i, rid) in ['r1', 'r2'].indexed)
      rid: RoomDownloadProgress(
        rid: rid,
        phase: i < done
            ? ArchiveDownloadPhase.done
            : ArchiveDownloadPhase.history,
        messages: 1200,
      ),
  },
);

void main() {
  test('termin przechowywania: najkrótszy z objętych rodzajów pokoi', () {
    expect(retentionDays(const ServerSettings({})), isNull);
    expect(retentionDays(_retention()), 30);
    expect(
      retentionDays(
        const ServerSettings({
          'RetentionPolicy_Enabled': true,
          'RetentionPolicy_AppliesToChannels': true,
          'RetentionPolicy_TTL_Channels': 36 * Duration.millisecondsPerHour,
        }),
      ),
      2,
    );
  });

  Future<LocalSearchDeps> open(
    WidgetTester tester, {
    ServerSettings? settings,
    bool web = false,
    Size size = const Size(900, 1000),
    double textScale = 1,
  }) async {
    final deps = LocalSearchDeps(settings: settings);
    await deps.start();
    setView(tester, size, textScale: textScale);
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory, web: web));
    await tester.pumpAndSettle();
    return deps;
  }

  testWidgets('zachowywanie: domyślnie wyłączone, opis terminu, włączenie i '
      'błąd zmiany', (tester) async {
    final deps = await open(tester, settings: _retention());
    final toggle = find.byType(RcToggle);
    expect(tester.widget<RcToggle>(toggle).value, isFalse);
    expect(find.textContaining('Kopia jest tylko tutaj'), findsOneWidget);
    expect(
      find.text('Serwer usuwa wiadomości starsze niż 30 dni.'),
      findsOneWidget,
    );
    expect(find.textContaining('Przeglądarka może sama usunąć'), findsNothing);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(deps.archive.calls, ['enabled true']);
    expect(tester.widget<RcToggle>(toggle).value, isTrue);

    deps.archive.error = const RcNetworkException('brak sieci');
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Nie udało się wykonać zmiany.'), findsOneWidget);
    expect(tester.widget<RcToggle>(toggle).value, isTrue);
  });

  testWidgets('bez terminu na serwerze i ostrzeżenie w przeglądarce', (
    tester,
  ) async {
    await open(tester, web: true);
    expect(
      find.text('Serwer nie ma teraz włączonego terminu przechowywania.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Przeglądarka może sama usunąć'),
      findsOneWidget,
    );
  });

  testWidgets('pobieranie: start, postęp, wstrzymanie, wznowienie i '
      'przerwanie', (tester) async {
    final deps = await open(tester);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text('Pobierz'));
    await tester.pump();
    expect(deps.archive.calls, ['download all']);

    deps.archive.emitProgress(_progress());
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.5,
    );
    expect(
      find.text('Pokoje: 1 z 2, pobrane wiadomości: 2\u00a0400.'),
      findsOneWidget,
    );
    expect(find.text('Pobierz'), findsNothing);
    await tester.tap(find.text('Wstrzymaj'));
    await tester.pump();
    expect(deps.archive.calls.last, 'paused true');

    deps.archive.emitProgress(_progress(paused: true));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Pokoje: 1 z 2, pobrane wiadomości: 2\u00a0400. Pobieranie wstrzymane.',
      ),
      findsOneWidget,
    );
    expect(find.text('Wstrzymaj'), findsNothing);
    await tester.tap(find.text('Wznów'));
    await tester.pump();
    expect(deps.archive.calls.last, 'paused false');

    deps.archive.emitProgress(_progress(waiting: true));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Czeka na połączenie z serwerem.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Przestań pobierać'));
    await tester.pump();
    expect(deps.archive.calls.last, 'cancel all');

    deps.archive.emitProgress(_progress(done: 2));
    await tester.pumpAndSettle();
    expect(find.textContaining('Historia pobrana.'), findsOneWidget);
    expect(find.text('Wstrzymaj'), findsNothing);
    expect(find.text('Wznów'), findsNothing);
    // Wszystkie pokoje z listy pobrane: nie ma czego dodać.
    expect(find.text('Pobierz'), findsNothing);
  });

  testWidgets('zaproszenie bez odpowiedzi nie przywraca „Pobierz” po końcu', (
    tester,
  ) async {
    // Archiwum nie pobiera zaproszeń (zlecenie od razu znika), więc pokoju nigdy nie ma
    // w postępie.
    final deps = LocalSearchDeps();
    final invite = testRoom('r3', 'zaproszenie');
    deps.accounts.rooms.current = [
      ...deps.accounts.rooms.current,
      RoomEntry(
        subscription: invite.subscription.copyWith(
          status: SubscriptionStatus.invited,
          inviter: const UserRef(id: 'u2', username: 'ewa'),
        ),
      ),
    ];
    deps.archive.progress = _progress(done: 2);
    await deps.start();
    setView(tester, const Size(900, 1000));
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
    await tester.pumpAndSettle();
    expect(find.textContaining('Historia pobrana.'), findsOneWidget);
    expect(find.text('Pobierz'), findsNothing);
  });

  testWidgets('miejsce i usunięcie zachowanych wiadomości po potwierdzeniu', (
    tester,
  ) async {
    final deps = LocalSearchDeps();
    deps.archive.usageValue = const LocalStorageUsage(
      messages: 12500,
      archived: 300,
      bytes: 5 * 1024 * 1024,
    );
    await deps.start();
    setView(tester, const Size(900, 1000));
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Wiadomości: 12\u00a0500, w tym zachowanych po terminie: 300. '
        'Dane konta zajmują 5 MB.',
      ),
      findsOneWidget,
    );

    final clear = find.widgetWithText(RcButton, 'Usuń zachowane wiadomości');
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(find.text('Usunąć zachowane wiadomości?'), findsOneWidget);
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();
    expect(deps.archive.calls, isEmpty);

    await tester.tap(clear);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RcButton, 'Usuń'));
    await tester.pumpAndSettle();
    expect(deps.archive.calls, ['clear']);
    expect(find.textContaining('zachowanych po terminie: 0.'), findsOneWidget);
    expect(tester.widget<RcButton>(clear).onPressed, isNull);
  });

  testWidgets('miejsce odświeża się po pobraniu pokoju bez nowych wiadomości', (
    tester,
  ) async {
    final deps = await open(tester);
    deps.archive.emitProgress(_progress());
    await tester.pumpAndSettle();
    expect(find.textContaining('Wiadomości: 0,'), findsOneWidget);

    deps.archive.usageValue = const LocalStorageUsage(
      messages: 11,
      archived: 0,
      bytes: 0,
    );
    deps.archive.emitProgress(_progress(done: 2));
    await tester.pumpAndSettle();
    expect(find.textContaining('Wiadomości: 11,'), findsOneWidget);
  });

  for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0)]) {
    testWidgets('okno $width, tekst ×$scale: bez przepełnień', (tester) async {
      final deps = LocalSearchDeps(settings: _retention());
      deps.archive.progress = _progress(paused: true);
      deps.archive.usageValue = const LocalStorageUsage(
        messages: 12500,
        archived: 300,
        bytes: 5 * 1024 * 1024,
      );
      await deps.start();
      setView(tester, Size(width, 800), textScale: scale);
      await tester.pumpWidget(
        deps.app(location: Routes.deviceHistory, web: true),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Usuń zachowane wiadomości'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
