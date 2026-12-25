import 'package:cad_drawing_reader/cad_drawing_reader.dart'
    show
        DwgEncryptedException,
        DwgFormatException,
        DwgLimitException,
        DwgUnsupportedVersionException;
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/drawing/drawing_builder.dart';
import 'package:flutchat/src/preview/drawing/drawing_model.dart';
import 'package:flutchat/src/preview/drawing/drawing_preview.dart';
import 'package:flutchat/src/preview/drawing/dwg_adapter.dart';
import 'package:flutchat/src/preview/drawing/dwg_thumbnail.dart';
import 'package:flutchat/src/preview/drawing/dxf_reader.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Największy plik DWG w podglądzie: na web odczyt idzie w wątku interfejsu (w kawałkach).
const maxDwgPreviewBytes = kIsWeb ? 16 << 20 : 64 << 20;

/// DWG (MED-20, MED-23): rysunek czyta biblioteka cad_drawing_reader (czysty Dart, MIT,
/// formaty AutoCAD 2000–2018), a rysuje ten sam rysownik co DXF. Pliku, którego nie da
/// się odczytać (starsza wersja, hasło, uszkodzenie, limit), dotyczy ekran z miniaturą
/// zapisaną w pliku i powodem.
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

/// Limit danych po rozpakowaniu dla tego urządzenia ([DwgReadLimits]).
int get dwgReadLimit {
  if (kIsWeb) return DwgReadLimits.web;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => DwgReadLimits.phone,
    _ => DwgReadLimits.desktop,
  };
}

/// Rysunek z pliku DWG: w osobnym wątku, na web w kawałkach z przerwaniem.
final class DwgDrawingSource extends DrawingSource {
  const DwgDrawingSource(this.bytes, {this.maxDecompressedBytes});

  final Uint8List bytes;

  /// Limit danych po rozpakowaniu; null: [dwgReadLimit] tego urządzenia.
  final int? maxDecompressedBytes;

  @override
  Future<Drawing> load(DrawingPacer pacer) {
    final limit = maxDecompressedBytes ?? dwgReadLimit;
    if (kIsWeb) {
      return buildDwgDrawing(
        bytes,
        limits: DrawingLimits.web,
        maxDecompressedBytes: limit,
        pacer: pacer,
      );
    }
    return DrawingWork.run(_loadDwg, (bytes, limit));
  }
}

Future<Drawing> _loadDwg((Uint8List, int) job) =>
    buildDwgDrawing(job.$1, maxDecompressedBytes: job.$2);

/// Dlaczego rysunku DWG nie da się pokazać.
enum DwgFailure {
  /// Format sprzed AutoCAD 2000 albo nowszy niż znane.
  unsupportedVersion,

  /// Rysunek chroniony hasłem.
  encrypted,

  /// Ponad limit danych po rozpakowaniu.
  tooLarge,

  /// Plik uszkodzony albo o budowie, której biblioteka nie zna.
  damaged,

  /// Inny błąd (np. brak pamięci).
  failed;

  static DwgFailure of(Object error) => switch (error) {
    DwgUnsupportedVersionException() => unsupportedVersion,
    DwgEncryptedException() => encrypted,
    DwgLimitException() => tooLarge,
    DwgFormatException() => damaged,
    _ => failed,
  };
}

/// Podgląd DWG: pełny rysunek, a gdy się nie da, miniatura z powodem.
class DwgPreview extends StatelessWidget {
  const DwgPreview({
    required this.bytes,
    required this.fileName,
    this.source,
    super.key,
  });

  final Uint8List bytes;
  final String fileName;

  /// Skąd rysunek; null: [DwgDrawingSource] z [bytes].
  final DrawingSource? source;

  @override
  Widget build(BuildContext context) => DrawingPreview(
    source: source ?? DwgDrawingSource(bytes),
    fileName: fileName,
    fallback: (context, error) {
      final failure = DwgFailure.of(error);
      if (failure == DwgFailure.failed) {
        debugPrint('Rysunek DWG: ${error.runtimeType}');
      }
      return DwgThumbnailPreview(
        bytes: bytes,
        fileName: fileName,
        failure: failure,
      );
    },
  );
}

/// Miniatura zapisana w pliku DWG z wersją i powodem, dla którego nie ma pełnego rysunku.
class DwgThumbnailPreview extends StatefulWidget {
  const DwgThumbnailPreview({
    required this.bytes,
    required this.fileName,
    this.failure,
    super.key,
  });

  final Uint8List bytes;
  final String fileName;

  /// Powód; null, gdy pełnego odczytu nie próbowano.
  final DwgFailure? failure;

  @override
  State<DwgThumbnailPreview> createState() => _DwgThumbnailPreviewState();
}

class _DwgThumbnailPreviewState extends State<DwgThumbnailPreview> {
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
    final reason = switch (widget.failure) {
      null => null,
      DwgFailure.unsupportedVersion => l10n.dwgReadUnsupportedVersion,
      DwgFailure.encrypted => l10n.dwgReadEncrypted,
      DwgFailure.tooLarge => l10n.dwgReadTooLarge,
      DwgFailure.damaged => l10n.dwgReadDamaged,
      DwgFailure.failed => l10n.dwgReadFailed,
    };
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
                    if (reason != null)
                      Text(
                        reason,
                        textAlign: TextAlign.center,
                        style: t.p2.copyWith(color: c.fontDanger),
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
