import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/preview/pdf/pdf_engine.dart';
import 'package:flutchat/src/preview/pdf/pdf_preview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:rc_e2ee/rc_e2ee.dart' show decryptFileBytes;
import 'package:rc_rest/rc_rest.dart' show ServerMediaUrls;
import 'package:rc_ui/rc_ui.dart';

/// Największy plik, z którego rysujemy miniaturę: cały trzeba przeczytać z pamięci
/// podręcznej (i odszyfrować), a karta pojawia się przy przewijaniu rozmowy.
const maxPdfThumbnailSourceBytes = 16 << 20;

/// Miniatury w pamięci (adres pliku bez tokenu → obraz), ostatnio użyte na końcu.
// Mapa z literału zachowuje kolejność wstawiania (LinkedHashMap).
final _images = <String, ui.Image>{};
const _maxImages = 32;

/// Pliki, których bajtów nie było na urządzeniu; czyszczone, gdy podgląd PDF się zamyka
/// (mógł właśnie pobrać plik).
final _missing = <String>{};

/// Pliki, których bajty były, a miniatura nie wyszła (hasło, uszkodzenie): bez ponawiania
/// przy każdym zamknięciu podglądu.
final _failed = <String>{};

/// Ile razy PDFium otwierał plik dla miniatury (testy).
@visibleForTesting
int pdfThumbnailOpens = 0;

/// Rysowanie miniatur po jednej, żeby przewijanie listy nie uruchamiało wielu naraz.
Future<void> _queue = Future.value();

/// Rośnie po zamknięciu podglądu PDF: karty bez miniatury sprawdzają pamięć jeszcze raz.
final pdfThumbnailSources = ValueNotifier<int>(0);

/// Rośnie przy każdym [clearPdfThumbnails]: rysowanie zaczęte wcześniej nie zapisuje już
/// obrazu (wylogowanie w trakcie rysowania zostawiałoby odszyfrowaną stronę w pamięci).
int _epoch = 0;

/// Zapomina miniatury i kolejkę rysowania (wylogowanie, testy).
void clearPdfThumbnails() {
  _epoch++;
  for (final image in _images.values) {
    image.dispose();
  }
  _images.clear();
  _missing.clear();
  _failed.clear();
  _queue = Future.value();
}

/// Pierwsza strona dokumentu PDF na karcie pliku (MED-14). Tylko z bajtów, które już są na
/// urządzeniu (pamięć podręczna konta po podglądzie albo pobraniu): dla samej miniatury nic
/// nie jest pobierane. Bez bajtów, dla dokumentu z hasłem albo uszkodzonego nie zajmuje
/// miejsca, więc karta wygląda jak dotąd. Plik z pokoju szyfrowanego jest odszyfrowany
/// tylko w pamięci; miniatura też zostaje w pamięci.
class PdfThumbnail extends StatefulWidget {
  const PdfThumbnail({
    required this.media,
    required this.link,
    this.size,
    this.secret,
    super.key,
  });

  final AccountMedia media;
  final String link;

  /// Rozmiar z wiadomości; większy niż [maxPdfThumbnailSourceBytes] nie ma miniatury.
  final int? size;
  final E2eSecretLoader? secret;

  @override
  State<PdfThumbnail> createState() => _PdfThumbnailState();
}

class _PdfThumbnailState extends State<PdfThumbnail> {
  /// Własny uchwyt obrazu z pamięci miniatur (zwalniany razem z widżetem).
  ui.Image? _image;
  String? _key;
  int _generation = 0;

  /// Rozmiar obrazu zależy od motywu i gęstości ekranu, więc start jest tu, a nie w initState.
  bool _started = false;

