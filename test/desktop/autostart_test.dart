import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/desktop/autostart.dart';
import 'package:flutchat/src/desktop/desktop_settings.dart';
import 'package:flutchat/src/preferences/desktop_startup_section.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wpis autostartu w systemie: zapisuje wywołania, stan zmienia jak system.
class _FakePort implements LaunchAtLoginPort {
  bool entry = false;
  bool accepts = true;
  bool throws = false;
  String? executable;
  List<String>? arguments;
  int writes = 0;

  @override
  void setProgram(String executable, List<String> arguments) {
    this.executable = executable;
    this.arguments = arguments;
  }

  @override
  bool enable() {
    if (throws) throw StateError('rejestr');
    writes++;
    if (accepts) entry = true;
    return accepts;
  }

  @override
  bool disable() {
    if (accepts) entry = false;
    return accepts;
  }

  @override
  bool get isEnabled {
    if (throws) throw StateError('rejestr');
    return entry;
  }
}

void main() {
  group('Linux: plik w ~/.config/autostart', () {
    test('ścieżka z XDG_CONFIG_HOME, bez niego z HOME', () {
      expect(
        linuxAutostartPath({'XDG_CONFIG_HOME': '/x/cfg', 'HOME': '/x/h'}),
        '/x/cfg/autostart/io.github.gudaja.flutchat.desktop',
      );
      expect(
        linuxAutostartPath({'XDG_CONFIG_HOME': '', 'HOME': '/x/h'}),
        '/x/h/.config/autostart/io.github.gudaja.flutchat.desktop',
      );
    });

    test(
      'AppImage: plik obrazu, nie katalog zamontowany na czas działania',
      () {
        expect(
          autostartExecutable({
            'APPIMAGE': '/opt/apps/flutchat.AppImage',
          }, '/tmp/.mount_flutchXYZ/flutchat'),
          '/opt/apps/flutchat.AppImage',
        );
        expect(
          autostartExecutable({}, '/usr/lib/flutchat/flutchat'),
          '/usr/lib/flutchat/flutchat',
        );
        expect(
          autostartExecutable({'APPIMAGE': ''}, '/a/flutchat'),
          '/a/flutchat',
        );
      },
    );

    test('Flatpak i Snap: autostartu nie ma (zapis w piaskownicy)', () {
      expect(autostartPossible({}), isTrue);
      expect(autostartPossible({'FLATPAK_ID': 'x'}), isFalse);
      expect(autostartPossible({'SNAP': '/snap/x'}), isFalse);
    });

    test('wpis wyłączony w ustawieniach środowiska się nie liczy', () {
      const entry = '[Desktop Entry]\nType=Application\nExec="/a/flutchat"\n';
      expect(linuxAutostartEntryActive(entry), isTrue);
      expect(
        linuxAutostartEntryActive(
          '$entry'
          'Hidden=true\n',
        ),
        isFalse,
      );
      expect(
        linuxAutostartEntryActive(
          '$entry'
          'X-GNOME-Autostart-enabled=false\n',
        ),
        isFalse,
      );
      expect(
        linuxAutostartEntryActive(
          '$entry'
          'Hidden=false\n',
        ),
        isTrue,
      );
      expect(
        linuxAutostartEntryActive('$entry[Desktop Action x]\nHidden=true\n'),
        isTrue,
        reason: 'tylko grupa [Desktop Entry]',
      );
    });
  });

  group('DesktopStartup', () {
    late SharedPreferences prefs;
    late _FakePort port;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      port = _FakePort();
    });

    DesktopStartup startup({bool arguments = true}) => DesktopStartup(
      port: port,
      prefs: prefs,
      executable: '/a/flutchat',
      supportsStartArguments: arguments,
    );

    test('domyślnie wyłączone, bez zapisu w systemie', () async {
      final s = startup();
      await s.refresh();
      expect(s.supported, isTrue);
      expect(s.enabled, isFalse);
      expect(s.startInTray, isFalse);
      expect(port.writes, 0);
    });

    test('stan czytany z systemu, a włączony wpis zapisany od nowa', () async {
      port.entry = true;
      final s = startup();
      await s.refresh();
      expect(s.enabled, isTrue);
      expect(
        port.executable,
        '/a/flutchat',
        reason: 'np. przeniesiony AppImage',
      );
      expect(port.writes, 1);

      port.entry = false; // użytkownik wyłączył wpis w ustawieniach systemu
      await s.refresh();
      expect(s.enabled, isFalse);
      expect(port.writes, 1);
    });

    test('włączenie i wyłączenie; start w zasobniku dodaje argument', () async {
      final s = startup();
      await s.setEnabled(enabled: true);
      expect(port.entry, isTrue);
      expect(port.arguments, isEmpty);
      await s.setStartInTray(enabled: true);
      expect(port.arguments, [startInTrayArgument]);
      expect(startup().startInTray, isTrue, reason: 'zapamiętane');
      await s.setEnabled(enabled: false);
      expect(port.entry, isFalse);
      expect(s.failed, isFalse);
    });

    test('system odmówił: stan bez zmian i błąd', () async {
      port.accepts = false;
      final s = startup();
      await s.setEnabled(enabled: true);
      expect(s.enabled, isFalse);
      expect(s.failed, isTrue);
      port
        ..accepts = true
        ..throws = true;
      await s.refresh();
      expect(s.enabled, isFalse);
    });

    test('macOS (bez argumentów): startu w zasobniku nie ma', () async {
      final s = startup(arguments: false);
      await s.setStartInTray(enabled: true);
      await s.setEnabled(enabled: true);
      expect(s.startInTray, isFalse);
      expect(port.arguments, isEmpty);
    });

    test('bez wpisu w systemie: nieobsługiwane, nic się nie dzieje', () async {
      final s = DesktopStartup(port: null, prefs: prefs, executable: '/a');
      await s.refresh();
      await s.setEnabled(enabled: true);
      expect(s.supported, isFalse);
      expect(s.enabled, isFalse);
    });
  });

  test(
    'powiadomienie o schowaniu do zasobnika tylko za pierwszym razem',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = LocalNotificationSettings(prefs);
      expect(settings.takeTrayNotice(), isTrue);
      expect(settings.takeTrayNotice(), isFalse);
      await pumpEventQueue();
      expect(LocalNotificationSettings(prefs).takeTrayNotice(), isFalse);
      settings.dispose();
    },
  );

  group('preferencje „Okno i uruchamianie”', () {
    late SharedPreferences prefs;
    late _FakePort port;
    late LocalNotificationSettings settings;
    late DesktopStartup startup;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      port = _FakePort();
      settings = LocalNotificationSettings(prefs);
      startup = DesktopStartup(
        port: port,
        prefs: prefs,
        executable: '/a/flutchat',
      );
    });

    tearDown(() => settings.dispose());

    Future<void> pump(
      WidgetTester tester, {
      bool hasTray = true,
      DesktopStartup? startup,
      TargetPlatform platform = TargetPlatform.linux,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildThemeData(RcThemes.byId('light')!),
          locale: const Locale('pl'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopStartupPanel(
                settings: settings,
                hasTray: hasTray,
                startup: startup,
                platform: platform,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final title = find.text('Okno i uruchamianie');
      if (title.evaluate().isNotEmpty &&
          find.text('Uruchamiaj razem z systemem').evaluate().isEmpty &&
          find.text('Zamykaj do zasobnika').evaluate().isEmpty) {
        await tester.tap(title);
        await tester.pumpAndSettle();
      }
    }

    Finder toggle(String label) => find.text(label);

    testWidgets('włączenie autostartu, potem start w zasobniku', (
      tester,
    ) async {
      await pump(tester, startup: startup);
      expect(find.text('Zamykaj do zasobnika'), findsOneWidget);
      expect(find.text('Uruchamiaj razem z systemem'), findsOneWidget);
      expect(
        find.text('Po uruchomieniu z systemem tylko ikona w zasobniku'),
        findsNothing,
        reason: 'najpierw trzeba włączyć autostart',
      );
      await tester.tap(toggle('Uruchamiaj razem z systemem'));
      await tester.pumpAndSettle();
      expect(port.entry, isTrue);
      await tester.tap(
        toggle('Po uruchomieniu z systemem tylko ikona w zasobniku'),
      );
      await tester.pumpAndSettle();
      expect(port.arguments, [startInTrayArgument]);
    });

    testWidgets('zamykanie do zasobnika: wyłącznik', (tester) async {
      await pump(tester, startup: startup);
      expect(settings.closeToTray.value, isTrue);
      await tester.tap(toggle('Zamykaj do zasobnika'));
      await tester.pumpAndSettle();
      expect(settings.closeToTray.value, isFalse);
    });

    testWidgets('odmowa systemu: komunikat (macOS: zgoda w ustawieniach)', (
      tester,
    ) async {
      port.accepts = false;
      await pump(tester, startup: startup, platform: TargetPlatform.macOS);
      await tester.tap(toggle('Uruchamiaj razem z systemem'));
      await tester.pumpAndSettle();
      expect(find.textContaining('czeka na Twoją zgodę'), findsOneWidget);
    });

    testWidgets('bez zasobnika i autostartu sekcji nie ma', (tester) async {
      await pump(tester, hasTray: false);
      expect(find.text('Okno i uruchamianie'), findsNothing);
      await pump(tester, hasTray: false, startup: startup);
      expect(find.text('Zamykaj do zasobnika'), findsNothing);
      expect(find.text('Uruchamiaj razem z systemem'), findsOneWidget);
    });
  });
}
