import 'package:flutchat/src/notifications/local_notifications_platform.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    as fln;
import 'package:flutter_test/flutter_test.dart';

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
}
