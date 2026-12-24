import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/device_history_page.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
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
  DateTime? checkedAt,
}) => ArchiveDownloadProgress(
  paused: paused,
  waitingForNetwork: waiting,
  checkedAt: checkedAt,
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

  Future<void> confirmEnable(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(RcModal),
        matching: find.widgetWithText(RcButton, 'Włącz'),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('zachowywanie: domyślnie wyłączone, opis terminu, włączenie po '
      'informacji o braku szyfrowania i błąd zmiany', (tester) async {
    final deps = await open(tester, settings: _retention());
    final toggle = find.byType(RcToggle).first;
    expect(tester.widget<RcToggle>(toggle).value, isFalse);
    // Opis mówi, co się zbiera, że aplikacja musi działać i że wylogowanie usuwa.
    for (final part in [
      'wszystkich pokoi konta, także szyfrowanych',
      'pokoje dołączone później',
      'gdy aplikacja działa',
      'wylogowanie ją usuwa',
    ]) {
      expect(find.textContaining(part), findsOneWidget, reason: part);
    }
    expect(
      find.text('Serwer usuwa wiadomości starsze niż 30 dni.'),
      findsOneWidget,
    );
    expect(find.textContaining('Przeglądarka może sama usunąć'), findsNothing);
    // Bez zachowywania i bez zleceń: nie ma pobierania ani listy pokoi.
    expect(find.text('Pobierz'), findsNothing);
    expect(find.text('Pokoje'), findsNothing);

    // Najpierw informacja; anulowanie niczego nie włącza.
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Zachowywać historię na tym urządzeniu?'), findsOneWidget);
    expect(find.textContaining('bez własnego szyfrowania'), findsOneWidget);
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();
    expect(deps.archive.calls, isEmpty);
    expect(tester.widget<RcToggle>(toggle).value, isFalse);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await confirmEnable(tester);
    expect(deps.archive.calls, ['enabled true']);
    expect(tester.widget<RcToggle>(toggle).value, isTrue);

    // Wyłączenie bez pytania.
    deps.archive.error = const RcNetworkException('brak sieci');
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Nie udało się wykonać zmiany.'), findsOneWidget);
    expect(tester.widget<RcToggle>(toggle).value, isTrue);
    expect(deps.archive.calls, ['enabled true', 'enabled false']);
  });

  testWidgets('automat: bez „Pobierz”, postęp zbiorczy, stan „aktualna” z datą '
      'i wstrzymanie', (tester) async {
    final deps = LocalSearchDeps();
    deps.archive
      ..enabled = true
      ..progress = _progress();
    await deps.start();
    setView(tester, const Size(900, 1400));
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
    await tester.pumpAndSettle();
    expect(find.text('Pobieranie historii'), findsOneWidget);
    expect(find.text('Pobierz'), findsNothing);
    expect(find.text('Przestań pobierać'), findsNothing);
    expect(
      find.text(
        'Pokoje: 1 z 2, pobrane wiadomości: 2\u00a0400. Trwa pobieranie.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Wstrzymaj'));
    await tester.pump();
    expect(deps.archive.calls, ['paused true']);
    deps.archive.emitProgress(_progress(paused: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pobieranie wstrzymane.'), findsOneWidget);
    await tester.tap(find.text('Wznów'));
    await tester.pump();
    expect(deps.archive.calls.last, 'paused false');

    deps.archive.emitProgress(
      _progress(done: 2, checkedAt: DateTime(2026, 12, 23, 14, 5)),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Historia aktualna, sprawdzona 23 gru 2026'),
      findsOneWidget,
    );
    expect(find.textContaining('14:05'), findsOneWidget);
    expect(find.text('Wstrzymaj'), findsNothing);
    expect(find.text('Pobierz'), findsNothing);
  });

  testWidgets('automat na koncie bez pokoi: stan zamiast pustej sekcji, '
      'czytany przez czytnik; z samym zaproszeniem tak samo', (tester) async {
    final handle = tester.ensureSemantics();
    final deps = LocalSearchDeps();
    final invite = testRoom('r3', 'zaproszenie');
    deps.accounts.rooms.current = [
      RoomEntry(
        subscription: invite.subscription.copyWith(
          status: SubscriptionStatus.invited,
          inviter: const UserRef(id: 'u2', username: 'ewa'),
        ),
      ),
    ];
    deps.archive.enabled = true;
    await deps.start();
    setView(tester, const Size(320, 900), textScale: 2);
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    const text =
        'Konto nie ma teraz żadnych pokoi. Historia pokoi, do których '
        'dołączysz, będzie pobierana sama.';
    await tester.scrollUntilVisible(
      find.text(text),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    expect(find.text(text), findsOneWidget);
    expect(
      tester.getSemantics(find.text(text)),
      isSemantics(label: text, isLiveRegion: true),
    );
    // Lista „Pokoje” przy pustym polu szukania nie mówi o niepasujących.
    await tester.scrollUntilVisible(
      find.text('Konto nie ma teraz żadnych pokoi.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Żaden pokój nie pasuje.'), findsNothing);

    // Pierwszy pokój: zwykły postęp zamiast tekstu.
    deps.accounts.rooms.current = [testRoom('r1', 'general')];
    deps.archive.emitProgress(_progress(done: 0));
    await tester.pumpAndSettle();
    expect(find.text(text), findsNothing);
    handle.dispose();
  });

  testWidgets('przed listą pokoi z serwera żaden tekst nie mówi, że konto nie '
      'ma pokoi', (tester) async {
    final deps = LocalSearchDeps();
    deps.accounts.rooms.listSynced = false;
    deps.archive.enabled = true;
    await deps.start();
    setView(tester, const Size(320, 1400), textScale: 2);
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Konto nie ma'), findsNothing);
    expect(find.text('Żaden pokój nie pasuje.'), findsNothing);

    deps.accounts.rooms.emit(const []);
    await tester.pumpAndSettle();
    expect(find.text('Konto nie ma teraz żadnych pokoi.'), findsOneWidget);
  });

  testWidgets('automat, wszystkie pokoje wyłączone: stan zamiast pustej '
      'sekcji, czytany przez czytnik; włączenie pokoju go zdejmuje', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final deps = LocalSearchDeps();
    deps.archive
      ..enabled = true
      ..excluded = {'r1', 'r2'};
    await deps.start();
    setView(tester, const Size(320, 1400), textScale: 2);
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    const text =
        'Wszystkie pokoje są wyłączone na liście niżej, więc historia nie jest '
        'pobierana. Historia pokoi, które tam włączysz albo do których '
        'dołączysz, będzie pobierana sama.';
    await tester.scrollUntilVisible(
      find.text(text),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Konto nie ma'), findsNothing);
    expect(
      tester.getSemantics(find.text(text)),
      isSemantics(label: text, isLiveRegion: true),
    );

    final general = find.descendant(
      of: find.widgetWithText(PreferenceToggle, 'general'),
      matching: find.byType(RcToggle),
    );
    await tester.ensureVisible(general);
    await tester.pumpAndSettle();
    await tester.tap(general);
    await tester.pumpAndSettle();
    expect(deps.archive.calls, ['excluded r1 false']);
    expect(find.text(text), findsNothing);
    handle.dispose();
  });

  testWidgets('lista pokoi: wyłączenie i przywrócenie, szukanie, opis, że '
      'pobrane zostają', (tester) async {
    final deps = LocalSearchDeps();
    deps.archive
      ..enabled = true
      ..progress = _progress()
      ..excluded = {'r2'};
    await deps.start();
    setView(tester, const Size(900, 1400));
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
    await tester.pumpAndSettle();
    expect(find.text('Pokoje'), findsOneWidget);
    expect(
      find.textContaining('Wiadomości już pobrane zostają na urządzeniu.'),
      findsOneWidget,
    );
    Finder row(String title) => find.widgetWithText(PreferenceToggle, title);
    bool on(String title) => tester
        .widget<RcToggle>(
          find.descendant(of: row(title), matching: find.byType(RcToggle)),
        )
        .value;
    expect(on('general'), isTrue);
    expect(
      find.descendant(of: row('general'), matching: find.text('Pobrany')),
      findsOneWidget,
    );
    expect(on('wyjazdy'), isFalse);
    expect(
      find.descendant(
        of: row('wyjazdy'),
        matching: find.text('Wyłączony, pobrane wiadomości zostają'),
      ),
      findsOneWidget,
    );

    await tester.tap(row('general'));
    await tester.pumpAndSettle();
    expect(deps.archive.calls, ['excluded r1 true']);
    expect(on('general'), isFalse);
    await tester.tap(row('wyjazdy'));
    await tester.pumpAndSettle();
    expect(deps.archive.calls.last, 'excluded r2 false');
    expect(on('wyjazdy'), isTrue);

    await tester.enterText(find.byType(TextField), 'WYJ');
    await tester.pumpAndSettle();
    expect(row('wyjazdy'), findsOneWidget);
    expect(row('general'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nic takiego');
    await tester.pumpAndSettle();
    expect(find.text('Żaden pokój nie pasuje.'), findsOneWidget);
  });

  testWidgets('lista pokoi: zaproszeń nie ma, ukryte są, długą listę dokłada '
      '„Pokaż więcej”', (tester) async {
    final deps = LocalSearchDeps();
    final invite = testRoom('r3', 'zaproszenie');
    final hidden = testRoom('r4', 'ukryty');
    deps.accounts.rooms.current = [
      for (var i = 0; i < 60; i++) testRoom('p$i', 'pokój ${100 + i}'),
      RoomEntry(
        subscription: invite.subscription.copyWith(
          status: SubscriptionStatus.invited,
          inviter: const UserRef(id: 'u2', username: 'ewa'),
        ),
      ),
      hidden.copyWith(subscription: hidden.subscription.copyWith(open: false)),
    ];
    deps.archive.enabled = true;
    await deps.start();
    setView(tester, const Size(900, 1400));
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
    await tester.pumpAndSettle();
    final rows = find.byType(PreferenceToggle);
    // Główny przełącznik i 50 pokoi.
    expect(rows, findsNWidgets(51));
    expect(find.text('zaproszenie'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Pokaż więcej'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('pokój 149'), findsOneWidget);
    expect(find.text('pokój 150', skipOffstage: false), findsNothing);
    await tester.ensureVisible(find.text('Pokaż więcej'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pokaż więcej'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('ukryty'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('pokój 159', skipOffstage: false), findsOneWidget);
    expect(find.text('Pokaż więcej', skipOffstage: false), findsNothing);
    expect(find.text('zaproszenie', skipOffstage: false), findsNothing);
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

  testWidgets('pobieranie wybranych pokoi bez zachowywania (sprzed automatu): '
      'postęp, wstrzymanie, wznowienie i przerwanie', (tester) async {
    final deps = LocalSearchDeps();
    deps.archive.progress = _progress();
    await deps.start();
    setView(tester, const Size(900, 1000));
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory));
    await tester.pumpAndSettle();
    expect(find.text('Pobierz całą historię'), findsOneWidget);
    expect(find.text('Pokoje'), findsNothing);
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

    // Nowy pokój na liście: „Pobierz” go dodaje.
    deps.accounts.rooms.emit([
      ...deps.accounts.rooms.current,
      testRoom('r3', 'nowy'),
    ]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pobierz'));
    await tester.pump();
    expect(deps.archive.calls.last, 'download all');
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
        'Wiadomości: 12\u00a0500, w tym zachowanych po terminie albo z opuszczonych '
        'pokoi: 300. '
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
    expect(find.textContaining('z opuszczonych pokoi: 0.'), findsOneWidget);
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

  for (final (width, scale, auto) in [
    (320.0, 1.0, false),
    (320.0, 2.0, false),
    (320.0, 2.0, true),
  ]) {
    testWidgets('okno $width, tekst ×$scale, automat: $auto: bez przepełnień', (
      tester,
    ) async {
      final deps = LocalSearchDeps(settings: _retention());
      deps.archive
        ..enabled = auto
        ..progress = _progress(paused: true);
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
