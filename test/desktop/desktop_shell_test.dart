import 'dart:async';
import 'dart:ui';

import 'package:flutchat/src/desktop/desktop_ports.dart';
import 'package:flutchat/src/desktop/desktop_shell.dart';
import 'package:flutchat/src/desktop/tray_icon_painter.dart';
import 'package:flutchat/src/desktop/window_placement.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show TextStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/desktop_fakes.dart';

final _texts = NotificationTexts.polish;

// Kolory atrapy motywu; rysowanie ikony w tych testach jest podmienione.
const _style = TrayIconStyle(
  foreground: Color.from(alpha: 1, red: 0, green: 0, blue: 0),
  badgeBackground: Color.from(alpha: 1, red: 1, green: 0, blue: 0),
  badgeForeground: Color.from(alpha: 1, red: 1, green: 1, blue: 1),
  label: TextStyle(),
);

final class _Harness {
  _Harness({
    this.trayAvailable = true,
    bool trayAccepts = true,
    bool closeToTray = false,
    this._onQuit,
    this.platform = TargetPlatform.linux,
    this.startHidden = false,
  }) : tray = FakeShellTray(accepts: trayAccepts),
       closeToTray = ValueNotifier(closeToTray);

  /// Czy panel ma teraz zasobnik (może zniknąć w trakcie pracy).
  bool trayAvailable;
  final Future<void> Function()? _onQuit;
  final screens = const [Size(1920, 1080)];
  final window = FakeShellWindow();
  final FakeShellTray tray;
  final attention = FakeShellAttention();
  final ValueNotifier<bool> closeToTray;
  final unread = ValueNotifier(UnreadSummary.none);
  final presence = ValueNotifier<UserPresence?>(UserPresence.online);
  final allowedStatuses = ValueNotifier(trayStatuses);
  final TargetPlatform platform;
  final bool startHidden;
  int closedToTray = 0;
  final statuses = <UserPresence>[];
  final rendered = <UnreadSummary>[];
  int quits = 0;
  late WindowPlacementStore store;
  late DesktopShell shell;

  Future<void> start({
    Map<String, Object> prefs = const {},
    WindowPlacementStore Function(SharedPreferences prefs)? storeFor,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final shared = await SharedPreferences.getInstance();
    store = storeFor?.call(shared) ?? WindowPlacementStore(shared);
    shell = DesktopShell(
      window: window,
      tray: tray,
      attention: attention,
      placements: store,
      closeToTray: closeToTray,
      unread: unread,
      style: _style,
      trayAvailable: () async => trayAvailable,
      presence: presence,
      statuses: allowedStatuses,
      platform: platform,
      onStatusSelected: statuses.add,
      onQuit: () async {
        quits++;
        await _onQuit?.call();
      },
      onClosedToTray: () => closedToTray++,
      startHidden: startHidden,
      quitTimeout: const Duration(milliseconds: 50),
      screens: () => screens,
      minimumSize: const Size(360, 480),
      saveDelay: const Duration(milliseconds: 10),
      showPoll: const Duration(milliseconds: 5),
      renderIcon: (u, s) async {
        rendered.add(u);
        return Uint8List.fromList([u.count]);
      },
    );
    await shell.start();
  }
}

/// Zapis położenia, który kończy się dopiero po [gate] (wolny dysk).
class _SlowStore extends WindowPlacementStore {
  _SlowStore(super.prefs);

  final gate = Completer<void>();
  final written = <WindowPlacement>[];

