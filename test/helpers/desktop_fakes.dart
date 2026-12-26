import 'dart:typed_data';
import 'dart:ui';

import 'package:flutchat/src/desktop/desktop_ports.dart';

/// Atrapa okna: pamięta stan i pozwala udawać zdarzenia systemu.
class FakeShellWindow implements ShellWindow {
  FakeShellWindow({this.bounds = const Rect.fromLTWH(10, 10, 800, 600)});

  @override
  Rect? bounds;
  @override
  bool isMaximized = false;
  @override
  bool isMinimized = false;
  @override
  bool isVisible = true;
  @override
  bool isFocused = true;
  bool destroyed = false;
  int centered = 0;
  @override
  Size minimumSize = Size.zero;
  final _listeners = <void Function(ShellWindowEvent)>[];

  @override
  void center() => centered++;

  @override
  void maximize() => isMaximized = true;

  /// Jak GTK: [show] pokazuje okno dopiero później (test ustawia [isVisible] sam).
  bool deferShow = false;

  @override
  void show() {
    if (deferShow) return;
    isVisible = true;
    isFocused = true;
  }

  @override
  void hide() {
    isVisible = false;
    isFocused = false;
  }

  @override
  void destroy() => destroyed = true;

  @override
  void addListener(void Function(ShellWindowEvent event) listener) =>
      _listeners.add(listener);

  @override
  void removeListener(void Function(ShellWindowEvent event) listener) =>
      _listeners.remove(listener);

  int get listenerCount => _listeners.length;

  void emit(ShellWindowEvent event) {
    for (final l in List.of(_listeners)) {
      l(event);
    }
  }

  /// Użytkownik zamyka okno; prawda, gdy zamknięcie anulowano.
  bool requestClose() {
    var cancelled = false;
    emit(ShellWindowCloseRequested(() => cancelled = true));
    if (!cancelled) destroyed = true;
    return cancelled;
  }
}

/// Atrapa ikony w zasobniku.
class FakeShellTray implements ShellTray {
  FakeShellTray({this.accepts = true});

  final bool accepts;
  VoidCallback? onClick;
  Uint8List? lastIcon;
  int icons = 0;
  String? lastTooltip;
  String? lastTitle;
  List<TrayMenuEntry> lastMenu = const [];
  bool disposed = false;

  @override
  bool create({required VoidCallback onClick}) {
    this.onClick = onClick;
    return accepts;
  }

  @override
  set icon(Uint8List png) {
    lastIcon = png;
    icons++;
  }

  @override
  set tooltip(String value) => lastTooltip = value;

  @override
  set title(String value) => lastTitle = value;

  @override
  set menu(List<TrayMenuEntry> entries) => lastMenu = entries;

  @override
  void dispose() => disposed = true;

  /// Pozycja menu (także w podmenu) o etykiecie [label].
  TrayMenuAction action(String label) {
    TrayMenuAction? find(List<TrayMenuEntry> entries) {
      for (final e in entries) {
        if (e is TrayMenuAction && e.label == label) return e;
        if (e is TrayMenuSubmenu) {
          final found = find(e.entries);
          if (found != null) return found;
        }
      }
      return null;
    }

    return find(lastMenu) ?? (throw StateError('brak pozycji $label'));
  }

  List<String> get labels => [
    for (final e in lastMenu)
      switch (e) {
        TrayMenuAction(:final label) => label,
        TrayMenuSubmenu(:final label) => '$label…',
        TrayMenuSeparator() => '—',
      },
  ];
}

class FakeShellAttention implements ShellAttention {
  int requested = 0;
  int stopped = 0;

  @override
  Future<void> requestAttention() async => requested++;

  @override
  Future<void> stopAttention() async => stopped++;
}
