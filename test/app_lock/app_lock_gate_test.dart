import 'dart:async';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/lock_policy.dart';
import 'package:flutchat/src/app_lock/lock_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/focus_helpers.dart';
import '../kierunek/rtl_app_harness.dart';

const pin = '246810';

/// Blokada z kodem [code] (null: bez kodu), po wczytaniu zapisu. Mało przebiegów PBKDF2.
Future<AppLockController> lockWith(
  WidgetTester tester, {
  String? code = pin,
  bool unlocked = false,
  DateTime Function()? clock,
}) async {
  final store = MemoryAppLockStore();
  final lock = AppLockController(store: store, clock: clock, iterations: 10);
  await tester.runAsync(() async {
    if (code != null) {
      final setup = AppLockController(store: store, iterations: 10);
      await setup.load();
      await setup.setPin(code);
      setup.dispose();
    }
    await lock.load();
    if (unlocked && code != null) await lock.unlock(code);
  });
  return lock;
}

/// Zamyka drzewo przed blokadą (jej licznik czasu i słuchacze).
Future<void> finish(WidgetTester tester, AppLockController lock) async {
  await tester.pumpWidget(const SizedBox.shrink());
  lock.dispose();
}

final rooms = find.textContaining('general');

/// Czeka na prawdziwe PBKDF2 (poza udawanym czasem testu), aż [done] albo do limitu.
Future<void> settle(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 50 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> enterPin(WidgetTester tester, String code) async {
  final lock = find.text('Aplikacja zablokowana');
  final before = find.textContaining('Zły kod PIN').evaluate().length;
  // Szósta cyfra sama wysyła kod.
  await tester.enterText(find.byType(TextField).first, code);
  await settle(
    tester,
    () =>
        lock.evaluate().isEmpty ||
        find.textContaining('Zły kod PIN').evaluate().length != before ||
        find.textContaining('Za dużo').evaluate().isNotEmpty,
  );
}

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  testWidgets(
    'zablokowana aplikacja: treść niewidoczna, bez czytnika i klawiatury',
    (tester) async {
      final lock = await lockWith(tester);
      final semantics = tester.ensureSemantics();
      await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);

      expect(find.text('Aplikacja zablokowana'), findsOneWidget);
      // Ekrany pod spodem są zbudowane (stan zostaje), ale nie widać ich i czytnik ich nie ma.
      expect(rooms, findsNothing);
      expect(find.textContaining('general', skipOffstage: false), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('general')), findsNothing);
      final focused = FocusManager.instance.primaryFocus?.context;
      expect(focused?.findAncestorWidgetOfExactType<LockScreen>(), isNotNull);

      await enterPin(tester, '000000');
      expect(find.textContaining('Zły kod PIN'), findsOneWidget);
      expect(rooms, findsNothing);

      await enterPin(tester, pin);
      expect(find.text('Aplikacja zablokowana'), findsNothing);
      expect(rooms, findsWidgets);
      expect(find.bySemanticsLabel(RegExp('general')), findsWidgets);
      semantics.dispose();
      await finish(tester, lock);
    },
  );

  testWidgets('po złym kodzie kursor wraca do pola', (tester) async {
    // Zapis licznika prób trwa dłużej niż klatka: pole zdąży się wyłączyć,
    // jak przy prawdziwym PBKDF2.
    final store = _HeldStore();
    final lock = AppLockController(store: store, iterations: 10);
    await tester.runAsync(() async {
      final setup = AppLockController(store: store, iterations: 10);
      await setup.load();
      await setup.setPin(pin);
      setup.dispose();
      await lock.load();
    });
    await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);

    store.hold = Completer<void>();
    await tester.enterText(find.byType(TextField).first, '000000');
    await settle(tester, () => store.waiting);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).enabled,
      isFalse,
    );
    store.hold!.complete();
    await settle(
      tester,
      () => find.textContaining('Zły kod PIN').evaluate().isNotEmpty,
    );

    expect(find.textContaining('Zły kod PIN'), findsOneWidget);
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.focusNode.hasFocus, isTrue);

    // Enter po szóstej cyfrze: komunikat o złym kodzie zostaje.
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.textContaining('Zły kod PIN'), findsOneWidget);
    await finish(tester, lock);
  });

  testWidgets(
    'magazynu nie da się odczytać: treść zakryta i „Spróbuj ponownie”',
    (tester) async {
      final store = _HeldStore();
      final lock = AppLockController(store: store, iterations: 10);
      await tester.runAsync(() async {
        final setup = AppLockController(store: store, iterations: 10);
        await setup.load();
        await setup.setPin(pin);
        setup.dispose();
        store.readFails = true;
        await lock.load();
      });
      await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);

      expect(
        find.textContaining('Nie udało się odczytać kodu'),
        findsOneWidget,
      );
      expect(find.textContaining('uszkodzony'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(rooms, findsNothing);
      final retry = find.widgetWithText(RcButton, 'Spróbuj ponownie');

      await tester.tap(retry);
      await settle(tester, () => false);
      expect(
        find.text('Dalej nie da się odczytać magazynu haseł.'),
        findsOneWidget,
      );
      expect(rooms, findsNothing);

      store.readFails = false;
      await tester.tap(retry);
      await settle(tester, () => find.byType(TextField).evaluate().isNotEmpty);
      expect(retry, findsNothing);
      expect(rooms, findsNothing, reason: 'po odczycie trzeba wpisać kod');
      await enterPin(tester, pin);
      expect(rooms, findsWidgets);
      await finish(tester, lock);
    },
  );

  testWidgets('po przerwie za złe kody kursor wraca do pola', (tester) async {
    var now = DateTime.utc(2026, 12, 24, 12);
    final store = MemoryAppLockStore();
    final lock = AppLockController(
      store: store,
      clock: () => now,
      iterations: 10,
    );
    await tester.runAsync(() async {
      await lock.load();
      await lock.setPin(pin);
      lock.lockNow();
      for (var i = 0; i <= freeAttempts; i++) {
        await lock.unlock('000000');
      }
    });
    expect(lock.retryAt, isNotNull);
    await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).enabled,
      isFalse,
    );

    now = lock.retryAt!.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.focusNode.hasFocus, isTrue);
    await finish(tester, lock);
  });

  testWidgets('skrót klawiszowy i menu konta blokują aplikację', (
    tester,
  ) async {
    final lock = await lockWith(tester, unlocked: true);
    await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);
    expect(rooms, findsWidgets);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(lock.status, AppLockStatus.locked);
    expect(rooms, findsNothing);

    await enterPin(tester, pin);
    expect(rooms, findsWidgets);
    await tester.tap(find.byType(RcAccountButton).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zablokuj teraz'));
    await tester.pumpAndSettle();
    expect(lock.status, AppLockStatus.locked);
    expect(find.text('Aplikacja zablokowana'), findsOneWidget);
    await finish(tester, lock);
  });

  testWidgets('menu konta bez kodu nie ma blokady', (tester) async {
    final lock = await lockWith(tester, code: null);
    await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);
    await tester.tap(find.byType(RcAccountButton).first);
    await tester.pumpAndSettle();
    expect(find.text('Zablokuj teraz'), findsNothing);
    await finish(tester, lock);
  });

  testWidgets(
    'zapomniany kod: ostrzeżenie, a po zgodzie wylogowanie wszystkich kont',
    (tester) async {
      final lock = await lockWith(tester);
      await pumpRtlApp(
        tester,
        direction: TextDirection.ltr,
        appLock: lock,
        // Po wylogowaniu aplikacja wraca do wyboru serwera.
        stubServer: (api) =>
            when(() => api.discover(any())).thenAnswer((_) async => testServer),
      );

      await tester.tap(find.text('Nie pamiętam kodu PIN'));
      await tester.pumpAndSettle();
      expect(find.text('Nie pamiętasz kodu PIN?'), findsOneWidget);
      expect(
        find.textContaining('lokalna historia wiadomości'),
        findsOneWidget,
      );
      expect(find.textContaining('wszystkie 2 konta'), findsOneWidget);
      expect(focusedButtonText(), 'Anuluj');
      // Bez zgody nic się nie dzieje.
      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();
      expect(lock.enabled, isTrue);
      expect(find.textContaining('general', skipOffstage: false), findsWidgets);

      await tester.tap(find.text('Nie pamiętam kodu PIN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wyloguj wszystkie konta'));
      await tester.pumpAndSettle();
      expect(lock.enabled, isFalse);
      expect(lock.status, AppLockStatus.unlocked);
      expect(find.text('Aplikacja zablokowana'), findsNothing);
      expect(find.textContaining('general', skipOffstage: false), findsNothing);
      await finish(tester, lock);
    },
  );

  testWidgets('serwer wymaga blokady: najpierw trzeba ustawić kod', (
    tester,
  ) async {
    final lock = await lockWith(tester, code: null);
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      appLock: lock,
      configure: (accounts) => accounts.settings = const ServerSettings({
        'Force_Screen_Lock': true,
        'Force_Screen_Lock_After': 60,
      }),
    );
    expect(find.text('Serwer wymaga blokady aplikacji'), findsOneWidget);
    expect(rooms, findsNothing);
    expect(find.text('Anuluj'), findsNothing);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '135790');
    await tester.enterText(fields.at(1), '135790');
    await tester.tap(find.text('Ustaw kod'));
    await settle(tester, () => lock.enabled);
    expect(lock.enabled, isTrue);
    expect(lock.timeout, 60);
    expect(rooms, findsWidgets);
    await finish(tester, lock);
  });

  testWidgets('„wstecz” przy blokadzie nie zmienia ekranów pod zasłoną', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final lock = await lockWith(tester);
    await pumpRtlApp(
      tester,
      size: rtlNarrow,
      direction: TextDirection.ltr,
      initialLocation: Routes.room('r1'),
      appLock: lock,
    );
    final composer = find.byType(RcComposer, skipOffstage: false);
    expect(composer, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(composer, findsOneWidget, reason: 'pokój dalej otwarty');

    // Okno „Nie pamiętam kodu” zamyka „wstecz”, a nie ekran pod spodem.
    await tester.tap(find.text('Nie pamiętam kodu PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Nie pamiętasz kodu PIN?'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Nie pamiętasz kodu PIN?'), findsNothing);
    expect(composer, findsOneWidget);

    await enterPin(tester, pin);
    expect(find.byType(RcComposer), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
    await finish(tester, lock);
  });

  testWidgets('telefon: w przełączniku aplikacji zasłona zamiast treści', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final lock = await lockWith(tester, unlocked: true);
    await pumpRtlApp(
      tester,
      size: rtlNarrow,
      direction: TextDirection.ltr,
      appLock: lock,
    );
    expect(rooms, findsWidgets);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.byType(LockCurtain), findsOneWidget);
    expect(rooms, findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byType(LockCurtain), findsNothing);
    expect(rooms, findsWidgets);
    debugDefaultTargetPlatformOverride = null;
    await finish(tester, lock);
  });
}

/// Pamięć blokady, której zapis czeka na [hold], gdy jest ustawione.
final class _HeldStore implements AppLockStore {
  AppLockRecord? _record;
  Completer<void>? hold;
  bool waiting = false;
  bool readFails = false;

  @override
  Future<bool> get available async => true;

  @override
  Future<AppLockRecord?> read() async {
    if (readFails) throw const AppLockStoreUnreadable();
    return _record;
  }

  @override
  Future<void> write(AppLockRecord record) async {
    final wait = hold;
    if (wait != null) {
      waiting = true;
      await wait.future;
      waiting = false;
    }
    _record = record;
  }

  @override
  Future<void> delete() async => _record = null;
}
