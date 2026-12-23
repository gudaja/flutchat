import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/notifications/local_notifications_platform.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    as fln;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wtyczka bez „uruchomiono z powiadomienia” (jak na Linuksie).
class _PluginWithoutLaunch extends Fake
    implements fln.FlutterLocalNotificationsPlugin {
  @override
  Future<fln.NotificationAppLaunchDetails?> getNotificationAppLaunchDetails() =>
      throw UnimplementedError();
}

/// Zwykły start aplikacji (nie z powiadomienia).
class _PluginNotLaunched extends Fake
    implements fln.FlutterLocalNotificationsPlugin {
  @override
  Future<fln.NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async =>
      const fln.NotificationAppLaunchDetails(false);
}

/// Wtyczka, której połączenie z D-Bus pada w tle po starcie (Linux bez sesji D-Bus).
class _PluginFailingInBackground extends Fake
    implements fln.FlutterLocalNotificationsPlugin {
  @override
  Future<bool?> initialize({
    required fln.InitializationSettings settings,
    fln.DidReceiveNotificationResponseCallback?
    onDidReceiveNotificationResponse,
    fln.DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async {
    unawaited(
      Future<void>.delayed(
        Duration.zero,
        () => throw const SocketException('brak gniazda D-Bus'),
      ),
    );
    return true;
  }

  @override
  T? resolvePlatformSpecificImplementation<
    T extends fln.FlutterLocalNotificationsPlatform
  >() {
    if (T == fln.LinuxFlutterLocalNotificationsPlugin) {
      return null;
    }
    throw UnimplementedError();
  }
}

/// Linux z demonem, który zgłasza (albo nie) `body-markup`; zapisuje pokazane treści.
class _LinuxPlugin extends Fake implements fln.FlutterLocalNotificationsPlugin {
  _LinuxPlugin({required this.markup});

  final bool markup;
  final bodies = <String?>[];
  final titles = <String?>[];

  @override
  Future<bool?> initialize({
    required fln.InitializationSettings settings,
    fln.DidReceiveNotificationResponseCallback?
    onDidReceiveNotificationResponse,
    fln.DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  T? resolvePlatformSpecificImplementation<
    T extends fln.FlutterLocalNotificationsPlatform
  >() => T == fln.LinuxFlutterLocalNotificationsPlugin
      ? _LinuxImplementation(markup) as T
      : null;

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    fln.NotificationDetails? notificationDetails,
    String? payload,
  }) async {
    titles.add(title);
    bodies.add(body);
  }
}

class _LinuxImplementation extends Fake
    implements fln.LinuxFlutterLocalNotificationsPlugin {
  _LinuxImplementation(this.markup);

  final bool markup;

  @override
  Future<fln.LinuxServerCapabilities> getCapabilities() async =>
      fln.LinuxServerCapabilities(
        otherCapabilities: const {},
        body: true,
        bodyHyperlinks: true,
        bodyImages: true,
        bodyMarkup: markup,
        iconMulti: false,
        iconStatic: true,
        persistence: true,
        sound: true,
        actions: true,
        actionIcons: false,
      );
}

const _payload = '{"a":"konto","r":"r1"}';

SystemNotification _n({bool silent = false, bool reply = true}) =>
    SystemNotification(
      id: 7,
      title: '#r1',
      body: 'alice: cześć',
      payload: _payload,
      threadKey: 'konto',
      silent: silent,
      allowReply: reply,
      count: 3,
    );

void main() {
  final texts = NotificationTexts.polish;

  group('szczegóły powiadomienia', () {
    test('Android: kanał wiadomości, grupa konta, licznik i odpowiedź', () {
      final android = LocalNotificationsPlatform.details(_n(), texts).android!;
      expect(android.channelId, androidChannelId);
      expect(android.channelName, texts.channelName);
      expect(android.groupKey, 'konto');
      expect(android.number, 3);
      expect(android.silent, isFalse);
      final reply = android.actions!.single;
      expect(reply.id, replyActionId);
      expect(reply.inputs.single.label, texts.replyPlaceholder);
    });

    test('Linux: kategoria wiadomości, bez dźwięku przy cichym', () {
      final loud = LocalNotificationsPlatform.details(_n(), texts).linux!;
      expect(loud.category, fln.LinuxNotificationCategory.imReceived);
      expect(loud.suppressSound, isFalse);
      expect(loud.sound, isNotNull);
      final quiet = LocalNotificationsPlatform.details(
        _n(silent: true),
        texts,
      ).linux!;
      expect(quiet.suppressSound, isTrue);
      expect(quiet.sound, isNull);
    });

    test('Windows: pole odpowiedzi, akcja niesie dane powiadomienia', () {
      final windows = LocalNotificationsPlatform.details(_n(), texts).windows!;
      expect(windows.inputs.single.id, replyActionId);
      expect(windows.actions.single.inputId, replyActionId);
      expect(windows.actions.single.arguments, endsWith(_payload));
      final none = LocalNotificationsPlatform.details(
        _n(reply: false),
        texts,
      ).windows!;
      expect(none.actions, isEmpty);
      expect(none.inputs, isEmpty);
    });

    test('iOS i macOS: kategoria z polem odpowiedzi, wątek konta', () {
      final ios = LocalNotificationsPlatform.details(_n(), texts).iOS!;
      expect(ios.categoryIdentifier, darwinReplyCategory);
      expect(ios.threadIdentifier, 'konto');
      expect(ios.presentSound, isTrue);
      final quiet = LocalNotificationsPlatform.details(
        _n(silent: true, reply: false),
        texts,
      ).macOS!;
      expect(quiet.categoryIdentifier, isNull);
      expect(quiet.presentSound, isFalse);
    });
  });

  group('odpowiedzi z wtyczki', () {
    test('kliknięcie', () {
      final r = LocalNotificationsPlatform.convert(
        const fln.NotificationResponse(
          notificationResponseType:
              fln.NotificationResponseType.selectedNotification,
          payload: _payload,
        ),
      );
      expect(r, const NotificationResponse(payload: _payload));
    });

    test('Android i iOS: odpowiedź z polem tekstowym', () {
      final r = LocalNotificationsPlatform.convert(
        const fln.NotificationResponse(
          notificationResponseType:
              fln.NotificationResponseType.selectedNotificationAction,
          payload: _payload,
          actionId: replyActionId,
          input: 'jasne',
        ),
      );
      expect(r.isReply, isTrue);
      expect(r.input, 'jasne');
      expect(r.payload, _payload);
    });

    test('Windows: akcja w argumentach, tekst w danych', () {
      final details = LocalNotificationsPlatform.details(_n(), texts).windows!;
      final arguments = details.actions.single.arguments;
      final r = LocalNotificationsPlatform.convert(
        fln.NotificationResponse(
          notificationResponseType:
              fln.NotificationResponseType.selectedNotificationAction,
          payload: arguments,
          actionId: arguments,
          data: const {replyActionId: 'jasne'},
        ),
      );
      expect(
        r,
        const NotificationResponse(
          payload: _payload,
          actionId: replyActionId,
          input: 'jasne',
        ),
      );
    });

    test('Windows: kliknięcie w treść (akcja = dane powiadomienia)', () {
      final r = LocalNotificationsPlatform.convert(
        const fln.NotificationResponse(
          notificationResponseType:
              fln.NotificationResponseType.selectedNotification,
          payload: _payload,
          actionId: _payload,
        ),
      );
      expect(r, const NotificationResponse(payload: _payload));
    });
  });

  test('możliwości platform', () {
    LocalNotificationsPlatform at(TargetPlatform p) =>
        LocalNotificationsPlatform(platform: p);
    expect(at(TargetPlatform.linux).capabilities.reply, isFalse);
    expect(at(TargetPlatform.windows).capabilities.reply, isTrue);
    expect(at(TargetPlatform.linux).capabilities.asksPermission, isFalse);
    expect(at(TargetPlatform.android).capabilities.asksPermission, isTrue);
    expect(at(TargetPlatform.macOS).capabilities.asksPermission, isTrue);
  });

  group('Android: odpowiedź z tła, gdy aplikacja nie działa', () {
    fln.NotificationResponse reply(String text) => fln.NotificationResponse(
      notificationResponseType:
          fln.NotificationResponseType.selectedNotificationAction,
      actionId: replyActionId,
      input: text,
      payload: _payload,
    );

    LocalNotificationsPlatform android() => LocalNotificationsPlatform(
      plugin: _PluginNotLaunched(),
      platform: TargetPlatform.android,
    );

    setUp(TestWidgetsFlutterBinding.ensureInitialized);

    test('zapisana odpowiedź trafia do aplikacji raz', () async {
      SharedPreferences.setMockInitialValues({});
      await notificationBackgroundHandler(reply('jasne'));
      final platform = android();
      expect(await platform.launchResponses(), [
        const NotificationResponse(
          payload: _payload,
          actionId: replyActionId,
          input: 'jasne',
        ),
      ]);
      expect(
        await platform.launchResponses(),
        isEmpty,
        reason: 'bez drugiego wysłania',
      );
    });

    test('odpowiedź starsza niż doba przepada', () async {
      final old = DateTime.now().subtract(const Duration(hours: 25));
      SharedPreferences.setMockInitialValues({
        'powiadomienia.oczekujace': [
          jsonEncode({
            'payload': _payload,
            'actionId': replyActionId,
            'input': 'stara',
            'at': old.millisecondsSinceEpoch,
          }),
        ],
      });
      expect(await android().launchResponses(), isEmpty);
    });
  });

  test(
    'Linux: start bez pytania wtyczki o uruchomienie z powiadomienia',
    () async {
      SharedPreferences.setMockInitialValues({});
      final platform = LocalNotificationsPlatform(
        plugin: _PluginWithoutLaunch(),
        platform: TargetPlatform.linux,
      );
      expect(await platform.launchResponses(), isEmpty);
    },
  );

  test(
    'Linux: treść bez znaczników, gdy demon je interpretuje (body-markup)',
    () async {
      const text =
          'bob: 1 < 2 & <a href="https://zly.pl">kliknij</a> <img src="x">';
      for (final markup in [true, false]) {
        final plugin = _LinuxPlugin(markup: markup);
        final platform = LocalNotificationsPlatform(
          plugin: plugin,
          platform: TargetPlatform.linux,
        );
        expect(await platform.initialize(NotificationTexts.polish), isTrue);
        await platform.show(
          const SystemNotification(
            id: 1,
            title: '#a & <b>',
            body: text,
            payload: _payload,
          ),
        );
        expect(
          plugin.bodies.single,
          markup
              ? 'bob: 1 &lt; 2 &amp; &lt;a href="https://zly.pl"&gt;kliknij&lt;/a&gt; '
                    '&lt;img src="x"&gt;'
              : text,
        );
        expect(
          plugin.titles.single,
          '#a & <b>',
          reason: 'tytuł to zwykły tekst',
        );
      }
    },
  );

  test('Linux bez sesji D-Bus: błąd wtyczki w tle nie wycieka', () async {
    final platform = LocalNotificationsPlatform(
      plugin: _PluginFailingInBackground(),
      platform: TargetPlatform.linux,
    );
    // Bez strefy z obsługą błędów błąd z tła oblałby test jako nieobsłużony.
    expect(await platform.initialize(NotificationTexts.polish), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 10));
  });
}
