// Strona przeglądarki: przycisk ikony, badge, status, tag, dymek, separator
// i awatar w bieżącym motywie, profilu i skali.
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony przykładu w jednym miejscu.
const _iconSearch = Icons.search;
const _iconThreads = Icons.forum_outlined;
const _iconMore = Icons.more_vert;

/// Komponenty podstawowe, każdy z wariantami i stanami.
class PodstawyStrona extends StatelessWidget {
  const PodstawyStrona({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Part(title: 'RcIconButton', child: _IconButtons()),
      _Part(
        title: 'RcIconButton (RcNavScope)',
        child: RcNavScope(child: _NavBar()),
      ),
      _Part(title: 'RcBadge', child: _Badges()),
      _Part(title: 'RcStatusBullet', child: _Bullets()),
      _Part(title: 'RcTag', child: _Tags()),
      _Part(title: 'RcBubble + RcDivider', child: _DayDivider()),
      _Part(title: 'RcAvatar', child: _Avatars()),
    ],
  );
}

class _Part extends StatelessWidget {
  const _Part({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: m.spacing(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.h4.copyWith(color: c.fontTitlesLabels)),
          SizedBox(height: m.spacing(8)),
          child,
        ],
      ),
    );
  }
}

/// Odstępy między elementami jednego rzędu.
class _Row extends StatelessWidget {
  const _Row({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Wrap(
      spacing: m.spacing(12),
      runSpacing: m.spacing(8),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}

class _IconButtons extends StatefulWidget {
  const _IconButtons();

  @override
  State<_IconButtons> createState() => _IconButtonsState();
}

class _IconButtonsState extends State<_IconButtons> {
  bool _panel = false;
  int _taps = 0;

  @override
  Widget build(BuildContext context) => _Row(
    children: [
      RcIconButton(
        icon: _iconSearch,
        semanticLabel: 'search',
        onPressed: () => setState(() => _taps++),
      ),
      RcIconButton(
        icon: _iconThreads,
        semanticLabel: 'threads',
        active: _panel,
        onPressed: () => setState(() => _panel = !_panel),
        badge: RcBadge(label: '$_taps', variant: RcBadgeVariant.danger),
      ),
      RcIconButton(
        icon: _iconThreads,
        semanticLabel: 'threads',
        onPressed: () {},
        badge: const RcBadge.small(variant: RcBadgeVariant.primary),
      ),
      RcIconButton(
        icon: _iconMore,
        semanticLabel: 'more',
        size: RcIconButtonSize.small,
        onPressed: () {},
      ),
      const RcIconButton(
        icon: _iconSearch,
        semanticLabel: 'disabled',
        onPressed: null,
      ),
    ],
  );
}

class _NavBar extends StatelessWidget {
  const _NavBar();

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return ColoredBox(
      color: c.surfaceSidebar,
      child: Padding(
        padding: m.topBarPadding,
        child: _Row(
          children: [
            RcAvatar(
              name: 'alice',
              size: m.roomAvatarMedium,
              presence: RcPresence.online,
            ),
            RcIconButton(
              icon: _iconSearch,
              semanticLabel: 'search',
              onPressed: () {},
            ),
            RcIconButton(
              icon: _iconThreads,
              semanticLabel: 'threads',
              onPressed: () {},
              badge: const RcBadge(label: '3', variant: RcBadgeVariant.danger),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badges extends StatelessWidget {
  const _Badges();

  @override
  Widget build(BuildContext context) => _Row(
    children: [
      for (final v in RcBadgeVariant.values) ...[
        RcBadge(label: '7', variant: v),
        RcBadge(label: '99+', variant: v),
        RcBadge.small(variant: v),
      ],
    ],
  );
}

class _Bullets extends StatelessWidget {
  const _Bullets();

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final m = RcMetrics.of(context);
    return _Row(
      children: [
        for (final s in RcPresence.values)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              RcStatusBullet(status: s),
              SizedBox(width: m.spacing(4)),
              RcStatusBullet(status: s, small: true),
              SizedBox(width: m.spacing(4)),
              Text(s.name, style: t.c1.copyWith(color: c.fontSecondaryInfo)),
            ],
          ),
      ],
    );
  }
}

class _Tags extends StatelessWidget {
  const _Tags();

  @override
  Widget build(BuildContext context) => _Row(
    children: [
      for (final v in RcTagVariant.values) RcTag(label: v.name, variant: v),
      RcTag(label: 'onPressed', onPressed: () {}),
    ],
  );
}

class _DayDivider extends StatelessWidget {
  const _DayDivider();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return SizedBox(
      height: m.dayDividerHeight,
      child: Row(
        children: [
          const Expanded(child: RcDivider()),
          SizedBox(width: m.spacing(8)),
          Flexible(
            child: RcBubble(label: 'December 22nd, 2026', onPressed: () {}),
          ),
          SizedBox(width: m.spacing(8)),
          const Expanded(child: RcDivider()),
        ],
      ),
    );
  }
}

class _Avatars extends StatelessWidget {
  const _Avatars();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Row(
          children: [
            for (final size in [16.0, 20.0, 28.0, 36.0, 48.0])
              RcAvatar(name: 'alice', size: m.spacing(size)),
          ],
        ),
        SizedBox(height: m.spacing(8)),
        _Row(
          children: [
            for (final name in ['bob', 'carol', 'dave', 'ivan', 'liam'])
              RcAvatar(name: name, size: m.memberAvatar),
            RcAvatar(name: '👨‍👩‍👧 family', size: m.memberAvatar),
            for (final kind in RcAvatarKind.values)
              RcAvatar(name: '#', size: m.memberAvatar, kind: kind),
          ],
        ),
        SizedBox(height: m.spacing(8)),
        _Row(
          children: [
            for (final p in RcPresence.values)
              RcAvatar(name: p.name, size: m.messageAvatar, presence: p),
          ],
        ),
      ],
    );
  }
}
