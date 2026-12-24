import 'dart:ui' as ui;

import 'package:flutchat/src/desktop/desktop_channel.dart';
import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/desktop/tray_icon_painter.dart';
import 'package:flutchat/src/notifications/app_badge.dart';
import 'package:flutchat/src/notifications/app_badge_io.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _red = Color.from(alpha: 1, red: 1, green: 0, blue: 0);
const _blue = Color.from(alpha: 1, red: 0, green: 0, blue: 1);
const _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);

Future<ui.Image> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  return (await codec.getNextFrame()).image;
}

Future<Color> _pixel(ui.Image image, int x, int y) async {
  final data = (await image.toByteData())!;
  final i = (y * image.width + x) * 4;
  return Color.fromARGB(
    data.getUint8(i + 3),
    data.getUint8(i),
    data.getUint8(i + 1),
    data.getUint8(i + 2),
  );
}

class _RecordingBadge implements BadgePresenter {
  final shown = <UnreadSummary>[];

  @override
  Future<void> show(UnreadSummary unread) async => shown.add(unread);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ikona zasobnika', () {
    const style = TrayIconStyle(
      foreground: _blue,
      badgeBackground: _red,
      badgeForeground: _white,
      label: TextStyle(),
    );

    test('bez nieprzeczytanych: sam dymek', () async {
      final image = await _decode(
        await renderTrayIcon(UnreadSummary.none, style),
      );
      expect(image.width, 64);
      expect(await _pixel(image, 20, 30), _blue);
      expect((await _pixel(image, 58, 6)).a, 0, reason: 'róg bez kółka');
    });

    test('liczba: czerwone kółko w rogu', () async {
      final image = await _decode(
        await renderTrayIcon(const UnreadSummary(count: 4), style),
      );
      expect(await _pixel(image, 20, 40), _blue);
      // Brzeg kółka (z dala od cyfry).
      expect(await _pixel(image, 64 - 17, 3), _red);
    });

    test('kropka: mniejsze kółko', () async {
      final image = await _decode(
        await renderTrayIcon(const UnreadSummary(alert: true), style),
      );
      expect(await _pixel(image, 64 - 11, 11), _red);
      expect(
        await _pixel(image, 64 - 17, 30),
        _blue,
        reason: 'kropka nie zasłania dymka',
      );
    });

