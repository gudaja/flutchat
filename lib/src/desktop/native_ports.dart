import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutchat/src/desktop/desktop_channel.dart';
import 'package:flutchat/src/desktop/desktop_ports.dart';
import 'package:flutter/foundation.dart';
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart' as wm;
import 'package:windows_taskbar/windows_taskbar.dart';

/// [ShellWindow] na `window_manager` (natywne API nativeapi). Null, gdy okna nie ma.
class NativeShellWindow implements ShellWindow {
  NativeShellWindow._(this._window) {
    _listenerId = _window.addListener(_onEvent);
  }

  static NativeShellWindow? current() {
    try {
      final window = wm.WindowManager.instance.getCurrent();
      return window == null ? null : NativeShellWindow._(window);
    } on Object catch (error) {
      debugPrint('Okno: brak natywnego okna (${error.runtimeType})');
      return null;
    }
  }

  final wm.Window _window;
  late final wm.ListenerId _listenerId;
  final _listeners = <void Function(ShellWindowEvent)>[];

  void _onEvent(wm.WindowEvent event) {
    final shellEvent = switch (event) {
      wm.WindowMovedEvent() ||
      wm.WindowResizedEvent() ||
      wm.WindowMaximizedEvent() ||
      wm.WindowRestoredEvent() => const ShellWindowChanged(),
      wm.WindowFocusedEvent() => const ShellWindowFocused(),
      wm.WindowCloseRequestedEvent(:final request) => ShellWindowCloseRequested(
        request.cancel,
      ),
      _ => null,
    };
    if (shellEvent == null) return;
    for (final listener in List.of(_listeners)) {
      listener(shellEvent);
    }
  }

  @override
  Rect? get bounds {
    final rect = _window.bounds.toRect();
    return rect.isEmpty ? null : rect;
  }

  @override
  set bounds(Rect? value) {
    if (value != null) _window.bounds = value.toNative();
  }

  @override
  void center() => _window.center();

  @override
  set minimumSize(Size value) => _window.minimumSize = value.toNative();

  @override
  bool get isMaximized => _window.isMaximized;

  @override
  bool get isMinimized => _window.isMinimized;

  @override
  void maximize() => _window.maximize();

  @override
  bool get isVisible => _window.isVisible;

  @override
  bool get isFocused => _window.isFocused;

  @override
  void show() {
    if (_window.isMinimized) _window.restore();
    _window
      ..show()
      ..focus();
  }

  @override
  void hide() => _window.hide();

  @override
  void destroy() {
    // Bez słuchacza prośba o zamknięcie nie wraca do [DesktopShell].
    _window.removeListener(_listenerId);
    _window.close();
  }

  @override
  void addListener(void Function(ShellWindowEvent event) listener) =>
      _listeners.add(listener);

  @override
  void removeListener(void Function(ShellWindowEvent event) listener) =>
      _listeners.remove(listener);
}

/// [ShellTray] na `tray_manager` (StatusNotifierItem na Linuksie, pasek menu macOS,
/// obszar powiadomień Windows).
class NativeShellTray implements ShellTray {
  NativeShellTray(this._channel, {TargetPlatform? platform})
    : _platform = platform ?? defaultTargetPlatform;

  final DesktopChannel _channel;
  final TargetPlatform _platform;
  tray.TrayIcon? _icon;
  tray.Menu? _menu;

  /// Windows: menu otwiera runner (`windows/runner/desktop_channel.cpp`), bo menu z
  /// `nativeapi` znika od razu, gdy okno aplikacji jest aktywne.
  TrayPopup? _popup;

  @override
  bool create({required VoidCallback onClick}) {
    try {
      if (!tray.TrayManager.instance.isSupported()) return false;
      final icon = _icon = tray.TrayIcon.create();
      if (icon == null) return false;
      final popup = _popup = _platform == TargetPlatform.windows
          ? TrayPopup(_channel)
          : null;
      icon
        ..setContextMenuTrigger(
          popup == null
              ? tray.ContextMenuTrigger.rightClicked
              : tray.ContextMenuTrigger.none,
        )
        ..addListener((event) {
          if (event is tray.TrayIconRightClickedEvent) {
            if (popup != null) unawaited(popup.show());
            return;
          }
          // Na GNOME (AppIndicator) każde `Activate` przychodzi jako podwójne kliknięcie,
          // a gdzie indziej drugie kliknięcie w czasie podwójnego też; oba przełączają okno.
          if (event
              case tray.TrayIconClickedEvent() ||
                  tray.TrayIconDoubleClickedEvent()) {
            onClick();
          }
        });
      return icon.setVisible(true);
    } on Object catch (error) {
      debugPrint('Zasobnik: ${error.runtimeType}');
      return false;
    }
  }

