import 'dart:async';
import 'dart:io';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/held_links.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/notification_fakes.dart';
import '../kierunek/rtl_app_harness.dart';
import '../room/fakes.dart' show FakeMessageRepository, message;
import 'app_lock_gate_test.dart' show enterPin, finish, lockWith, pin;

class _Links implements LinkSource {
  final controller = StreamController<Uri>();

  @override
  Stream<Uri> get links => controller.stream;
}

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  test(
    'linki czekają na odblokowanie, także przed wczytaniem zapisu',
    () async {
      final store = MemoryAppLockStore();
      final setup = AppLockController(store: store, iterations: 10);
      await setup.load();
      await setup.setPin(pin);
      setup.dispose();

      final lock = AppLockController(store: store, iterations: 10);
      addTearDown(lock.dispose);
      final source = _Links();
      final received = <Uri>[];
      HeldLinkSource(source, lock).links.listen(received.add);

      // Zimny start: link przychodzi, zanim wiadomo, czy jest kod.
      source.controller.add(Uri.parse('rocketchat://room?rid=r1'));
      await pumpEventQueue();
      expect(received, isEmpty);
      await lock.load();
      expect(received, isEmpty);
      source.controller.add(Uri.parse('rocketchat://invite?token=x'));
      await pumpEventQueue();
      expect(received, isEmpty);

      await lock.unlock(pin);
      await pumpEventQueue();
      expect(received.map((u) => u.host), ['room', 'invite']);
      source.controller.add(Uri.parse('rocketchat://auth?token=y'));
      await pumpEventQueue();
      expect(received, hasLength(3));
    },
  );

  test('powiadomienia bez treści, gdy blokada ją ukrywa', () async {
    SharedPreferences.setMockInitialValues({});
    final notifications = AppNotifications(
      platform: FakeNotificationPlatform(),
      prefs: await SharedPreferences.getInstance(),
    );
    var hidden = false;
    var changes = 0;
    notifications.options.addListener(() => changes++);
    expect(notifications.options.value.hideContent, isFalse);
    notifications.contentHidden = () => hidden;
    expect(notifications.options.value.hideContent, isFalse);
    hidden = true;
    expect(notifications.options.value.hideContent, isTrue);
    expect(notifications.options.value.sound, isTrue);
    // Zmiana ustawień użytkownika dalej dociera do powiadomień.
    await notifications.settings.setOptions(
      const NotificationOptions(sound: false),
    );
    expect(changes, 1);
    expect(notifications.options.value.hideContent, isTrue);
    expect(notifications.options.value.sound, isFalse);
  });

  testWidgets('pod blokadą czytnik nie ogłasza nowych wiadomości', (
    tester,
  ) async {
    final announced = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (message) async {
        final map = message! as Map<Object?, Object?>;
        if (map['type'] == 'announce') {
          announced.add((map['data']! as Map)['message'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(
            SystemChannels.accessibility,
            null,
          ),
    );
    final messages = FakeMessageRepository()..timeline = [message('m0')];
    final lock = await lockWith(tester, unlocked: true);
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      initialLocation: Routes.room('r1'),
      appLock: lock,
      configure: (accounts) => accounts.messages = messages,
    );

    messages.setTimeline([
      message('n1', text: 'Jawna', after: const Duration(minutes: 1)),
      ...messages.timeline,
    ]);
    await tester.pump(const Duration(seconds: 1));
    expect(announced, hasLength(1));
    expect(announced.single, contains('Jawna'));

    lock.lockNow();
    await tester.pump();
    messages.setTimeline([
      message('n2', text: 'Tajna', after: const Duration(minutes: 2)),
      ...messages.timeline,
    ]);
    await tester.pump(const Duration(seconds: 1));
    expect(announced, hasLength(1));
    await finish(tester, lock);
  });

  testWidgets(
    'po wybudzeniu komputera czytnik nie ogłasza, zanim zadziała blokada',
    (tester) async {
      final announced = <String>[];
      tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (
            message,
          ) async {
            final map = message! as Map<Object?, Object?>;
            if (map['type'] == 'announce') {
              announced.add((map['data']! as Map)['message'] as String);
            }
            return null;
          });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<Object?>(
              SystemChannels.accessibility,
              null,
            ),
      );
      var now = DateTime(2026, 12, 24, 12);
      final messages = FakeMessageRepository()..timeline = [message('m0')];
      final lock = await lockWith(tester, unlocked: true, clock: () => now);
      await pumpRtlApp(
        tester,
        direction: TextDirection.ltr,
        initialLocation: Routes.room('r1'),
        appLock: lock,
        configure: (accounts) => accounts.messages = messages,
      );

      // Uśpienie: zegar ścienny poszedł o godziny, licznik czasu blokady jeszcze stoi.
      now = now.add(const Duration(hours: 8));
      messages.setTimeline([
        message('n1', text: 'Tajna', after: const Duration(minutes: 1)),
        ...messages.timeline,
      ]);
      await tester.pump(const Duration(seconds: 1));
      expect(announced, isEmpty);
      await finish(tester, lock);
    },
  );

  testWidgets('plik upuszczony na zablokowane okno nie trafia do rozmowy', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('upuszczenie');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/notatka.txt')..writeAsStringSync('abc');
    final lock = await lockWith(tester);
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      initialLocation: Routes.room('r1'),
      appLock: lock,
    );
    expect(find.text('Aplikacja zablokowana'), findsOneWidget);

    final center = tester.getCenter(
      find.byType(RcComposer, skipOffstage: false),
    );
    Future<void> platform(String method, Object arguments) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'desktop_drop',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, arguments),
          ),
          (_) {},
        );
    await platform('entered', [center.dx, center.dy]);
    await tester.pump();
    await tester.runAsync(() async {
      await platform('performOperation', [file.path]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    await enterPin(tester, pin);
    expect(find.text('Aplikacja zablokowana'), findsNothing);
    expect(find.text('notatka.txt'), findsNothing);
    await finish(tester, lock);
  });
}
