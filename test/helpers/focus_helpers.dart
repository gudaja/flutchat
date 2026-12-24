import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Tekst przycisku [RcButton] z fokusem (np. domyślny przycisk okna); null, gdy fokus
/// nie jest na takim przycisku.
String? focusedButtonText() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return null;
  final button = context.widget is RcButton
      ? context.widget as RcButton
      : context.findAncestorWidgetOfExactType<RcButton>();
  return switch (button?.child) {
    final Text text => text.data,
    _ => null,
  };
}
