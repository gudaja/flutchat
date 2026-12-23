import 'package:flutchat/src/app/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const expanded = RcIcons.chevronDown;
  static const collapsed = RcDirectionalIcons.chevronLeft;
}

/// Załącznik albo podgląd z wierszem tytułu i przyciskiem zwijania (`MessageCollapsible`
/// oryginału). Zwinięty pokazuje sam wiersz tytułu.
class ContentCollapsible extends StatefulWidget {
  const ContentCollapsible({
    required this.title,
    required this.child,
    this.details,
    this.trailing = const [],
    this.initiallyCollapsed = false,
    super.key,
  });

  final String title;

  /// Drobny tekst za tytułem (np. rozmiar pliku).
  final String? details;

  /// Przyciski przed przyciskiem zwijania (np. pobranie).
  final List<Widget> trailing;
  final bool initiallyCollapsed;
  final Widget child;

  @override
  State<ContentCollapsible> createState() => _ContentCollapsibleState();
}

class _ContentCollapsibleState extends State<ContentCollapsible> {
  late bool _collapsed = widget.initiallyCollapsed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final style = t.c1.copyWith(color: c.fontSecondaryInfo);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (widget.details case final details?) ...[
              SizedBox(width: m.spacing(4)),
              Text(details, maxLines: 1, style: style),
            ],
            SizedBox(width: m.spacing(4)),
            ...widget.trailing,
            RcIconButton(
              icon: _collapsed ? _Icons.collapsed : _Icons.expanded,
              semanticLabel: _collapsed
                  ? l10n.contentExpand
                  : l10n.contentCollapse,
              size: RcIconButtonSize.small,
              onPressed: () => setState(() => _collapsed = !_collapsed),
            ),
          ],
        ),
        if (!_collapsed) ...[SizedBox(height: m.spacing(4)), widget.child],
      ],
    );
  }
}
