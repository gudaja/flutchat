import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/dwg_thumbnail.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Największy plik DWG w podglądzie (czytamy tylko nagłówek i miniaturę, ale pobieramy całość).
const maxDwgPreviewBytes = kIsWeb ? 16 << 20 : 64 << 20;

/// DWG (MED-20): formatu nie czytamy (jedyny wolny czytnik jest na GPL), tylko miniaturę
/// zapisaną w pliku, wersję i wyjaśnienie.
final class DwgPreviewFormat extends PreviewFormat {
  const DwgPreviewFormat();

  @override
  bool matches(String extension, String? mimeType) =>
      extension == 'dwg' ||
      (extension.isEmpty &&
          const {
            'image/vnd.dwg',
            'image/x-dwg',
            'application/acad',
            'application/x-acad',
            'application/dwg',
            'application/x-dwg',
          }.contains(mimeType));

  @override
  int get maxBytes => maxDwgPreviewBytes;

  @override
  bool accepts(Uint8List bytes) => dwgVersion(bytes) != null;

  @override
  Widget build(BuildContext context, PreviewContent content) =>
      DwgPreview(bytes: content.bytes, fileName: content.fileName);
}

class DwgPreview extends StatefulWidget {
  const DwgPreview({required this.bytes, required this.fileName, super.key});

  final Uint8List bytes;
  final String fileName;

  @override
  State<DwgPreview> createState() => _DwgPreviewState();
}

class _DwgPreviewState extends State<DwgPreview> {
  late final DwgThumbnail _thumbnail = readDwgThumbnail(widget.bytes);

  /// Obraz z pliku okazał się nieczytelny dla dekodera.
  bool _broken = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final thumbnail = _thumbnail;
    final version = thumbnail.version ?? '';
    final name = acadVersionName(version);
    final image = thumbnail.image;
    final kind = _broken ? DwgThumbnailKind.damaged : thumbnail.kind;
    final message = switch (kind) {
      DwgThumbnailKind.image => l10n.dwgThumbnailOnly,
      DwgThumbnailKind.none => l10n.dwgNoThumbnail,
      DwgThumbnailKind.wmfOnly => l10n.dwgWmfOnly,
      DwgThumbnailKind.damaged => l10n.dwgDamaged,
      DwgThumbnailKind.unsupportedVersion => l10n.dwgOldVersion,
    };
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(m.spacing(24)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: m.spacing(560)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(16),
            children: [
              if (image != null && kind == DwgThumbnailKind.image)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: c.strokeLight,
                      width: m.borderDefault,
                    ),
                  ),
                  child: Image.memory(
                    image,
                    semanticLabel: l10n.dwgThumbnailLabel(widget.fileName),
                    fit: BoxFit.contain,
                    // Miniatury są małe (zwykle 180 pikseli): powiększone bez rozmycia.
                    filterQuality: FilterQuality.none,
                    width: m.spacing(360),
                    gaplessPlayback: true,
                    errorBuilder: (context, error, stack) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && !_broken) setState(() => _broken = true);
                      });
                      return const SizedBox.shrink();
                    },
                  ),
                ),
              Semantics(
                container: true,
                liveRegion: true,
                child: Column(
                  spacing: m.spacing(8),
                  children: [
                    Text(
                      name == null
                          ? l10n.dwgVersionUnknown(version)
                          : l10n.dwgVersion(name, version),
                      textAlign: TextAlign.center,
                      style: t.p2b.copyWith(color: c.fontTitlesLabels),
                    ),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: t.p2.copyWith(color: c.fontDefault),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
