import 'dart:async';

import 'package:flutchat/src/app/account_services.dart';
import 'package:flutchat/src/notifications/notification_banners.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/popup_tracker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/entry_harness.dart';

const _target = NotificationTarget(
  accountKey: 'konto',
  rid: 'r1',
  messageId: 'm1',
);

const _banner = InAppBanner(
  target: _target,
  title: 'Anna w #general',
  body: 'Spotkanie o 15',
  senderUsername: 'anna',
);

void main() {
  late StreamController<InAppBanner> banners;
  late List<InAppBanner> opened;

  setUp(() {
    banners = StreamController<InAppBanner>.broadcast(sync: true);
    opened = [];
  });

  tearDown(() => banners.close());

  Future<void> pumpBanners(
    WidgetTester tester, {
    Size size = const Size(800, 600),
    double textScale = 1,
    ValueListenable<int>? popups,
  }) async {
    setView(tester, size, textScale: textScale);
    await tester.pumpWidget(
      testApp(
        NotificationBanners(
          banners: banners.stream,
          onOpen: opened.add,
          closeLabel: 'Zamknij',
          popups: popups,
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  Future<void> show(WidgetTester tester, [InAppBanner banner = _banner]) async {
    banners.add(banner);
    await tester.pump();
  }

  testWidgets('dotknięcie otwiera rozmowę i chowa baner', (tester) async {
    await pumpBanners(tester);
    await show(tester);
    expect(find.text('Spotkanie o 15'), findsOneWidget);
    expect(
      tester.getSemantics(
        find.bySemanticsLabel('Anna w #general: Spotkanie o 15'),
      ),
      isSemantics(isButton: true),
    );

    await tester.tap(find.text('Spotkanie o 15'));
    await tester.pump();

    expect(opened, [_banner]);
    expect(find.text('Spotkanie o 15'), findsNothing);
  });

  testWidgets('znika sam po czasie, ale nie pod wskaźnikiem', (tester) async {
    await pumpBanners(tester);
    await show(tester);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(
      location: tester.getCenter(find.text('Spotkanie o 15')),
    );
    await tester.pump(bannerDuration * 2);
    expect(find.text('Spotkanie o 15'), findsOneWidget);

    await mouse.moveTo(Offset.zero);
    await tester.pump(bannerDuration);
    expect(find.text('Spotkanie o 15'), findsNothing);
    expect(opened, isEmpty);
  });

  testWidgets('nowy baner zastępuje stary i liczy czas od nowa', (
    tester,
  ) async {
    await pumpBanners(tester);
    await show(tester);
    await tester.pump(bannerDuration ~/ 2);
    await show(
      tester,
      const InAppBanner(target: _target, title: 'Bob', body: 'Druga'),
    );
    expect(find.text('Spotkanie o 15'), findsNothing);

    await tester.pump(bannerDuration ~/ 2 + const Duration(seconds: 1));
    expect(find.text('Druga'), findsOneWidget);
    await tester.pump(bannerDuration);
    expect(find.text('Druga'), findsNothing);
  });

  testWidgets(
    'klawiatura: Tab do banera, Enter otwiera; krzyżyk i Esc zamykają',
    (tester) async {
      await pumpBanners(tester);
      await show(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(opened, [_banner]);

      await show(tester);
      await tester.tap(find.bySemanticsLabel('Zamknij'));
      await tester.pump();
      expect(find.text('Spotkanie o 15'), findsNothing);

      await show(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('Spotkanie o 15'), findsNothing);
      expect(opened, hasLength(1));
    },
  );

  testWidgets('pod otwartym menu albo oknem baner czeka ukryty', (
    tester,
  ) async {
    final popups = ValueNotifier(0);
    await pumpBanners(tester, popups: popups);
    await show(tester);
    popups.value = 1;
    await tester.pump();
    expect(find.text('Spotkanie o 15'), findsNothing);
    popups.value = 0;
    await tester.pump();
    expect(find.text('Spotkanie o 15'), findsOneWidget);
  });

  testWidgets('licznik menu i okien nawigatora', (tester) async {
    final tracker = PopupTracker();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.light()),
        navigatorObservers: [tracker],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showRcModal<void>(
              context: context,
              builder: (_) => const RcModal(title: 'Okno', child: SizedBox()),
            ),
            child: const Text('Otwórz'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Otwórz'));
    await tester.pumpAndSettle();
    expect(tracker.open.value, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tracker.open.value, 0);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('tekst ×$scale na 320 px bez przepełnienia', (tester) async {
      await pumpBanners(tester, size: const Size(320, 640), textScale: scale);
      await show(
        tester,
        InAppBanner(
          target: _target,
          title: 'Bardzo długa nazwa nadawcy w bardzo długim kanale',
          body: 'Treść ' * 40,
          senderUsername: 'anna',
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }

  group('adres z powiadomienia', () {
    test('wiadomość w pokoju: pokój z ?msg=', () {
      expect(notificationLocation(_target), '/pokoj/r1?msg=m1');
    });

    test('wątek: panel wątku', () {
      expect(
        notificationLocation(
          const NotificationTarget(
            accountKey: 'konto',
            rid: 'r1',
            threadId: 't1',
            messageId: 'm2',
          ),
        ),
        '/pokoj/r1/watek/t1',
      );
    });
  });

  group('rozmowa widoczna przy adresie', () {
    test('bez pokoju: żadna', () {
      expect(visibleConversation(const {}, besideContent: true), isNull);
    });

    test('pokój z wątkiem obok osi albo zasłaniającym ją', () {
      final beside = visibleConversation(const {
        'rid': 'r1',
        'panel': 'watek',
        'param': 't1',
      }, besideContent: true)!;
      expect(
        (beside.rid, beside.threadId, beside.timelineVisible),
        ('r1', 't1', true),
      );
      final over = visibleConversation(const {
        'rid': 'r1',
        'panel': 'watek',
        'param': 't1',
      }, besideContent: false)!;
      expect(over.timelineVisible, isFalse);
    });

    test('inny panel nie jest wątkiem', () {
      final room = visibleConversation(const {
        'rid': 'r1',
        'panel': 'czlonkowie',
      }, besideContent: false)!;
      expect((room.threadId, room.timelineVisible), (null, true));
    });
  });
}