  @override
  Future<void> write(WindowPlacement placement) async {
    await gate.future;
    written.add(placement);
  }
}

String _saved(WindowPlacement p) =>
    '{"x":${p.bounds.left},"y":${p.bounds.top},'
    '"w":${p.bounds.width},"h":${p.bounds.height},"max":${p.maximized}}';

void main() {
  group('położenie okna', () {
    test('przywraca zapisane położenie, rozmiar i maksymalizację', () async {
      final h = _Harness();
      await h.start(
        prefs: {
          'okno.polozenie': _saved(
            const WindowPlacement(
              Rect.fromLTWH(100, 50, 1000, 700),
              maximized: true,
            ),
          ),
        },
      );
      expect(h.window.bounds, const Rect.fromLTWH(100, 50, 1000, 700));
      expect(h.window.isMaximized, isTrue);
      expect(h.window.centered, 0);
    });

    test(
      'okno poza ekranami (odłączony monitor): rozmiar zostaje, okno na środku',
      () async {
        final h = _Harness();
        await h.start(
          prefs: {
            'okno.polozenie': _saved(
              const WindowPlacement(Rect.fromLTWH(4000, 100, 900, 600)),
            ),
          },
        );
        expect(h.window.bounds!.size, const Size(900, 600));
        expect(h.window.centered, 1);
      },
    );

    test(
      'okno jeszcze niepokazane: położenie ponowione po pokazaniu, bez zapisu '
      'położenia nadanego przez system',
      () async {
        final h = _Harness();
        h.window.isVisible = false;
        const saved = WindowPlacement(Rect.fromLTWH(120, 80, 900, 650));
        await h.start(prefs: {'okno.polozenie': _saved(saved)});
        expect(h.window.bounds, saved.bounds);

        // GTK pokazuje okno po pierwszej klatce i stawia je w (0, 0).
        h.window
          ..bounds = const Rect.fromLTWH(0, 0, 900, 650)
          ..isVisible = true
          ..emit(const ShellWindowChanged());
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(h.window.bounds, saved.bounds);
        expect(h.store.read(), saved, reason: 'zapis bez (0, 0)');

        h.window.bounds = const Rect.fromLTWH(300, 200, 900, 650);
        h.window.emit(const ShellWindowChanged());
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(
          h.store.read(),
          const WindowPlacement(Rect.fromLTWH(300, 200, 900, 650)),
        );
        h.shell.dispose();
      },
    );

    test('bez zapisu okno zostaje takie, jak je otworzył system', () async {
      final h = _Harness();
      await h.start();
      expect(h.window.bounds, const Rect.fromLTWH(10, 10, 800, 600));
    });

    test(
      'zapisuje po przesunięciu (z opóźnieniem) i przy zamknięciu',
      () async {
        final h = _Harness();
        await h.start();
        h.window.bounds = const Rect.fromLTWH(30, 40, 900, 650);
        h.window.emit(const ShellWindowChanged());
        expect(h.store.read(), isNull);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(
          h.store.read(),
          const WindowPlacement(Rect.fromLTWH(30, 40, 900, 650)),
        );

        h.window.bounds = const Rect.fromLTWH(0, 0, 1920, 1080);
        h.window.isMaximized = true;
        h.window.requestClose();
        expect(
          h.store.read(),
          const WindowPlacement(
            Rect.fromLTWH(30, 40, 900, 650),
            maximized: true,
          ),
          reason: 'po maksymalizacji zostaje rozmiar sprzed niej',
        );
      },
    );

    test(
      'zakończenie przy zminimalizowanym oknie zostawia położenie',
      () async {
        final h = _Harness();
        await h.start();
        h.window.bounds = const Rect.fromLTWH(30, 40, 900, 650);
        h.shell.savePlacement();
        // Windows: tyle zostaje z okna zwiniętego do paska zadań.
        h.window
          ..isMinimized = true
          ..bounds = const Rect.fromLTWH(-32000, -32000, 160, 28);
        await h.shell.quit();
        expect(
          h.store.read(),
          const WindowPlacement(Rect.fromLTWH(30, 40, 900, 650)),
        );
      },
    );
  });

  group('zamykanie', () {
    test('domyślnie zamknięcie kończy aplikację jak Zakończ', () async {
      final h = _Harness();
      await h.start();
      h.window.requestClose();
      await pumpEventQueue();
      expect(h.window.destroyed, isTrue);
      expect(
        h.quits,
        1,
        reason: 'konta zamykają się także przy zamknięciu okna',
      );
    });

    test('zamknięcie czeka na zapis położenia okna', () async {
      final h = _Harness();
      late _SlowStore store;
      await h.start(storeFor: (prefs) => store = _SlowStore(prefs));
      h.window.bounds = const Rect.fromLTWH(50, 60, 900, 700);
      h.window.requestClose();
      await pumpEventQueue();
      expect(
        h.window.destroyed,
        isFalse,
        reason: 'koniec procesu zgubiłby zapis',
      );
      store.gate.complete();
      await pumpEventQueue();
      expect(store.written.last.bounds, const Rect.fromLTWH(50, 60, 900, 700));
      expect(h.window.destroyed, isTrue);
    });

    test('Zakończ kończy proces mimo błędu przy zamykaniu kont', () async {
      final h = _Harness(onQuit: () async => throw StateError('baza'));
      await h.start();
      h.tray.action(_texts.trayQuit).onSelected();
      await pumpEventQueue();
      expect(h.window.destroyed, isTrue);
    });

    test('Zakończ kończy proces, gdy zamykanie kont wisi', () async {
      final h = _Harness(onQuit: () => Completer<void>().future);
      await h.start();
      h.tray.action(_texts.trayQuit).onSelected();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(h.window.destroyed, isTrue);
    });

    test(
      'zasobnik zniknął w trakcie pracy: zamknięcie nie chowa okna',
      () async {
        final h = _Harness(closeToTray: true);
        await h.start();
        expect(h.shell.hasTray, isTrue);
        h.trayAvailable = false; // np. wyłączone rozszerzenie AppIndicator
        h.window.requestClose();
        await pumpEventQueue();
        expect(
          h.window.destroyed,
          isTrue,
          reason: 'bez ikony nie da się go przywrócić',
        );
      },
    );

    test('z opcją: chowa do zasobnika', () async {
      final h = _Harness(closeToTray: true);
      await h.start();
      expect(h.window.requestClose(), isTrue);
      await pumpEventQueue();
      expect(h.window.isVisible, isFalse);
      expect(h.window.destroyed, isFalse);
      expect(h.tray.labels.first, _texts.trayShow);
    });

    test('z opcją, ale bez zasobnika: okno zamyka się normalnie', () async {
      final h = _Harness(closeToTray: true, trayAvailable: false);
      await h.start();
      expect(h.shell.hasTray, isFalse);
      h.window.requestClose();
      await pumpEventQueue();
      expect(h.window.destroyed, isTrue);
    });

    test('system nie przyjął ikony: jak bez zasobnika', () async {
      final h = _Harness(closeToTray: true, trayAccepts: false);
      await h.start();
      expect(h.shell.hasTray, isFalse);
      h.window.requestClose();
      await pumpEventQueue();
      expect(h.window.destroyed, isTrue);
    });

    test('Zakończ z menu: koniec mimo zamykania do zasobnika', () async {
      final h = _Harness(closeToTray: true);
      await h.start();
      h.tray.action(_texts.trayQuit).onSelected();
      await pumpEventQueue();
      expect(h.quits, 1);
      expect(h.window.destroyed, isTrue);
      expect(h.tray.disposed, isTrue);
      expect(h.window.listenerCount, 0);
    });
  });

  group('start z systemem w zasobniku', () {
    const saved = WindowPlacement(Rect.fromLTWH(120, 80, 900, 650));

    test('z zasobnikiem okno zostaje schowane, menu ma „Pokaż”', () async {
      final h = _Harness(startHidden: true);
      await h.start();
      expect(h.window.isVisible, isFalse);
      expect(h.tray.labels.first, _texts.trayShow);
      expect(h.window.destroyed, isFalse);
    });

    test(
      'bez zasobnika okno się pokazuje (inaczej nie miałoby jak wrócić)',
      () async {
        final h = _Harness(startHidden: true, trayAvailable: false);
        h.window.isVisible = false;
        await h.start();
        expect(h.window.isVisible, isTrue);
      },
    );

    test('zapamiętane położenie przy pierwszym pokazaniu; schowane okno go nie '
        'nadpisuje', () async {
      final h = _Harness(startHidden: true);
      h.window.isVisible = false;
      await h.start(prefs: {'okno.polozenie': _saved(saved)});
      // Linux: GTK ustawia własne miejsce niepokazanemu oknu.
      h.window
        ..bounds = const Rect.fromLTWH(0, 0, 900, 650)
        ..emit(const ShellWindowChanged());
      await Future<void>.delayed(const Duration(milliseconds: 60));
      h.shell.savePlacement();
      await pumpEventQueue();
      expect(h.store.read(), saved, reason: 'zapis bez (0, 0)');
      expect(h.window.isVisible, isFalse, reason: 'bez pokazania po czasie');

      h.tray.action(_texts.trayShow).onSelected();
      expect(h.window.isVisible, isTrue);
      expect(h.window.bounds, saved.bounds);
      h.shell.dispose();
    });

    test(
      'okno pokazane z opóźnieniem dostaje położenie, gdy się pojawi',
      () async {
        final h = _Harness(startHidden: true);
        h.window.isVisible = false;
        await h.start(prefs: {'okno.polozenie': _saved(saved)});
        h.window.bounds = const Rect.fromLTWH(0, 0, 900, 650);
        // Pokazanie w GTK kończy się dopiero w kolejnej klatce.
        h.window.deferShow = true;
        h.shell.showWindow();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(h.window.bounds, const Rect.fromLTWH(0, 0, 900, 650));
        h.window.isVisible = true;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(h.window.bounds, saved.bounds);
        h.shell.dispose();
      },
    );

    test('okno pokazane przez runner: położenie od razu, potem rozmiar użytkownika '
        'zostaje', () async {
      final h = _Harness(startHidden: true);
      h.window.isVisible = false;
      await h.start(prefs: {'okno.polozenie': _saved(saved)});
      h.window.bounds = const Rect.fromLTWH(0, 0, 900, 650);
      // Druga kopia aplikacji (Windows): okno pokazuje runner, bez [showWindow].
      h.window
        ..isVisible = true
        ..emit(const ShellWindowFocused());
      expect(h.window.bounds, saved.bounds);

      const resized = Rect.fromLTWH(40, 50, 1000, 700);
      h.window
        ..bounds = resized
        ..emit(const ShellWindowChanged());
      await Future<void>.delayed(const Duration(milliseconds: 60));
      h.shell.showWindow();
      expect(h.window.bounds, resized);
      expect(h.store.read()?.bounds, resized);
      h.shell.dispose();
    });

    test('zwykły start nie chowa okna', () async {
      final h = _Harness();
      await h.start();
      expect(h.window.isVisible, isTrue);
    });
  });

  test(
    'schowanie do zasobnika zamknięciem zgłasza się za każdym razem',
    () async {
      final h = _Harness(closeToTray: true);
      await h.start();
      h.window.requestClose();
      await pumpEventQueue();
      h.shell.showWindow();
      h.window.requestClose();
      await pumpEventQueue();
      expect(h.closedToTray, 2);

      final quitting = _Harness();
      await quitting.start();
      quitting.window.requestClose();
      await pumpEventQueue();
      expect(quitting.closedToTray, 0, reason: 'bez zasobnika nic nie chowa');
    },
  );

  group('zasobnik', () {
    test('menu: pokaż/ukryj, status, zakończ', () async {
      final h = _Harness();
      await h.start();
      expect(h.tray.labels, [
        _texts.trayHide,
        '—',
        '${_texts.trayStatus}…',
        '—',
        _texts.trayQuit,
      ]);
      expect(h.tray.action(_texts.statusOnline).checked, isTrue);
      expect(h.tray.action(_texts.statusBusy).checked, isFalse);
    });

    test('wybór statusu i odświeżenie zaznaczenia', () async {
      final h = _Harness();
      await h.start();
      h.tray.action(_texts.statusBusy).onSelected();
      expect(h.statuses, [UserPresence.busy]);
      h.presence.value = UserPresence.busy;
      expect(h.tray.action(_texts.statusBusy).checked, isTrue);
      expect(h.tray.action(_texts.statusOnline).checked, isFalse);
    });

    test('bez „niewidocznego”, gdy serwer go nie pozwala (NAP-17)', () async {
      final h = _Harness();
      await h.start();
      expect(h.tray.action(_texts.statusOffline), isNotNull);

      h.allowedStatuses.value = const [
        UserPresence.online,
        UserPresence.away,
        UserPresence.busy,
      ];

      expect(() => h.tray.action(_texts.statusOffline), throwsStateError);
      expect(h.tray.action(_texts.statusBusy), isNotNull);
    });

    test('okno pokazane przez system po starcie: menu ma „Ukryj”', () async {
      final h = _Harness();
      h.window.isVisible = false;
      await h.start();
      expect(h.tray.labels.first, _texts.trayShow);

      h.window
        ..isVisible = true
        ..emit(const ShellWindowFocused());

      expect(h.tray.labels.first, _texts.trayHide);
    });

    test('ukryj i pokaż z menu', () async {
      final h = _Harness();
      await h.start();
      h.tray.action(_texts.trayHide).onSelected();
      expect(h.window.isVisible, isFalse);
      h.tray.action(_texts.trayShow).onSelected();
      expect(h.window.isVisible, isTrue);
    });

    test('kliknięcie ikony: schowane okno wraca, aktywne się chowa', () async {
      final h = _Harness();
      await h.start();
      h.tray.onClick!();
      expect(h.window.isVisible, isFalse);
      h.tray.onClick!();
      expect(h.window.isVisible, isTrue);
      h.window.isFocused = false;
      h.tray.onClick!();
      expect(
        h.window.isVisible,
        isTrue,
        reason: 'okno pod innymi wychodzi na wierzch',
      );
      expect(h.window.isFocused, isTrue);
    });

    test('ikona i podpowiedź ze stanem nieprzeczytanych', () async {
      final h = _Harness();
      await h.start();
      expect(h.tray.lastTooltip, _texts.appName);
      h.unread.value = const UnreadSummary(count: 3, alert: true);
      await pumpEventQueue();
      expect(h.rendered.last, const UnreadSummary(count: 3, alert: true));
      expect(h.tray.lastIcon, [3]);
      expect(
        h.tray.lastTooltip,
        '${_texts.appName}: ${_texts.trayUnread('3')}',
      );
      h.unread.value = UnreadSummary.none;
      await pumpEventQueue();
      expect(h.tray.lastTooltip, _texts.appName);
    });
  });

  group('tytuł ikony (NAP-17)', () {
    test('macOS: liczba obok ikony, jak w kliencie Electron', () async {
      final h = _Harness(platform: TargetPlatform.macOS);
      await h.start();
      expect(h.tray.lastTitle, '');
      h.unread.value = const UnreadSummary(count: 3, alert: true);
      await pumpEventQueue();
      expect(h.tray.lastTitle, '3');
      h.unread.value = UnreadSummary.none;
      await pumpEventQueue();
      expect(h.tray.lastTitle, '');
    });

    test('inne systemy: bez tekstu obok ikony', () async {
      final h = _Harness();
      await h.start();
      h.unread.value = const UnreadSummary(count: 3, alert: true);
      await pumpEventQueue();
      expect(h.tray.lastTitle, isNull);
    });
  });

  test('najmniejszy rozmiar okna ustawiony przy starcie (NAP-17)', () async {
    final h = _Harness();
    await h.start();
    expect(h.window.minimumSize, const Size(360, 480));
  });

  group('zwrócenie uwagi', () {
    test('tylko gdy okno nie jest aktywne; fokus je kończy', () async {
      final h = _Harness();
      await h.start();
      await h.shell.drawAttention();
      expect(h.attention.requested, 0);
      h.window.isFocused = false;
      await h.shell.drawAttention();
      expect(h.attention.requested, 1);
      h.window.emit(const ShellWindowFocused());
      expect(h.attention.stopped, 1);
    });
  });

  group('WindowPlacement.fit', () {
    const screens = [Size(1920, 1080), Size(1280, 1024)];
    final rows = <(String, Rect, bool, Size)>[
      (
        'mieści się',
        const Rect.fromLTWH(100, 100, 800, 600),
        true,
        const Size(800, 600),
      ),
      (
        'na drugim ekranie',
        const Rect.fromLTWH(2000, 100, 800, 600),
        true,
        const Size(800, 600),
      ),
      (
        'za mały: minimum',
        const Rect.fromLTWH(100, 100, 100, 100),
        true,
        const Size(360, 480),
      ),
      (
        'za duży: największy ekran',
        const Rect.fromLTWH(0, 0, 5000, 3000),
        true,
        const Size(1920, 1080),
      ),
      (
        'w prawo poza ekrany',
        const Rect.fromLTWH(3190, 100, 800, 600),
        false,
        const Size(800, 600),
      ),
      (
        'w lewo poza ekrany',
        const Rect.fromLTWH(-900, 100, 800, 600),
        false,
        const Size(800, 600),
      ),
      (
        'pasek tytułu nad ekranem',
        const Rect.fromLTWH(100, -300, 800, 600),
        false,
        const Size(800, 600),
      ),
      (
        'pod ekranem',
        const Rect.fromLTWH(100, 1070, 800, 600),
        false,
        const Size(800, 600),
      ),
    ];
    for (final (name, rect, keeps, size) in rows) {
      test(name, () {
        final fitted = WindowPlacement(rect)
            .fit(screens, minimumSize: const Size(360, 480));
        expect(fitted.keepsPosition, keeps);
        expect(fitted.bounds.size, size);
        if (keeps) expect(fitted.bounds.topLeft, rect.topLeft);
      });
    }

    test('uszkodzony zapis', () {
      expect(WindowPlacement.fromJson({'x': 1}), isNull);
      expect(
        WindowPlacement.fromJson({'x': 0, 'y': 0, 'w': -5, 'h': 10}),
        isNull,
      );
      expect(WindowPlacement.fromJson('x'), isNull);
    });

    test('magazyn: zły tekst to brak zapisu', () async {
      SharedPreferences.setMockInitialValues({'okno.polozenie': '{zepsute'});
      final store = WindowPlacementStore(await SharedPreferences.getInstance());
      expect(store.read(), isNull);
    });
  });
}
