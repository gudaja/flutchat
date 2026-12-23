import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_tag.dart';

/// Rola autora w nagłówku wiadomości (np. „Owner”): [RcTag] w wariancie
/// domyślnym (wzorzec `wiadomosc-tag-roli`).
class RcRoleTag extends StatelessWidget {
  const RcRoleTag({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) => RcTag(label: label);
}
