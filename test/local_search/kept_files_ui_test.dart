import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/device_files_section.dart';
import 'package:flutchat/src/local_search/device_history_cubit.dart';
import 'package:flutchat/src/media/file_keeper.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/media_fakes.dart';
import '../login/entry_harness.dart' show setView;
import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import 'local_search_harness.dart';

const _pdf = Attachment(
  type: 'file',
  title: 'raport.pdf',
  titleLink: '/file-upload/P/raport.pdf',
);

const _removed = Attachment(
  type: 'removed-file',
  text: 'Plik usunięty przez politykę przechowywania',
);

const _keptLabel =
    'Plik tylko na tym urządzeniu: serwer usunął go po terminie przechowywania';

KeptFile _copy(String link, {String id = 'm1', int day = 1}) => KeptFile(
  key: ServerMediaUrls.cacheKey(
    ServerMediaUrls(Uri.parse('https://chat.example.com')).file(link)!,
  ),
  messageId: id,
  rid: 'r1',
  ts: DateTime.utc(2026, 1, day),
);

void main() {
  group('NAP-36: plik usunięty przez serwer, kopia na urządzeniu', () {
    final pruned = message(
      'p1',
      text: 'Raport kwartalny',
    ).copyWith(attachments: const [_removed], prunedAttachments: const [_pdf]);

    Future<RoomPageDeps> pump(WidgetTester tester, {bool copy = true}) async {
      final kept = MemoryKeptFiles();
      if (copy) kept.put(_copy(_pdf.titleLink!), [1, 2, 3]);
      final deps = RoomPageDeps(messages: [pruned])
        ..mediaCache = KeptMemoryCache(kept);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(1000, 700);
      addTearDown(tester.view.reset);
      await deps.start();
      await tester.pumpWidget(roomApp(deps));
      await tester.pumpAndSettle();
      return deps;
    }

    testWidgets('z kopią: plik jak przed usunięciem i znak z opisem', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byType(FileCard), findsOneWidget);
      expect(find.text('raport.pdf'), findsOneWidget);
      expect(find.textContaining('Plik usunięty przez'), findsNothing);
      final tile = find.ancestor(
        of: find.text('Raport kwartalny', findRichText: true),
        matching: find.byType(RcMessageTile),
      );
      final mark = find.descendant(
        of: tile,
        matching: find.byIcon(RcIcons.archive),
      );
      expect(mark, findsOneWidget);
      expect(
        find.ancestor(of: mark, matching: find.byTooltip(_keptLabel)),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          RegExp('Raport kwartalny.*$_keptLabel', dotAll: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('bez kopii: to, co podał serwer, bez znaku', (tester) async {
      await pump(tester, copy: false);
      expect(find.byType(FileCard), findsNothing);
      expect(find.textContaining('Plik usunięty przez'), findsOneWidget);
      expect(find.byIcon(RcIcons.archive), findsNothing);
    });
  });

  group('Historia na urządzeniu: pliki', () {
    late MemoryKeptFiles kept;

    Future<LocalSearchDeps> open(
      WidgetTester tester, {
      Size size = const Size(900, 1400),
      double textScale = 1,
      bool web = false,
    }) async {
      kept = MemoryKeptFiles()
        ..put(_copy('/file-upload/A/a.png'), List.filled(3 * 1024 * 1024, 1))
        ..put(_copy('/file-upload/B/b.pdf', id: 'm2'), List.filled(1024, 1));
      final deps = LocalSearchDeps();
      deps.accounts.mediaCache = KeptMemoryCache(kept);
      deps.archive.enabled = true;
      await deps.start();
      setView(tester, size, textScale: textScale);
      await tester.pumpWidget(
        deps.app(location: Routes.deviceHistory, web: web),
      );
      await tester.pumpAndSettle();
      return deps;
    }

    Future<void> choose(
      WidgetTester tester,
      String field,
      String option,
    ) async {
      final select = find.bySemanticsLabel(RegExp('^$field:'));
      await tester.ensureVisible(select);
      await tester.pumpAndSettle();
      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    testWidgets('tryb, limity, zajęte miejsce i usunięcie kopii po '
        'potwierdzeniu', (tester) async {
      final deps = await open(tester);
      expect(find.text('Pliki na tym urządzeniu'), findsOneWidget);
      expect(find.bySemanticsLabel('Kopie plików: Wyłączone'), findsOneWidget);
      expect(find.bySemanticsLabel('Miejsce na kopie: 2 GB'), findsOneWidget);
      expect(find.bySemanticsLabel('Największy plik: 100 MB'), findsOneWidget);
      expect(find.text('2 kopie plików zajmują 3 MB.'), findsOneWidget);

      await choose(tester, 'Kopie plików', 'Tylko obrazy');
      expect(deps.archive.calls.last, 'files images 2147483648 104857600');
      await choose(tester, 'Miejsce na kopie', 'Bez limitu');
      expect(deps.archive.calls.last, 'files images null 104857600');
      await choose(tester, 'Największy plik', '1 GB');
      expect(deps.archive.calls.last, 'files images null 1073741824');
      expect(
        find.bySemanticsLabel('Miejsce na kopie: Bez limitu'),
        findsOneWidget,
      );

      final clear = find.widgetWithText(RcButton, 'Usuń kopie plików');
      await tester.ensureVisible(clear);
      await tester.pumpAndSettle();
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text('Usunąć kopie plików?'), findsOneWidget);
      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();
      expect(kept.entries, hasLength(2));

      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(RcButton, 'Usuń'));
      await tester.pumpAndSettle();
      expect(kept.entries, isEmpty);
      expect(deps.archive.calls.last, 'files off null 1073741824');
      expect(find.text('Kopii plików jeszcze nie ma.'), findsOneWidget);
      expect(tester.widget<RcButton>(clear).onPressed, isNull);
    });

    testWidgets('klawiatura: Tab do trybu, Enter otwiera menu, strzałka i '
        'Enter wybierają', (tester) async {
      final deps = await open(tester);
      final mode = find.bySemanticsLabel('Kopie plików: Wyłączone');
      await tester.ensureVisible(mode);
      await tester.pumpAndSettle();
      for (var i = 0; i < 30; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused != null &&
            find
                .descendant(
                  of: find.byWidget(focused.widget),
                  matching: find.text('Wyłączone'),
                )
                .evaluate()
                .isNotEmpty) {
          break;
        }
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Wszystkie pliki'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(deps.archive.calls, ['files all 2147483648 104857600']);
    });

    testWidgets('bez zachowywania wiadomości: podpowiedź; postęp kopiowania '
        'i czekanie na Wi-Fi', (tester) async {
      final archive = (await open(tester)).archive;
      await archive.setEnabled(enabled: false);
      await tester.pumpAndSettle();
      expect(
        find.text('Kopie powstają, gdy zachowywanie wiadomości jest włączone.'),
        findsOneWidget,
      );

      await archive.setEnabled(enabled: true);
      await archive.setFileSettings(
        const KeptFilesSettings(mode: KeptFilesMode.all),
      );
      await tester.pumpAndSettle();
      final activity = ValueNotifier(KeeperActivity.copying);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildThemeData(RcThemes.light()),
          locale: const Locale('pl'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: BlocProvider(
                create: (_) =>
                    DeviceHistoryCubit(archive, kept: kept, activity: activity),
                child: const DeviceFilesSection(available: true),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Trwa kopiowanie plików.'), findsOneWidget);
      activity.value = KeeperActivity.waitingForUnmetered;
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Czeka na sieć bez limitu danych'),
        findsOneWidget,
      );
      expect(
        tester
            .getSemantics(find.textContaining('Czeka na sieć'))
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('w przeglądarce tylko wyjaśnienie', (tester) async {
      await open(tester, web: true);
      expect(find.text('Pliki na tym urządzeniu'), findsOneWidget);
      expect(
        find.textContaining('W przeglądarce aplikacja nie trzyma kopii'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('^Kopie plików:')), findsNothing);
    });

    for (final scale in [1.5, 2.0]) {
      testWidgets('okno 320, tekst ×$scale: bez przepełnień', (tester) async {
        await open(tester, size: const Size(320, 800), textScale: scale);
        await tester.scrollUntilVisible(
          find.text('Usuń kopie plików'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
