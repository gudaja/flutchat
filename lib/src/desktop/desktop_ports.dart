import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Zdarzenie okna istotne dla `DesktopShell`.
sealed class ShellWindowEvent {
  const ShellWindowEvent();
}

/// Zmieniło się położenie, rozmiar albo maksymalizacja.
final class ShellWindowChanged extends ShellWindowEvent {
  const ShellWindowChanged();
}

final class ShellWindowFocused extends ShellWindowEvent {
  const ShellWindowFocused();
}

/// Użytkownik chce zamknąć okno. [cancel] trzeba wywołać od razu, w obsłudze zdarzenia.
final class ShellWindowCloseRequested extends ShellWindowEvent {
  const ShellWindowCloseRequested(this.cancel);
  final VoidCallback cancel;
}

/// Główne okno aplikacji.
abstract interface class ShellWindow {
  /// Prostokąt okna w pikselach logicznych; null, gdy system go nie podaje.
  Rect? get bounds;
  set bounds(Rect? value);
  void center();

  /// Najmniejszy rozmiar, do jakiego użytkownik może zmniejszyć okno.
  set minimumSize(Size value);

  bool get isMaximized;

  /// Zminimalizowane do paska zadań. [bounds] i [isMaximized] nie mówią wtedy o oknie, jakie
  /// wróci (Windows podaje położenie -32000 i rozmiar samego paska tytułu).
  bool get isMinimized;
  void maximize();

  bool get isVisible;
  bool get isFocused;

  /// Pokazuje (także zminimalizowane) i daje fokus.
  void show();
  void hide();

  /// Zamyka okno naprawdę (kończy aplikację), z pominięciem [ShellWindowCloseRequested].
  void destroy();

  void addListener(void Function(ShellWindowEvent event) listener);
  void removeListener(void Function(ShellWindowEvent event) listener);
}

/// Pozycja menu ikony w zasobniku.
sealed class TrayMenuEntry {
  const TrayMenuEntry();
}

final class TrayMenuAction extends TrayMenuEntry {
  const TrayMenuAction(this.label, this.onSelected, {this.checked});

  final String label;
  final VoidCallback onSelected;

  /// Null: zwykła pozycja; prawda/fałsz: pozycja do wyboru (radio) w grupie podmenu.
  final bool? checked;
}

final class TrayMenuSubmenu extends TrayMenuEntry {
  const TrayMenuSubmenu(this.label, this.entries);
  final String label;
  final List<TrayMenuEntry> entries;
}

final class TrayMenuSeparator extends TrayMenuEntry {
  const TrayMenuSeparator();
}

/// Ikona w zasobniku.
abstract interface class ShellTray {
  /// Tworzy ikonę; fałsz, gdy system jej nie przyjął.
  bool create({required VoidCallback onClick});

  set icon(Uint8List png);
  set tooltip(String value);

  /// Tekst obok ikony (pasek menu macOS); pusty: bez tekstu.
  set title(String value);
  set menu(List<TrayMenuEntry> entries);

  void dispose();
}

/// Zwrócenie uwagi i licznik na ikonie (pasek zadań, dok).
abstract interface class ShellAttention {
  Future<void> requestAttention();
  Future<void> stopAttention();
}

/// Rozmiary ekranów w pikselach logicznych (do sprawdzenia zapamiętanego położenia okna).
List<Size> logicalScreenSizes() => [
  for (final display in PlatformDispatcher.instance.displays)
    if (display.devicePixelRatio > 0) display.size / display.devicePixelRatio,
];

/// Czy ta platforma ma okno i zasobnik (`DesktopShell`).
bool get desktopShellSupported =>
    !kIsWeb &&
    switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.windows ||
      TargetPlatform.macOS => true,
      _ => false,
    };
