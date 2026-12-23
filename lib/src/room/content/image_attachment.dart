import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/image_preview.dart';
import 'package:flutchat/src/media/media_loader.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutchat/src/room/content/room_gallery.dart';
import 'package:flutchat/src/settings/media_auto_download_scope.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const failed = RcIcons.warning;
  static const load = RcIcons.download;
  static const file = RcIcons.fileGeneric;
  static const close = RcIcons.cross;
  static const previous = RcDirectionalIcons.chevronLeftBig;
  static const next = RcDirectionalIcons.chevronRightBig;
}

/// Najmniejsza gęstość pikseli, w jakiej dekodujemy miniatury: obraz zostaje ostry także
/// po przeniesieniu okna na ekran o większej gęstości.
const _minDecodeRatio = 2.0;

/// Największe powiększenie w podglądzie pełnoekranowym i krok klawiszy `+`/`-`.
const _maxZoom = 8.0;
const _zoomStep = 1.5;

/// Obraz z wiadomości do miniatury i podglądu pełnoekranowego.
@immutable
final class GalleryImage {
  const GalleryImage({
    required this.title,
    required this.image,
    required this.thumb,
    required this.full,
    this.link,
    this.mimeType,
    this.secret,
  });

  /// Nazwa pliku albo opis obrazu.
  final String title;
  final AttachmentImage image;

  /// Obraz pod `image_url` (miniatura serwera albo mały oryginał).
  final ImageProvider? thumb;

  /// Oryginał (`title_link`) do podglądu; bez niego miniatura.
  final ImageProvider? full;

  /// Adres do pobrania.
  final String? link;
  final String? mimeType;

  /// Klucz obrazu szyfrowanego end-to-end: pobranie zapisuje plik odszyfrowany.
  final E2eSecretLoader? secret;
}

/// Obraz w wiadomości w polu o wymiarach z serwera (w granicach motywu), więc wczytanie
/// nie zmienia wysokości wiadomości. Do tego czasu rozmyty podgląd `image_preview`,
/// po błędzie przycisk ponowienia. Dotknięcie otwiera [onOpen].
///
/// Bez [autoLoad] (MED-11) obraz czeka na dotknięcie: rozmyty podgląd z przyciskiem
/// pobrania i rozmiarem [size]. Obraz już w pamięci obrazów albo odblokowany wcześniej
/// ([MediaAutoDownloadScope.approve]) pokazuje się od razu.
class AttachmentImageBox extends StatefulWidget {
  const AttachmentImageBox({
    required this.image,
    required this.label,
    this.onOpen,
    this.autoLoad = true,
    this.size,
    super.key,
  });

  final GalleryImage image;

  /// Opis dla czytnika ekranu.
  final String label;

  /// Otwiera podgląd; po jego zamknięciu fokus wraca na obraz.
  final Future<void> Function()? onOpen;

  /// Wynik [MediaAutoDownloadScope.allows]: czy wczytać obraz bez dotknięcia.
  final bool autoLoad;

  /// Rozmiar pliku w bajtach do przycisku pobrania; null, gdy nieznany.
  final int? size;

  @override
  State<AttachmentImageBox> createState() => _AttachmentImageBoxState();
}

class _AttachmentImageBoxState extends State<AttachmentImageBox> {
  int _attempt = 0;
  ImageProvider? _decoded;
  final _focus = FocusNode();

  /// Obraz wczytany dotknięciem mimo ustawienia.
  bool _approved = false;

  @override
  void didUpdateWidget(AttachmentImageBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image.thumb != widget.image.thumb) _approved = false;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  // Kliknięcie myszą zdejmuje fokus z pola pisania, więc po zamknięciu podglądu nie byłoby
  // dokąd wrócić (na webie fokus trafiał do wyszukiwarki). Wraca na obraz, jak po oknie.
  Future<void> _open() async {
    await widget.onOpen!();
    if (mounted) _focus.requestFocus();
  }

  void _load() {
    final thumb = widget.image.thumb;
    if (thumb != null) MediaAutoDownloadScope.approve(context, thumb);
    setState(() => _approved = true);
  }

  /// Czy wczytać obraz: z ustawienia, po dotknięciu, odblokowany wcześniej albo już
  /// w pamięci obrazów (pokazany w tym uruchomieniu, np. przed przewinięciem).
  bool _shows(ImageProvider thumb, ImageProvider decoded) =>
      widget.autoLoad ||
      _approved ||
      MediaAutoDownloadScope.approved(context, thumb) ||
      _inMemory(decoded) ||
      _inMemory(thumb);

