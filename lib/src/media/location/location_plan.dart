import 'package:flutchat/src/media/location/bmff.dart';
import 'package:flutchat/src/media/location/bytes.dart';
import 'package:flutchat/src/media/location/edits.dart';
import 'package:flutchat/src/media/location/jpeg.dart';
import 'package:flutchat/src/media/location/png.dart';
import 'package:flutchat/src/media/location/riff.dart';
import 'package:flutchat/src/media/location/tiff.dart';

export 'package:flutchat/src/media/location/bytes.dart'
    show MemoryBytes, Patch, RandomBytes, applyPatches, sortPatches;
export 'package:flutchat/src/media/location/edits.dart' show LocationKind;
export 'package:flutchat/src/media/location/scan.dart'
    show LocationScanner, containsLocationMarker;

/// Rozpoznany format pliku.
enum MediaFormat { jpeg, png, webp, tiff, bmff, otherMedia, notMedia }

/// Co zrobić z plikiem, żeby wysłać go bez położenia.
final class LocationPlan {
  LocationPlan({
    required this.format,
    required this.patches,
    required this.found,
    required this.problems,
    required this.damaged,
    this.benign = const [],
  });

  final MediaFormat format;

  /// Zmiany w miejscu (posortowane); pusto, gdy w budowie pliku nie ma położenia.
  final List<Patch> patches;
  final Set<LocationKind> found;

  /// Położenie wykryte, ale nie do usunięcia.
  final List<String> problems;

  /// Budowa pliku jest uszkodzona albo nie do końca zrozumiała.
  final bool damaged;

  /// Przeczytane puste zakresy, w których ślad położenia nie zatrzymuje pliku.
  final List<(int, int)> benign;

  /// Czy plik w ogóle przeglądać pod kątem położenia (obraz albo film).
  bool get isMedia => format != MediaFormat.notMedia;
}

/// Czy typ albo nazwa wskazuje zdjęcie lub film (także plik bez rozpoznanej budowy).
bool isPhotoOrVideo(String name, String? mimeType) {
  final type = mimeType?.toLowerCase() ?? '';
  if (type.startsWith('image/') || type.startsWith('video/')) return true;
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  return const {
    'jpg', 'jpeg', 'jpe', 'jfif', 'png', 'webp', 'heic', 'heif', 'hif', //
    'avif', 'tif', 'tiff', 'dng', 'gif', 'mp4', 'm4v', 'mov', 'qt', '3gp', //
    '3g2', 'mkv', 'webm', 'avi', 'insv', 'lrv', //
  }.contains(ext);
}

/// Format po pierwszych bajtach.
MediaFormat sniffFormat(RandomBytes src) {
  final head = ByteView(src.read(0, 16));
  if (head.length >= 3 &&
      head.u8(0) == 0xFF &&
      head.u8(1) == 0xD8 &&
      head.u8(2) == 0xFF) {
    return MediaFormat.jpeg;
  }
  if (head.matches(0, pngSignature)) return MediaFormat.png;
  if (head.length >= 12 &&
      head.ascii(0, 4) == 'RIFF' &&
      head.ascii(8, 4) == 'WEBP') {
    return MediaFormat.webp;
  }
  if (head.length >= 4 &&
      (head.matches(0, const [0x49, 0x49, 0x2A, 0x00]) ||
          head.matches(0, const [0x4D, 0x4D, 0x00, 0x2A]))) {
    return MediaFormat.tiff;
  }
  if (looksLikeBmff(src)) return MediaFormat.bmff;
  return MediaFormat.notMedia;
}

/// Plan usunięcia położenia z pliku [src] (nazwa i typ tylko do rozpoznania zdjęć i filmów
/// o nieznanej budowie). Czyta wyłącznie nagłówki i metadane; nigdy nie rzuca z powodu
/// budowy pliku: uszkodzenie kończy przegląd w tym miejscu ([LocationPlan.damaged]),
/// a zmiany znalezione wcześniej zostają.
LocationPlan planLocationRemoval(
  RandomBytes src, {
  String name = '',
  String? mimeType,
  int maxSteps = 2000000,
}) {
  var format = sniffFormat(src);
  if (format == MediaFormat.notMedia && isPhotoOrVideo(name, mimeType)) {
    format = MediaFormat.otherMedia;
  }
  final edits = LocationEdits(maxSteps: maxSteps);
  try {
    switch (format) {
      case MediaFormat.jpeg:
        removeJpegFileLocation(src, edits);
      case MediaFormat.png:
        removePngLocation(src, edits);
      case MediaFormat.webp:
        removeWebpLocation(src, edits);
      case MediaFormat.tiff:
        removeTiffLocation(src, 0, src.length, edits, depth: 0);
      case MediaFormat.bmff:
        removeBmffLocation(src, 0, src.length, edits, depth: 0);
      case MediaFormat.otherMedia || MediaFormat.notMedia:
        break;
    }
  } on MalformedMedia {
    edits.damaged = true;
  }
  final patches = sortPatches(
    edits.patches.where((p) => p.offset >= 0 && p.end <= src.length),
  );
  return LocationPlan(
    format: format,
    patches: patches,
    found: edits.found,
    problems: edits.problems,
    damaged: edits.damaged,
    benign: edits.benign,
  );
}