  @override
  set icon(Uint8List png) =>
      _icon?.icon = tray.Image.fromBase64(base64Encode(png));

  @override
  set tooltip(String value) => _icon?.setTooltip(value);

  @override
  set title(String value) => _icon?.setTitle(value.isEmpty ? null : value);

  @override
  set menu(List<TrayMenuEntry> entries) {
    if (_popup case final popup?) {
      popup.entries = entries;
      return;
    }
    final menu = _build(entries);
    _icon?.setContextMenu(menu);
    _menu?.dispose();
    _menu = menu;
  }

  static tray.Menu? _build(List<TrayMenuEntry> entries) {
    final menu = tray.Menu.create();
    if (menu == null) return null;
    var group = 0;
    for (final entry in entries) {
      switch (entry) {
        case TrayMenuSeparator():
          menu.addSeparator();
        case TrayMenuAction(:final label, :final onSelected, :final checked):
          final item = tray.MenuItem.createWithLabelAndType(
            label,
            checked == null
                ? tray.MenuItemType.normal
                : tray.MenuItemType.radio,
          );
          if (item == null) continue;
          if (checked != null) {
            item
              ..radioGroup = group
              ..state = checked
                  ? tray.MenuItemState.checked
                  : tray.MenuItemState.unchecked;
          }
          item.addListener((event) {
            if (event is tray.MenuItemClickedEvent) onSelected();
          });
          menu.addItem(item);
        case TrayMenuSubmenu(:final label, entries: final children):
          final item = tray.MenuItem.createWithLabelAndType(
            label,
            tray.MenuItemType.submenu,
          );
          if (item == null) continue;
          group++;
          item.submenu = _build(children);
          menu.addItem(item);
      }
    }
    return menu;
  }

  @override
  void dispose() {
    _icon?.setVisible(false);
    _icon?.dispose();
    _menu?.dispose();
    _icon = null;
    _menu = null;
    _popup = null;
  }
}

/// Menu ikony w Windows, pokazywane przez runner ([DesktopChannel.showTrayMenu]).
class TrayPopup {
  TrayPopup(this._channel);

  final DesktopChannel _channel;
  List<TrayMenuEntry> entries = const [];

  /// Pokazuje menu i wykonuje wybraną pozycję. Zmiana [entries] w tym czasie dotyczy dopiero
  /// następnego otwarcia.
  Future<void> show() async {
    if (entries.isEmpty) return;
    final actions = <VoidCallback>[];
    final id = await _channel.showTrayMenu(_encode(entries, actions));
    if (id != null && id > 0 && id <= actions.length) actions[id - 1]();
  }

  static List<Map<String, Object>> _encode(
    List<TrayMenuEntry> entries,
    List<VoidCallback> actions,
  ) => [
    for (final entry in entries)
      switch (entry) {
        TrayMenuSeparator() => const {},
        TrayMenuAction(:final label, :final onSelected, :final checked) => {
          'label': label,
          'id': (actions..add(onSelected)).length,
          'checked': ?checked,
        },
        TrayMenuSubmenu(:final label, entries: final children) => {
          'label': label,
          'entries': _encode(children, actions),
        },
      },
  ];
}

/// Zwrócenie uwagi: Windows miga przyciskiem na pasku zadań, Linux ustawia wyróżnienie okna,
/// macOS podskakuje ikoną w doku.
class NativeShellAttention implements ShellAttention {
  NativeShellAttention(this._channel, {TargetPlatform? platform})
    : _platform = platform ?? defaultTargetPlatform;

  final DesktopChannel _channel;
  final TargetPlatform _platform;

  @override
  Future<void> requestAttention() async {
    if (_platform == TargetPlatform.windows) {
      await WindowsTaskbar.setFlashTaskbarAppIcon();
    } else {
      await _channel.requestAttention();
    }
  }

  @override
  Future<void> stopAttention() async {
    if (_platform == TargetPlatform.windows) {
      await WindowsTaskbar.resetFlashTaskbarAppIcon();
    }
  }
}
