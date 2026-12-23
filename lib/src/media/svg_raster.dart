import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutchat/src/media/media_loader.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Największe SVG, jakie rysujemy; większe pokazujemy jako plik.
const maxSvgBytes = 1024 * 1024;

/// Dłuższy bok bitmapy z SVG: dość, by obraz był ostry w podglądzie pełnoekranowym, a mała
/// ikona nie zajmowała dużo pamięci.
const _minRasterSide = 512.0;
const _maxRasterSide = 2048.0;

/// Czy [bytes] wyglądają na SVG (serwer nie zawsze podaje typ, np. `text/plain`).
bool looksLikeSvg(Uint8List bytes) {
  final head = utf8
      .decode(
        bytes.sublist(0, math.min(bytes.length, 1024)),
        allowMalformed: true,
      )
      .replaceFirst('\uFEFF', '')
      .trimLeft()
      .toLowerCase();
  return head.startsWith('<') && head.contains('<svg');
}

/// Treść SVG, którą wolno narysować, albo [UnsupportedImageFormat].
///
/// Odrzuca za duże pliki, skrypty, encje XML i odwołania poza plik (adresy w `href`
/// i `url()` inne niż `#…` i osadzona bitmapa `data:image/…`): obraz w wiadomości nie może
/// niczego pobrać ani wykonać.
String safeSvgText(Uint8List bytes) {
  const unsupported = UnsupportedImageFormat('image/svg+xml');
  if (bytes.length > maxSvgBytes) throw unsupported;
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw unsupported;
  }
  final lower = text.toLowerCase();
  const forbidden = [
    '<script',
    '<!doctype',
    '<!entity',
    '<foreignobject',
    '@import',
    'javascript:',
  ];
  if (forbidden.any(lower.contains)) throw unsupported;
  final references = [
    for (final match in RegExp(
      r'''href\s*=\s*["']\s*([^"']*)''',
    ).allMatches(lower))
      match[1]!,
    for (final match in RegExp(
      r'''url\(\s*["']?\s*([^)"']*)''',
    ).allMatches(lower))
      match[1]!,
  ];
  for (final reference in references) {
    final embedded =
        reference.startsWith('data:image/') &&
        !reference.startsWith('data:image/svg');
    if (!reference.startsWith('#') && !embedded) throw unsupported;
  }
  return text;
}

/// SVG jako PNG do zwykłego dekodera obrazów; niebezpieczne albo uszkodzone daje
/// [UnsupportedImageFormat].
Future<Uint8List> rasterizeSvg(Uint8List bytes) async {
  const unsupported = UnsupportedImageFormat('image/svg+xml');
  final text = safeSvgText(bytes);
  final PictureInfo info;
  try {
    info = await vg.loadPicture(SvgStringLoader(text), null);
  } on Object {
    throw unsupported;
  }
  try {
    final size = info.size;
    final longest = math.max(size.width, size.height);
    if (!longest.isFinite || longest <= 0) throw unsupported;
    final scale =
        longest.clamp(_minRasterSide, _maxRasterSide).toDouble() / longest;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..scale(scale)
      ..drawPicture(info.picture);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      math.max(1, (size.width * scale).ceil()),
      math.max(1, (size.height * scale).ceil()),
    );
    picture.dispose();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (png == null) throw unsupported;
    return png.buffer.asUint8List();
  } finally {
    info.picture.dispose();
  }
}