  static bool _inMemory(ImageProvider provider) {
    Object? key;
    // Klucze obrazów serwera powstają synchronicznie; inne po prostu nie są w pamięci.
    unawaited(
      provider
          .obtainKey(ImageConfiguration.empty)
          .then<void>((value) => key = value, onError: (Object _) {}),
    );
    final found = key;
    return found != null &&
        PaintingBinding.instance.imageCache.containsKey(found);
  }

  void _retry() {
    widget.image.thumb?.evict();
    _decoded?.evict();
    setState(() => _attempt++);
  }

  /// Miniatura dekodowana do największego pola, w jakim może stanąć (nie do bieżącej
  /// szerokości: zmiana okna nie wczytuje jej od nowa). Animacja GIF zostaje.
  ImageProvider? _thumb(BuildContext context, RcMetrics m) {
    final thumb = widget.image.thumb;
    if (thumb == null) return null;
    final box = widget.image.image.placeholderSize(
      maxWidth: m.attachmentImageMaxWidth,
      maxHeight: m.attachmentImageMaxHeight,
      fallbackSide: m.attachmentImageFallback,
    );
    final ratio = math.max(
      MediaQuery.devicePixelRatioOf(context),
      _minDecodeRatio,
    );
    final size = box * ratio;
    return _decoded = size.isFinite && !size.isEmpty
        ? ResizeImage(
            thumb,
            width: size.width.ceil(),
            height: size.height.ceil(),
            policy: ResizeImagePolicy.fit,
          )
        : thumb;
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final image = widget.image;
    final preview = image.image.previewImage;
    final decoded = _thumb(context, m);
    final source = image.thumb;
    final shows = source == null || decoded == null || _shows(source, decoded);
    final thumb = shows ? decoded : null;
    final label = shows
        ? widget.label
        : '${widget.label}. ${_loadText(context.l10n, widget.size)}';
    final onTap = !shows
        ? _load
        : widget.onOpen == null
        ? null
        : () => unawaited(_open());
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = math.min(
          constraints.maxWidth,
          m.attachmentImageMaxWidth,
        );
        var size = image.image.placeholderSize(
          maxWidth: maxWidth,
          maxHeight: m.attachmentImageMaxHeight,
          fallbackSide: m.attachmentImageFallback,
        );
        // Wymiary z serwera bywają NaN albo nieskończone: wtedy jak bez wymiarów.
        if (!size.isFinite) {
          size = fitImageSize(
            Size.square(m.attachmentImageFallback),
            maxWidth: maxWidth,
            maxHeight: m.attachmentImageMaxHeight,
          );
        }
        final radius = BorderRadius.circular(m.radiusMedium);
        return SizedBox.fromSize(
          size: size,
          child: RcTapTarget(
            onTap: onTap,
            focusNode: _focus,
            semanticLabel: label,
            button: onTap != null,
            expandHitArea: false,
            excludeVisualSemantics: true,
            builder: (context, state) => DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: state.focused
                    ? Border.all(
                        color: c.strokeHighlight,
                        width: m.focusRingWidth,
                      )
                    : null,
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: c.surfaceNeutral),
                    if (preview != null)
                      ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: m.imagePreviewBlur,
                          sigmaY: m.imagePreviewBlur,
                        ),
                        child: Image(
                          image: preview,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                      ),
                    if (thumb != null)
                      Image(
                        key: ValueKey(_attempt),
                        image: thumb,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        // Wczytany obraz zakrywa podgląd także tam, gdzie jest przezroczysty.
                        frameBuilder: (context, child, frame, sync) =>
                            frame == null && !sync
                            ? const SizedBox.shrink()
                            : ColoredBox(color: c.surfaceNeutral, child: child),
                        errorBuilder: (context, error, stack) =>
                            error is UnsupportedImageFormat
                            ? _NoPreview(title: image.title)
                            : _ImageError(error: error, onRetry: _retry),
                      ),
                    if (!shows) _LoadPrompt(size: widget.size),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

String _loadText(AppLocalizations l10n, int? size) => size == null || size < 0
    ? l10n.contentImageLoad
    : l10n.contentImageLoadSize(fileSizeText(l10n.localeName, size));

/// Przycisk pobrania na rozmytym podglądzie obrazu, który czeka na dotknięcie (MED-11):
/// ikona i rozmiar pliku; dotknięcie obsługuje całe pole obrazu.
class _LoadPrompt extends StatelessWidget {
  const _LoadPrompt({required this.size});

  final int? size;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final size = this.size;
    return Padding(
      padding: EdgeInsets.all(m.spacing(4)),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.surfaceLight,
              borderRadius: BorderRadius.circular(m.radiusFull),
              border: Border.all(color: c.strokeLight, width: m.borderDefault),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: m.spacing(12),
                vertical: m.spacing(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: m.spacing(4),
                children: [
                  Icon(_Icons.load, size: m.iconSize, color: c.fontDefault),
                  Text(
                    size == null || size < 0
                        ? l10n.contentImageLoad
                        : fileSizeText(l10n.localeName, size),
                    style: t.c2.copyWith(color: c.fontDefault),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Błąd wczytania w miejscu obrazu: ikona, komunikat i ponowienie, zmniejszone do pola.
class _ImageError extends StatelessWidget {
  const _ImageError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return ColoredBox(
      color: c.surfaceNeutral,
      child: Padding(
        padding: EdgeInsets.all(m.spacing(4)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(4),
            children: [
              Icon(_Icons.failed, size: m.iconSize, color: c.fontSecondaryInfo),
              Text(
                e2eFileErrorText(l10n, error) ?? l10n.contentImageFailed,
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
              RcButton(
                onPressed: onRetry,
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                child: Text(l10n.contentImageRetry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Obraz, którego nie pokazujemy (np. SVG ze skryptem albo odwołaniem do sieci): ikona
/// pliku i nazwa; plik da się pobrać z nagłówka załącznika.
class _NoPreview extends StatelessWidget {
  const _NoPreview({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return ColoredBox(
      color: c.surfaceNeutral,
      child: Padding(
        padding: EdgeInsets.all(m.spacing(4)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(4),
            children: [
              Icon(_Icons.file, size: m.iconSize, color: c.fontSecondaryInfo),
              Text(title, style: t.p2m.copyWith(color: c.fontDefault)),
              Text(
                context.l10n.contentImageUnsupported,
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Podgląd pełnoekranowy obrazów jednej wiadomości, od [index]; z [roomImages] strzałki
/// chodzą po obrazach całego pokoju ([RoomGallery]).
Future<void> showImageViewer(
  BuildContext context, {
  required List<GalleryImage> images,
  required int index,
  required AccountMedia media,
  RoomImagesLoader? roomImages,
}) async {
  final gallery = RoomGallery(
    images: images,
    index: index,
    load: roomImages,
    toImage: (file) => galleryImageOfFile(media, file),
  );
  unawaited(gallery.start());
  try {
    await Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        pageBuilder: (context, _, _) =>
            ImageViewer(gallery: gallery, media: media),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
  } finally {
    gallery.dispose();
  }
}

/// Obraz na cały ekran: powiększanie gestem, kółkiem i klawiszami `+`, `-`, `0`, strzałki
/// między obrazami galerii (wiadomości albo pokoju), Esc zamyka, pobranie oryginału.
class ImageViewer extends StatefulWidget {
  const ImageViewer({required this.gallery, required this.media, super.key});

  final RoomGallery gallery;
  final AccountMedia media;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  final _zoom = TransformationController();
  Size _viewport = Size.zero;
  FileDownload? _download;
  GalleryImage? _shown;

  RoomGallery get _gallery => widget.gallery;

  GalleryImage get _image => _gallery.current;

  @override
  void initState() {
    super.initState();
    _shown = _image;
    _download = _downloadFor(_image);
    _gallery.addListener(_onGallery);
  }

  /// Inny obraz (strzałka albo strona z serwera): powiększenie od nowa, nowe pobieranie.
  void _onGallery() {
    setState(() {
      if (identical(_shown, _image)) return;
      _shown = _image;
      _zoom.value = Matrix4.identity();
      _download = _downloadFor(_image);
    });
  }

  FileDownload? _downloadFor(GalleryImage image) => switch (image.link) {
    final link? => FileDownload.of(
      widget.media,
      link,
      fileName: image.title,
      mimeType: image.mimeType,
      secret: image.secret,
    ),
    null => null,
  };

  @override
  void dispose() {
    _gallery.removeListener(_onGallery);
    _zoom.dispose();
    super.dispose();
  }

  void _go(int delta) => unawaited(_gallery.go(delta));

  /// Powiększenie wokół środka widoku.
  void _scale(double factor) {
    final current = _zoom.value.getMaxScaleOnAxis();
    final target = (current * factor).clamp(1.0, _maxZoom);
    if (target == 1) {
      _zoom.value = Matrix4.identity();
      return;
    }
    final k = target / current;
    final center = _viewport.center(Offset.zero);
    _zoom.value = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(k, k, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1)
      ..multiply(_zoom.value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final count = _gallery.count;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _go(rtl ? 1 : -1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _go(rtl ? -1 : 1),
        const CharacterActivator('+'): () => _scale(_zoomStep),
        const CharacterActivator('='): () => _scale(_zoomStep),
        const CharacterActivator('-'): () => _scale(1 / _zoomStep),
        const CharacterActivator('0'): () => _scale(0),
      },
      child: Focus(
        autofocus: true,
        child: RcNavScope(
          child: Builder(
            builder: (context) {
              final c = RcColors.of(context);
              final m = RcMetrics.of(context);
              final t = RcTypography.of(context);
              final download = _download;
              // Trasa bez Material: bez stylu bazowego tekst dostałby podkreślenie zastępcze.
              return DefaultTextStyle(
                style: t.p2.copyWith(color: c.fontDefault),
                child: ColoredBox(
                  color: c.surfaceRoom,
                  child: SafeArea(
                    child: Column(
                      children: [
                        Padding(
                          padding: m.topBarPadding,
                          child: Row(
                            spacing: m.spacing(4),
                            children: [
                              Expanded(
                                child: Text(
                                  count > 1
                                      ? '${_image.title} · ${l10n.contentViewerPosition(_gallery.position, count)}'
                                      : _image.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.p2b.copyWith(
                                    color: c.fontTitlesLabels,
                                  ),
                                ),
                              ),
                              if (download != null) ...[
                                ListenableBuilder(
                                  listenable: download,
                                  builder: (context, _) => Text(
                                    downloadStatusText(l10n, download) ?? '',
                                    style: t.c1.copyWith(color: c.fontDefault),
                                  ),
                                ),
                                DownloadButton(download: download),
                              ],
                              RcIconButton(
                                icon: _Icons.close,
                                semanticLabel: l10n.close,
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Stack(
                            children: [
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  _viewport = constraints.biggest;
                                  return InteractiveViewer(
                                    transformationController: _zoom,
                                    maxScale: _maxZoom,
                                    child: SizedBox.expand(
                                      child: _ViewerImage(
                                        key: ObjectKey(_image),
                                        image: _image,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              if (count > 1 || _gallery.canGoBack) ...[
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Padding(
                                    padding: EdgeInsets.all(m.spacing(8)),
                                    child: RcIconButton(
                                      icon: _Icons.previous,
                                      semanticLabel: l10n.contentViewerPrevious,
                                      onPressed: _gallery.canGoBack
                                          ? () => _go(-1)
                                          : null,
                                    ),
                                  ),
                                ),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: Padding(
                                    padding: EdgeInsets.all(m.spacing(8)),
                                    child: RcIconButton(
                                      icon: _Icons.next,
                                      semanticLabel: l10n.contentViewerNext,
                                      onPressed: _gallery.canGoForward
                                          ? () => _go(1)
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Oryginał bez powiększania ponad naturalny rozmiar; do jego wczytania (i po błędzie)
/// miniatura.
class _ViewerImage extends StatelessWidget {
  const _ViewerImage({required this.image, super.key});

  final GalleryImage image;

  @override
  Widget build(BuildContext context) {
    final thumb = image.thumb;
    Widget fallback(BuildContext context) => thumb == null
        ? const SizedBox.shrink()
        : Image(image: thumb, fit: BoxFit.contain, excludeFromSemantics: true);
    final full = image.full ?? thumb;
    if (full == null) return fallback(context);
    // Własny węzeł: bez niego nazwa obrazu zlewa się z tytułem w nagłówku (A11Y-01).
    return Semantics(
      container: true,
      label: image.title,
      image: true,
      child: Image(
        image: full,
        fit: BoxFit.scaleDown,
        excludeFromSemantics: true,
        frameBuilder: (context, child, frame, sync) =>
            frame == null && !sync ? fallback(context) : child,
        errorBuilder: (context, error, stack) => thumb == null || thumb == full
            ? Center(
                child: Text(
                  error is UnsupportedImageFormat
                      ? context.l10n.contentImageUnsupported
                      : e2eFileErrorText(context.l10n, error) ??
                            context.l10n.contentImageFailed,
                  style: RcTypography.of(context).p2
                      .copyWith(color: RcColors.of(context).fontDefault),
                ),
              )
            : fallback(context),
      ),
    );
  }
}
