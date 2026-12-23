// Przeglądarka komponentów rc_ui z przełącznikiem motywu, profilu i skali.
//
// Uruchomienie z katalogu głównego repo (aplikacja główna dostarcza platformy):
//   flutter run -d linux -t packages/rc_ui/example/lib/main.dart
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'composer_demo.dart';
import 'message_demo.dart';
import 'message_tile_demo.dart';
import 'podstawy_strona.dart';
import 'pola_menu_demo.dart';

void main() => runApp(const RcGalleryApp());

/// Aplikacja przeglądarki. Ustawienia motywu są tylko tutaj: komponenty
/// niżej nie wiedzą, który motyw jest aktywny.
class RcGalleryApp extends StatefulWidget {
  const RcGalleryApp({super.key});

  @override
  State<RcGalleryApp> createState() => _RcGalleryAppState();
}

class _RcGalleryAppState extends State<RcGalleryApp> {
  String _themeId = 'light';
  RcInputProfile _profile = RcInputProfile.desktop;
  double _scale = 1;

  RcThemeBundle get _bundle => RcThemes.byId(
    _themeId,
    metrics: RcMetrics.forProfile(_profile).scaled(_scale),
  )!;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'rc_ui',
    debugShowCheckedModeBanner: false,
    theme: buildThemeData(_bundle),
    home: _GalleryPage(
      settings: _Settings(
        themeId: _themeId,
        profile: _profile,
        scale: _scale,
        onTheme: (id) => setState(() => _themeId = id),
        onProfile: (p) => setState(() => _profile = p),
        onScale: (s) => setState(() => _scale = s),
      ),
    ),
  );
}

final class _Settings {
  const _Settings({
    required this.themeId,
    required this.profile,
    required this.scale,
    required this.onTheme,
    required this.onProfile,
    required this.onScale,
  });

  final String themeId;
  final RcInputProfile profile;
  final double scale;
  final ValueChanged<String> onTheme;
  final ValueChanged<RcInputProfile> onProfile;
  final ValueChanged<double> onScale;
}

class _GalleryPage extends StatelessWidget {
  const _GalleryPage({required this.settings});

  final _Settings settings;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RcNavScope(child: _TopBar(settings: settings)),
          Expanded(
            child: ListView(
              padding: EdgeInsets.all(m.spacing(24)),
              children: const [
                _Section(title: 'RcButton', child: _ButtonsDemo()),
                _Section(title: 'Paleta', child: _PaletteDemo()),
                _Section(title: 'Podstawy', child: PodstawyStrona()),
                _Section(title: 'Pola i menu', child: PolaMenuDemo()),
                _Section(title: 'RcMessageBody', child: MessageDemo()),
                _Section(title: 'RcMessageTile', child: MessageTileDemo()),
                _Section(title: 'RcComposer', child: ComposerDemo()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pasek ustawień w palecie nawigacji (RcNavScope), jak navbar aplikacji.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.settings});

  final _Settings settings;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);

    Widget choice(
      String label, {
      required bool selected,
      required VoidCallback onTap,
    }) => RcButton(
      onPressed: onTap,
      size: RcButtonSize.small,
      variant: selected ? RcButtonVariant.primary : RcButtonVariant.secondary,
      child: Text(label),
    );

    return ColoredBox(
      color: c.surfaceSidebar,
      child: Padding(
        padding: m.topBarPadding,
        child: Wrap(
          spacing: m.spacing(4),
          runSpacing: m.spacing(4),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('rc_ui', style: t.h4.copyWith(color: c.fontTitlesLabels)),
            SizedBox(width: m.spacing(16)),
            for (final id in [...RcThemes.ids, 'canary'])
              choice(
                id,
                selected: settings.themeId == id,
                onTap: () => settings.onTheme(id),
              ),
            SizedBox(width: m.spacing(16)),
            for (final p in RcInputProfile.values)
              choice(
                p.name,
                selected: settings.profile == p,
                onTap: () => settings.onProfile(p),
              ),
            SizedBox(width: m.spacing(16)),
            for (final s in const [1.0, 1.25, 1.5])
              choice(
                '×$s',
                selected: settings.scale == s,
                onTap: () => settings.onScale(s),
              ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: m.spacing(32)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.h3.copyWith(color: c.fontTitlesLabels)),
          SizedBox(height: m.spacing(12)),
          child,
        ],
      ),
    );
  }
}

class _ButtonsDemo extends StatelessWidget {
  const _ButtonsDemo();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final size in RcButtonSize.values)
          Padding(
            padding: EdgeInsets.only(bottom: m.spacing(12)),
            child: Wrap(
              spacing: m.spacing(8),
              runSpacing: m.spacing(8),
              children: [
                for (final v in RcButtonVariant.values)
                  RcButton(
                    onPressed: () {},
                    variant: v,
                    size: size,
                    child: Text(v.name),
                  ),
                RcButton(
                  onPressed: null,
                  size: size,
                  child: const Text('disabled'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PaletteDemo extends StatelessWidget {
  const _PaletteDemo();

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final swatches = {
      'surfaceRoom': c.surfaceRoom,
      'surfaceLight': c.surfaceLight,
      'surfaceTint': c.surfaceTint,
      'surfaceNeutral': c.surfaceNeutral,
      'surfaceHover': c.surfaceHover,
      'surfaceSelected': c.surfaceSelected,
      'strokeLight': c.strokeLight,
      'strokeHighlight': c.strokeHighlight,
      'fontDefault': c.fontDefault,
      'fontInfo': c.fontInfo,
      'fontDanger': c.fontDanger,
      'badgeLevel4': c.badgeLevel4,
    };
    return Wrap(
      spacing: m.spacing(8),
      runSpacing: m.spacing(8),
      children: [
        for (final MapEntry(key: name, value: color) in swatches.entries)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(m.radiusMedium),
                  border: Border.all(
                    color: c.strokeExtraLight,
                    width: m.borderDefault,
                  ),
                ),
                child: SizedBox(width: m.spacing(96), height: m.spacing(40)),
              ),
              SizedBox(height: m.spacing(4)),
              Text(name, style: t.c1.copyWith(color: c.fontSecondaryInfo)),
            ],
          ),
      ],
    );
  }
}