    test('tekst w kółku', () {
      expect(trayBadgeText(UnreadSummary.none), isNull);
      expect(trayBadgeText(const UnreadSummary(alert: true)), isNull);
      expect(trayBadgeText(const UnreadSummary(count: 7)), '7');
      expect(trayBadgeText(const UnreadSummary(count: 12)), '9+');
    });
  });

  group('licznik na platformach', () {
    test('nakładka Windows: plik dla liczby, 9+ i kropki', () {
      expect(TaskbarBadgePresenter.assetFor(UnreadSummary.none), isNull);
      expect(
        TaskbarBadgePresenter.assetFor(const UnreadSummary(alert: true)),
        'assets/badge/dot.ico',
      );
      expect(
        TaskbarBadgePresenter.assetFor(
          const UnreadSummary(count: 3, alert: true),
        ),
        'assets/badge/3.ico',
      );
      expect(
        TaskbarBadgePresenter.assetFor(const UnreadSummary(count: 10)),
        'assets/badge/9plus.ico',
      );
    });

    test('bindBadge: stan bieżący i tylko zmiany', () async {
      final unread = ValueNotifier(const UnreadSummary(count: 1));
      final presenter = _RecordingBadge();
      final stop = bindBadge(unread, presenter);
      unread.value = const UnreadSummary(count: 1);
      unread.value = const UnreadSummary(alert: true);
      stop();
      unread.value = UnreadSummary.none;
      expect(presenter.shown, [
        const UnreadSummary(count: 1),
        const UnreadSummary(alert: true),
      ]);
    });
  });

  group('kanał pulpitu', () {
    const channel = MethodChannel('flutchat/desktop-test');
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return call.method == 'trayAvailable' ? false : null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('Linux pyta runner o zasobnik i ustawia licznik w doku', () async {
      final desktop = DesktopChannel(
        channel: channel,
        platform: TargetPlatform.linux,
      );
      expect(await desktop.trayAvailable(), isFalse);
      await desktop.setLauncherEntry(count: 3, countVisible: true);
      await desktop.requestAttention();
      expect(calls.map((c) => c.method), [
        'trayAvailable',
        'setLauncherEntry',
        'requestAttention',
      ]);
      expect(calls[1].arguments, {
        'count': 3,
        'countVisible': true,
        'urgent': false,
      });
      desktop.dispose();
    });

    test('Windows i macOS: zasobnik jest zawsze', () async {
      final desktop = DesktopChannel(
        channel: channel,
        platform: TargetPlatform.windows,
      );
      expect(await desktop.trayAvailable(), isTrue);
      expect(calls, isEmpty);
      desktop.dispose();
    });

    test('runner bez kanału: bez wyjątków, zasobnika brak', () async {
      final desktop = DesktopChannel(
        channel: const MethodChannel('flutchat/brak'),
        platform: TargetPlatform.linux,
      );
      expect(await desktop.trayAvailable(), isFalse);
      await desktop.requestAttention();
      await desktop.setBadgeLabel('3');
      desktop.dispose();
    });

    test('druga kopia aplikacji zgłasza aktywację', () async {
      final desktop = DesktopChannel(
        channel: channel,
        platform: TargetPlatform.linux,
      );
      final activations = <void>[];
      desktop.activations.listen(activations.add);
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            channel.name,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall('activated'),
            ),
            (_) {},
          );
      await pumpEventQueue();
      expect(activations, hasLength(1));
      desktop.dispose();
    });

    test(
      'aktywacja dociera mimo drugiego kanału (licznik i okno osobno)',
      () async {
        // Okno słucha aktywacji, a licznik w doku tworzy własny kanał później.
        final shell = DesktopChannel(
          channel: channel,
          platform: TargetPlatform.linux,
        );
        final activations = <void>[];
        shell.activations.listen(activations.add);
        final badge = DesktopChannel(
          channel: channel,
          platform: TargetPlatform.linux,
        );
        Future<void> activate() => TestDefaultBinaryMessengerBinding
            .instance
            .defaultBinaryMessenger
            .handlePlatformMessage(
              channel.name,
              const StandardMethodCodec().encodeMethodCall(
                const MethodCall('activated'),
              ),
              (_) {},
            );
        await activate();
        await pumpEventQueue();
        expect(activations, hasLength(1));
        badge.dispose();
        await activate();
        await pumpEventQueue();
        expect(
          activations,
          hasLength(2),
          reason: 'zamknięcie drugiego nie odcina',
        );
        shell.dispose();
      },
    );
  });

  group('ustawienia lokalne', () {
    // SYS-10: zamknięcie okna chowa do zasobnika (gdy zasobnik działa), a za pierwszym
    // razem aplikacja o tym mówi.
    test(
      'domyślne: zamykanie do zasobnika, powiadomienia systemowe z treścią',
      () async {
        SharedPreferences.setMockInitialValues({});
        final settings = LocalNotificationSettings(
          await SharedPreferences.getInstance(),
        );
        expect(settings.closeToTray.value, isTrue);
        expect(settings.trayNoticeShown, isFalse);
        expect(settings.options.value, const NotificationOptions());
        settings.dispose();
      },
    );

    test('wyłączone zamykanie do zasobnika zostaje wyłączone', () async {
      SharedPreferences.setMockInitialValues({
        'pulpit.zamykanie_do_zasobnika': false,
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = LocalNotificationSettings(prefs);
      expect(settings.closeToTray.value, isFalse);
      await settings.markTrayNoticeShown();
      expect(LocalNotificationSettings(prefs).trayNoticeShown, isTrue);
      settings.dispose();
    });

    test('zapis i odczyt po ponownym uruchomieniu', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = LocalNotificationSettings(prefs);
      await settings.setCloseToTray(true);
      await settings.setOptions(
        const NotificationOptions(hideContent: true, sound: false),
      );
      final again = LocalNotificationSettings(prefs);
      expect(again.closeToTray.value, isTrue);
      expect(
        again.options.value,
        const NotificationOptions(hideContent: true, sound: false),
      );
      settings.dispose();
      again.dispose();
    });
  });
}