  @override
  void initState() {
    super.initState();
    pdfThumbnailSources.addListener(_retry);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _start();
    }
  }

  @override
  void didUpdateWidget(PdfThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.link != widget.link || oldWidget.media != widget.media) {
      _set(null);
      _start();
    }
  }

  @override
  void dispose() {
    _generation++;
    pdfThumbnailSources.removeListener(_retry);
    _image?.dispose();
    super.dispose();
  }

  void _retry() {
    if (_image != null) return;
    _missing.remove(_key);
    _start();
  }

  void _set(ui.Image? image) {
    _image?.dispose();
    _image = image;
  }

  void _start() {
    final size = widget.size;
    final url = widget.media.urls.file(widget.link);
    if (url == null || (size != null && size > maxPdfThumbnailSourceBytes)) {
      return;
    }
    final key = _key = ServerMediaUrls.cacheKey(url);
    final cached = _images.remove(key);
    if (cached != null) {
      _images[key] = cached;
      _set(cached.clone());
      return;
    }
    if (_missing.contains(key) || _failed.contains(key)) return;
    final generation = ++_generation;
    final pixels =
        (RcMetrics.of(context).spacing(160) *
                MediaQuery.devicePixelRatioOf(context))
            .round();
    final job = _queue.then((_) => _render(key, pixels));
    _queue = job.then((_) {}, onError: (_) {});
    unawaited(
      job.then((image) {
        if (!mounted || generation != _generation || image == null) return;
        setState(() => _set(image.clone()));
      }),
    );
  }

  /// Obraz pierwszej strony o wysokości [pixels] albo null (bez bajtów, hasło, uszkodzenie).
  Future<ui.Image?> _render(String key, int pixels) async {
    if (!mounted || key != _key) return null;
    final existing = _images[key];
    if (existing != null) return existing;
    final epoch = _epoch;
    PdfDocument? document;
    try {
      final cached = await widget.media.cache.read(key);
      var bytes = cached?.bytes;
      if (bytes == null || bytes.length > maxPdfThumbnailSourceBytes) {
        _missing.add(key);
        return null;
      }
      final secretLoader = widget.secret;
      if (secretLoader != null) {
        final secret = await secretLoader();
        if (secret == null) {
          _missing.add(key);
          return null;
        }
        bytes = await decryptFileBytes(bytes, secret);
      }
      if (!looksLikePdf(bytes)) {
        _failed.add(key);
        return null;
      }
      await ensurePdfEngine();
      pdfThumbnailOpens++;
      // Bez dostawcy hasła: dokument z hasłem kończy się wyjątkiem i nie ma miniatury.
      document = await PdfDocument.openData(
        bytes,
        sourceName: 'flutchat-pdf-thumbnail-$key',
        // Jak w podglądzie: bez czytania kawałkami przez wywołania zwrotne (PdfPreview).
        maxSizeToCacheOnMemory: bytes.length,
      );
      final page = document.pages.first;
      final height = pixels.toDouble();
      final width = (height * page.width / page.height).clamp(1.0, height * 4);
      final image = await page.renderForDisplay(
        fullWidth: width,
        fullHeight: height,
        width: width.round(),
        height: height.round(),
        backgroundColor: 0xFFFFFFFF,
        annotationRenderingMode: PdfAnnotationRenderingMode.annotation,
      );
      if (image == null) {
        _failed.add(key);
        return null;
      }
      if (epoch != _epoch) {
        image.dispose();
        return null;
      }
      _images[key] = image;
      while (_images.length > _maxImages) {
        final oldest = _images.keys.first;
        _images.remove(oldest)!.dispose();
      }
      return image;
    } on Object catch (error) {
      debugPrint('Miniatura PDF: ${error.runtimeType}');
      _failed.add(key);
      return null;
    } finally {
      await document?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return ExcludeSemantics(
      child: ColoredBox(
        color: c.surfaceNeutral,
        child: Padding(
          padding: EdgeInsets.only(top: m.spacing(8)),
          child: SizedBox(
            height: m.spacing(160),
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: c.strokeLight,
                    width: m.borderDefault,
                  ),
                ),
                child: RawImage(
                  image: image,
                  width: image.width / MediaQuery.devicePixelRatioOf(context),
                  height: m.spacing(160),
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
