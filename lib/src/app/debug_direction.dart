import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Ukryty przełącznik kierunku interfejsu, tylko w trybie debug (I18N-03).
///
/// Aplikacja nie ma tłumaczeń na języki pisane od prawej do lewej, więc
/// układ RTL sprawdza się tak:
/// - Ctrl+Alt+Shift+R w działającej aplikacji przełącza kierunek;
/// - `--dart-define=FLUTCHAT_DEBUG_RTL=true` uruchamia ją od razu w RTL.
///
/// W wersji release ([kDebugMode] fałszywe) przełącznik nic nie robi.
final debugTextDirection = ValueNotifier<TextDirection?>(
  kDebugMode && const bool.fromEnvironment('FLUTCHAT_DEBUG_RTL')
      ? TextDirection.rtl
      : null,
);

/// Nakłada [debugTextDirection] na całą aplikację i obsługuje skrót.
class DebugDirection extends StatefulWidget {
  const DebugDirection({required this.child, super.key});

  final Widget child;

  @override
  State<DebugDirection> createState() => _DebugDirectionState();
}

class _DebugDirectionState extends State<DebugDirection> {
  @override
  void initState() {
    super.initState();
    if (kDebugMode) HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    if (kDebugMode) HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyR ||
        !keyboard.isControlPressed ||
        !keyboard.isAltPressed ||
        !keyboard.isShiftPressed) {
      return false;
    }
    final current = debugTextDirection.value ?? Directionality.of(context);
    debugTextDirection.value = current == TextDirection.rtl
        ? TextDirection.ltr
        : TextDirection.rtl;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return widget.child;
    return ValueListenableBuilder(
      valueListenable: debugTextDirection,
      builder: (context, direction, child) => direction == null
          ? child!
          : Directionality(textDirection: direction, child: child!),
      child: widget.child,
    );
  }
}
