import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart'
    show InputMemoryStream, InputStream, ZLibDecoder, getCrc32;
import 'package:flutchat/src/preview/archive/archive_names.dart';
import 'package:flutter/foundation.dart';

/// Najwięcej wpisów w spisie; dalsze są pominięte z uwagą.
const maxArchiveEntries = kIsWeb ? 100000 : 500000;

/// Najwięcej bajtów rozpakowanych przy przeglądaniu tar.gz (dane plików są tylko
/// przewijane, ale bomba gz zajęłaby procesor na długo).
const maxArchiveUnpackedBytes = kIsWeb ? 256 << 20 : 2 << 30;

/// Najwięcej znaków wszystkich nazw razem: tysiące wpisów z nazwami po megabajcie
/// (pax) zajęłyby gigabajty, a ich części minuty składania drzewa.
const maxArchiveNameChars = kIsWeb ? 16 << 20 : 64 << 20;

/// Najwięcej węzłów drzewa (plików i folderów, także tych tylko w ścieżkach).
const maxArchiveNodes = kIsWeb ? 200000 : 1000000;

/// Najwięcej części ścieżek wszystkich wpisów razem (każda to szukanie folderu).
const maxArchivePathParts = kIsWeb ? 2000000 : 8000000;

/// Najdłuższa nazwa z nagłówka pax albo GNU.
const _maxLongName = 64 << 10;

/// Rodzaj archiwum.
enum ArchiveKind { zip, tar, tarGz, gz }

/// Dlaczego spisu nie da się pokazać.
enum ArchiveProblem {
  /// Uszkodzony plik albo inny format.
  corrupted,

  /// Archiwum podzielone na części (zip wieloczęściowy).
  multipart,
}

/// Uwagi do spisu.
enum ArchiveNotice {
  /// Więcej wpisów niż [maxArchiveEntries].
  tooManyEntries,

  /// Plik ucięty albo uszkodzony w środku: spis do tego miejsca.
  truncated,

  /// tar.gz po rozpakowaniu przekracza limit: spis do tego miejsca.
  unpackLimit,

  /// Wpisy zaszyfrowane (zip z hasłem).
  encrypted,

  /// Nazwy z `../`, ścieżką bezwzględną albo znakami sterującymi.
  unsafeNames,

  /// Rozmiar z nagłówka gz jest rozmiarem modulo 4 GB (plik może być większy).
  gzSizeModulo,
}

/// Bity [ArchiveListing.flags].
abstract final class ArchiveFlag {
  static const folder = 1;

  /// Folder bez własnego wpisu (tylko w ścieżkach plików).
  static const implicit = 2;
  static const encrypted = 4;

  /// Nazwa podejrzana (`..`, bezwzględna, znaki sterujące albo kierunku tekstu).
  static const unsafe = 8;
  static const link = 16;

  /// Urządzenie, kolejka i inne wpisy specjalne tar.
  static const special = 32;

  /// Rozmiar nieznany.
  static const noSize = 64;
}

/// Spis zawartości archiwum jako drzewo w tablicach (do przekazania z wątku pracy bez
/// milionów obiektów). Węzeł 0 to korzeń; dzieci węzła `n` to
/// `children[childStart[n] .. childStart[n + 1]]`, foldery przed plikami, po nazwie.
final class ArchiveListing {
  ArchiveListing({
    required this.kind,
    required this.names,
    required this.parents,
    required this.flags,
    required this.sizes,
    required this.times,
    required this.fileCounts,
    required this.childStart,
    required this.children,
    required this.depths,
    this.notices = const {},
    this.declaredEntries,
    this.entryCount = 0,
  }) : problem = null;

  ArchiveListing.failed(ArchiveProblem this.problem, this.kind)
    : names = const [],
      parents = Int32List(0),
      flags = Uint8List(0),
      sizes = Float64List(0),
      times = Float64List(0),
      fileCounts = Int32List(0),
      childStart = Int32List(1),
      children = Int32List(0),
      depths = Int32List(0),
      notices = const {},
      declaredEntries = null,
      entryCount = 0;

  final ArchiveKind kind;
  final ArchiveProblem? problem;

  /// Nazwa węzła (część ścieżki) dosłownie z pliku; do pokazania przez
  /// [visibleName].
  final List<String> names;
  final Int32List parents;
  final Uint8List flags;

  /// Rozmiar po rozpakowaniu (folder: suma plików w nim).
  final Float64List sizes;

  /// Data zmiany w milisekundach od 1970 (NaN: brak).
  final Float64List times;

  /// Liczba plików w folderze (z podfolderami); plik: 0.
  final Int32List fileCounts;
  final Int32List childStart;
  final Int32List children;

  /// Poziom węzła (korzeń 0, jego dzieci 1…).
  final Int32List depths;
  final Set<ArchiveNotice> notices;

  /// Liczba wpisów z nagłówka (zip), gdy większa niż w spisie.
  final int? declaredEntries;

  /// Liczba wpisów przeczytanych z pliku (foldery z własnym wpisem też).
  final int entryCount;

  int get length => names.length;
  bool isFolder(int n) => flags[n] & ArchiveFlag.folder != 0;
  int childCount(int n) => childStart[n + 1] - childStart[n];
  int child(int n, int i) => children[childStart[n] + i];

  /// Pliki i ich rozmiar razem.
  int get fileCount => length == 0 ? 0 : fileCounts[0];
  double get totalSize => length == 0 ? 0 : sizes[0];

  /// Foldery (bez korzenia).
  int get folderCount {
    var n = 0;
    for (var i = 1; i < length; i++) {
      if (isFolder(i)) n++;
    }
    return n;
  }
}

/// Rodzaj archiwum po nazwie pliku; null: to nie archiwum ze spisem.
ArchiveKind? archiveKindFor(String extension, String? mimeType, String name) {
  final lower = name.toLowerCase();
  switch (extension) {
    case 'zip' ||
        'jar' ||
        'war' ||
        'ear' ||
        'aar' ||
        'apk' ||
        'aab' ||
        'ipa' ||
        'xpi' ||
        'whl' ||
        'nupkg' ||
        'vsix' ||
        'cbz' ||
        'kmz':
      return ArchiveKind.zip;
    case 'tar':
      return ArchiveKind.tar;
    case 'tgz' || 'taz':
      return ArchiveKind.tarGz;
    case 'gz':
      return lower.endsWith('.tar.gz') ? ArchiveKind.tarGz : ArchiveKind.gz;
  }
  if (extension.isNotEmpty) return null;
  return switch (mimeType) {
    'application/zip' ||
    'application/x-zip-compressed' ||
    'application/java-archive' => ArchiveKind.zip,
    'application/x-tar' => ArchiveKind.tar,
    'application/gzip' || 'application/x-gzip' => ArchiveKind.gz,
    _ => null,
  };
}

/// Wpis archiwum przed złożeniem drzewa.
final class _Entry {
  _Entry(this.path, this.size, this.time, this.flags);

  final String path;
  final double size;
  final double time;
  int flags;
}

/// Kroki odczytu spisu: null oddaje wątek (praca w kawałkach na web), na końcu spis.
/// Niczego nie zapisuje na dysk; z treści plików czyta tylko nagłówki (tar.gz
/// rozpakowuje strumieniem, bez trzymania danych).
///
/// [fileName] (nazwa pliku archiwum) jest nazwą pliku w samym gz bez nazwy w nagłówku.
/// [cp852]: nazwy zip bez UTF-8 w stronie kodowej 852 zamiast 437 (polski interfejs).
Iterable<ArchiveListing?> archiveSteps(
  Uint8List bytes,
  ArchiveKind kind, {
  String fileName = '',
  bool cp852 = false,
}) sync* {
  final reader = _Reader(kind)
    .._fileName = fileName
    .._cp852 = cp852;
  switch (kind) {
    case ArchiveKind.zip:
      yield* reader.zip(bytes);
    case ArchiveKind.tar:
      yield* reader.tar(_MemoryBlocks(bytes));
    case ArchiveKind.tarGz || ArchiveKind.gz:
      yield* reader.gzip(bytes, expectTar: kind == ArchiveKind.tarGz);
  }
  yield reader.result();
}

/// Odczyt spisu do końca w bieżącym wątku; błąd czytnika to uszkodzony plik.
ArchiveListing readArchive(
  Uint8List bytes,
  ArchiveKind kind, {
  String fileName = '',
  bool cp852 = false,
}) {
  ArchiveListing? last;
  try {
    for (final step in archiveSteps(
      bytes,
      kind,
      fileName: fileName,
      cp852: cp852,
    )) {
      if (step != null) last = step;
    }
  } on Object catch (error) {
    debugPrint('Podgląd archiwum: ${error.runtimeType}');
  }
  return last ?? ArchiveListing.failed(ArchiveProblem.corrupted, kind);
}

/// Limity w użyciu; testy podają mniejsze.
@visibleForTesting
abstract final class ArchiveLimits {
  static int entries = maxArchiveEntries;
  static int unpacked = maxArchiveUnpackedBytes;
  static int nameChars = maxArchiveNameChars;
  static int nodes = maxArchiveNodes;
  static int pathParts = maxArchivePathParts;
}

final class _Reader {
  _Reader(this.kind);

  /// Największy czas, jaki da się pokazać jako datę (`DateTime`), w milisekundach.
  static const _maxTime = 8.64e15;

  ArchiveKind kind;
  final List<_Entry> entries = [];
  final Set<ArchiveNotice> notices = {};
  ArchiveProblem? problem;
  int? declared;
  int _nameChars = 0;

  /// Wpis; false, gdy spis jest pełny (wpisy albo znaki nazw).
  bool add(String path, double size, double time, int flags) {
    _nameChars += path.length;
    if (entries.length >= ArchiveLimits.entries ||
        _nameChars > ArchiveLimits.nameChars) {
      notices.add(ArchiveNotice.tooManyEntries);
      return false;
    }
    entries.add(_Entry(path, size, time, flags));
    return true;
  }

  // zip.

  Iterable<ArchiveListing?> zip(Uint8List b) sync* {
    final data = ByteData.sublistView(b);
    int u16(int at) => data.getUint16(at, Endian.little);
    int u32(int at) => data.getUint32(at, Endian.little);
    int u64(int at) =>
        u32(at) + u32(at + 4) * 0x100000000; // do 2^53 (także na web)

    // Koniec katalogu centralnego: od końca, najwyżej 64 KB komentarza.
    var eocd = -1;
    final stop = math.max(0, b.length - 22 - 0xFFFF);
    for (var i = b.length - 22; i >= stop; i--) {
      if (b[i] == 0x50 &&
          b[i + 1] == 0x4B &&
          b[i + 2] == 0x05 &&
          b[i + 3] == 0x06) {
        eocd = i;
        break;
      }
    }
    if (eocd < 0) {
      problem = ArchiveProblem.corrupted;
      return;
    }
    if (u16(eocd + 4) != 0 && u16(eocd + 4) != 0xFFFF) {
      // Numer dysku inny niż 0: archiwum wieloczęściowe.
      problem = ArchiveProblem.multipart;
      return;
    }
    var total = u16(eocd + 10);
    var cdSize = u32(eocd + 12);
    var cdOffset = u32(eocd + 16);
    // Miejsce, przed którym kończy się katalog centralny (koniec katalogu albo jego
    // wersja zip64).
    var cdBefore = eocd;
    if (total == 0xFFFF || cdSize == 0xFFFFFFFF || cdOffset == 0xFFFFFFFF) {
      final locator = eocd - 20;
      if (locator >= 0 && u32(locator) == 0x07064b50) {
        bool isRecord(int at) =>
            at >= 0 && at + 56 <= b.length && u32(at) == 0x06064b50;
        var at = u64(locator + 8);
        // Z doklejonym początkiem położenie z lokatora jest przesunięte: zapis zip64
        // stoi tuż przed lokatorem.
        if (!isRecord(at)) at = locator - 56;
        if (isRecord(at)) {
          total = u64(at + 32);
          cdSize = u64(at + 40);
          cdOffset = u64(at + 48);
          cdBefore = at;
        }
      }
    }
    // Archiwum z doklejonym początkiem (samorozpakowujące się, sklejone): przesunięcie.
    if (cdOffset < 0 ||
        cdOffset + 4 > b.length ||
        u32(cdOffset) != 0x02014b50) {
      final shifted = cdBefore - cdSize;
      if (shifted >= 0 &&
          shifted + 4 <= b.length &&
          u32(shifted) == 0x02014b50) {
        cdOffset = shifted;
      } else if (total > 0) {
        problem = ArchiveProblem.corrupted;
        return;
      }
    }
    // Koniec katalogu z jego rozmiaru: liczba wpisów bywa zapisana modulo 65 536
    // (programy bez zip64), więc decyduje miejsce, nie licznik.
    var cdEnd = cdOffset + cdSize;
    if (cdEnd > eocd || cdEnd <= cdOffset) cdEnd = eocd;
    var at = cdOffset;
    var read = 0;
    while (at < cdEnd) {
      if (at + 46 > b.length || u32(at) != 0x02014b50) {
        notices.add(ArchiveNotice.truncated);
        break;
      }
      final madeBy = u16(at + 4) >> 8;
      final flags = u16(at + 8);
      final method = u16(at + 10);
      final dosTime = u16(at + 12);
      final dosDate = u16(at + 14);
      var size = u32(at + 24).toDouble();
      final nameLength = u16(at + 28);
      final extraLength = u16(at + 30);
      final commentLength = u16(at + 32);
      final external = u32(at + 38);
      final nameStart = at + 46;
      final extraStart = nameStart + nameLength;
      final next = extraStart + extraLength + commentLength;
      if (next > b.length) {
        notices.add(ArchiveNotice.truncated);
        break;
      }
      final raw = Uint8List.sublistView(b, nameStart, extraStart);
      String? unicode;
      int? unixTime;
      // Pola dodatkowe: zip64 (rozmiar), ścieżka Unicode, czas uniksowy.
      var e = extraStart;
      final extraEnd = extraStart + extraLength;
      while (e + 4 <= extraEnd) {
        final id = u16(e);
        final length = u16(e + 2);
        final body = e + 4;
        if (body + length > extraEnd) break;
        if (id == 0x0001 && u32(at + 24) == 0xFFFFFFFF && length >= 8) {
          size = u64(body).toDouble();
        } else if (id == 0x7075 && length > 5 && b[body] == 1) {
          if (u32(body + 1) == getCrc32(raw)) {
            unicode = utf8.decode(
              Uint8List.sublistView(b, body + 5, body + length),
              allowMalformed: true,
            );
          }
        } else if (id == 0x5455 && length >= 5 && b[body] & 1 != 0) {
          unixTime = u32(body + 1);
        }
        e = body + length;
      }
      final name =
          unicode ??
          (flags & 0x800 != 0
              ? utf8.decode(raw, allowMalformed: true)
              : zipLegacyName(raw, cp852: _cp852));
      final dos = _dosTime(dosDate, dosTime);
      final time = unixTime == null ? dos : _unixTime(unixTime, dos);
      var entryFlags = 0;
      if (flags & 1 != 0 || method == 99) entryFlags |= ArchiveFlag.encrypted;
      final unixMode = madeBy == 3 ? external >> 16 : 0;
      final isDir =
          name.endsWith('/') ||
          (unixMode & 0xF000) == 0x4000 ||
          (madeBy == 0 && external & 0x10 != 0 && size == 0);
      if (isDir) entryFlags |= ArchiveFlag.folder;
      if ((unixMode & 0xF000) == 0xA000) entryFlags |= ArchiveFlag.link;
      if (!add(name, isDir ? 0 : size, time, entryFlags)) break;
      at = next;
      read++;
      if (read % 4096 == 0) yield null;
    }
    if (math.max(total, read) > entries.length) {
      declared = math.max(total, read);
    }
  }

  /// Czas uniksowy z pola 0x5455 w milisekundach. Pole ma 32 bity: Info-ZIP
  /// zapisuje czas sprzed 1970 jako ujemny, a po 2038 jako ponad 2^31, więc z dwóch
  /// odczytań wygrywa bliższe czasowi MS-DOS [dos] (bez niego: ze znakiem).
  static double _unixTime(int value, double dos) {
    final unsigned = value * 1000.0;
    if (value < 0x80000000) return unsigned;
    final signed = (value - 0x100000000) * 1000.0;
    if (dos.isNaN) return signed;
    return (unsigned - dos).abs() < (signed - dos).abs() ? unsigned : signed;
  }

  /// Czas MS-DOS (czas lokalny bez strefy) w milisekundach; NaN, gdy pusty.
  static double _dosTime(int date, int time) {
    if (date == 0) return double.nan;
    final year = 1980 + (date >> 9);
    final month = (date >> 5) & 0x0F;
    final day = date & 0x1F;
    if (month < 1 || month > 12 || day < 1) return double.nan;
    return DateTime(
      year,
      month,
      day,
      time >> 11,
      (time >> 5) & 0x3F,
      (time & 0x1F) * 2,
    ).millisecondsSinceEpoch.toDouble();
  }

  // gz i tar.gz.

  Iterable<ArchiveListing?> gzip(Uint8List b, {required bool expectTar}) sync* {
    if (b.length < 18 || b[0] != 0x1F || b[1] != 0x8B || b[2] != 8) {
      problem = ArchiveProblem.corrupted;
      return;
    }
    final flags = b[3];
    final mtime = ByteData.sublistView(b).getUint32(4, Endian.little);
    var at = 10;
    if (flags & 4 != 0) {
      if (at + 2 > b.length) {
        problem = ArchiveProblem.corrupted;
        return;
      }
      at += 2 + (b[at] | (b[at + 1] << 8));
    }
    String? name;
    if (flags & 8 != 0) {
      final end = b.indexOf(0, at);
      if (end < 0) {
        problem = ArchiveProblem.corrupted;
        return;
      }
      // Nazwa w nagłówku gz ma być w ISO-8859-1, ale gzip zapisuje bajty nazwy pliku
      // z systemu (dziś UTF-8): poprawny UTF-8 jako UTF-8, reszta jako ISO-8859-1.
      final raw = Uint8List.sublistView(
        b,
        at,
        math.min(end, at + _maxLongName),
      );
      try {
        name = utf8.decode(raw);
      } on FormatException {
        name = latin1.decode(raw);
      }
      at = end + 1;
    }
    if (flags & 16 != 0) {
      final end = b.indexOf(0, at);
      if (end < 0) {
        problem = ArchiveProblem.corrupted;
        return;
      }
      at = end + 1;
    }
    if (flags & 2 != 0) at += 2;
    if (at >= b.length) {
      problem = ArchiveProblem.corrupted;
      return;
    }
    final stream = _GzBlocks(
      const ZLibDecoder().decodeLazy(
        InputMemoryStream(Uint8List.sublistView(b, at)),
        raw: true,
      ),
    );
    final first = stream.peekBlock();
    if (first != null && _isTarHeader(first)) {
      kind = ArchiveKind.tarGz;
      yield* tar(stream);
      if (stream.limitReached) notices.add(ArchiveNotice.unpackLimit);
      return;
    }
    if (expectTar && first == null) {
      problem = ArchiveProblem.corrupted;
      return;
    }
    // Sam gz: jeden plik z nazwą z nagłówka i rozmiarem z jego końca.
    kind = ArchiveKind.gz;
    final size = ByteData.sublistView(
      b,
      b.length - 4,
    ).getUint32(0, Endian.little).toDouble();
    if (b.length > 0x7FFFFFFF || size < b.length / 1032) {
      notices.add(ArchiveNotice.gzSizeModulo);
    }
    add(
      name ?? _withoutGz(_fileName ?? ''),
      size,
      mtime == 0 ? double.nan : mtime * 1000.0,
      0,
    );
  }

  /// Nazwa pliku archiwum (dla gz bez nazwy w nagłówku).
  String? _fileName;

  /// Nazwy zip bez UTF-8 w stronie kodowej 852.
  bool _cp852 = false;

  static String _withoutGz(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.gz')) return name.substring(0, name.length - 3);
    return name.isEmpty ? '?' : name;
  }

  // tar.

  static int _octal(Uint8List h, int start, int length) {
    if (h[start] & 0x80 != 0) {
      // Zapis binarny (GNU, base-256) dla dużych wartości.
      var v = h[start] & 0x7F;
      for (var i = 1; i < length; i++) {
        v = v * 256 + h[start + i];
        if (v > 0x1FFFFFFFFFFFFF) return -1;
      }
      return v;
    }
    var v = 0;
    var any = false;
    for (var i = start; i < start + length; i++) {
      final c = h[i];
      if (c == 0 || (c == 0x20 && any)) break;
      if (c == 0x20) continue;
      if (c < 0x30 || c > 0x37) return -1;
      v = v * 8 + (c - 0x30);
      any = true;
    }
    return any ? v : 0;
  }

  /// Czas zmiany z nagłówka tar w milisekundach: ósemkowo albo binarnie (GNU, także
  /// ujemny sprzed 1970 w kodzie uzupełnień do dwóch); NaN, gdy pole jest błędne.
  static double _tarTime(Uint8List h) {
    if (h[136] != 0xFF) {
      final v = _octal(h, 136, 12);
      return v < 0 ? double.nan : v * 1000.0;
    }
    var v = 0;
    for (var i = 136; i < 148; i++) {
      v = v * 256 + (h[i] ^ 0xFF);
      if (v > 0x1FFFFFFFFFFFFF) return double.nan;
    }
    return -(v + 1) * 1000.0;
  }

  static bool _isTarHeader(Uint8List h) {
    if (h.length < 512) return false;
    var empty = true;
    for (var i = 0; i < 512; i++) {
      if (h[i] != 0) {
        empty = false;
        break;
      }
    }
    if (empty) return false;
    final stored = _octal(h, 148, 8);
    if (stored < 0) return false;
    var sum = 0;
    for (var i = 0; i < 512; i++) {
      sum += i >= 148 && i < 156 ? 0x20 : h[i];
    }
    return sum == stored;
  }

  static String _field(Uint8List h, int start, int length) {
    var end = start;
    while (end < start + length && h[end] != 0) {
      end++;
    }
    return utf8.decode(
      Uint8List.sublistView(h, start, end),
      allowMalformed: true,
    );
  }

  Iterable<ArchiveListing?> tar(_Blocks blocks) sync* {
    String? longName;
    String? paxPath;
    double? paxSize;
    double? paxTime;
    // Plik rzadki w pax (GNU.sparse.*): prawdziwy rozmiar, a nazwa z GNU.sparse.name.
    double? paxRealSize;
    var first = true;
    var count = 0;
    while (true) {
      final h = blocks.next();
      if (h == null) {
        if (first) problem = ArchiveProblem.corrupted;
        if (!blocks.cleanEnd) notices.add(ArchiveNotice.truncated);
        return;
      }
      if (h.every((c) => c == 0)) return;
      if (!_isTarHeader(h)) {
        if (first) {
          problem = ArchiveProblem.corrupted;
        } else {
          notices.add(ArchiveNotice.truncated);
        }
        return;
      }
      first = false;
      final type = h[156];
      var size = _octal(h, 124, 12);
      if (size < 0) {
        notices.add(ArchiveNotice.truncated);
        return;
      }
      if (paxSize != null && (type != 0x78 && type != 0x67)) {
        size = paxSize.toInt();
      }
      final padded = (size + 511) & ~511;
      // Nagłówki rozszerzone: dotyczą następnego wpisu.
      if (type == 0x4C || type == 0x78 || type == 0x67 || type == 0x4B) {
        if (size > (type == 0x78 || type == 0x67 ? 1 << 20 : _maxLongName)) {
          notices.add(ArchiveNotice.truncated);
          return;
        }
        final data = blocks.read(padded);
        if (data == null) {
          notices.add(ArchiveNotice.truncated);
          return;
        }
        final body = Uint8List.sublistView(data, 0, size);
        if (type == 0x4C) {
          longName = _field(body, 0, body.length);
        } else if (type == 0x78) {
          final pax = _pax(body);
          paxPath = pax['GNU.sparse.name'] ?? pax['path'] ?? paxPath;
          final real = double.tryParse(
            pax['GNU.sparse.realsize'] ?? pax['GNU.sparse.size'] ?? '',
          );
          if (real != null) paxRealSize = real;
          final s = double.tryParse(pax['size'] ?? '');
          if (s != null) paxSize = s;
          final t = double.tryParse(pax['mtime'] ?? '');
          if (t != null) paxTime = t * 1000;
        }
        continue;
      }
      // Plik rzadki GNU („S”): rozmiar w nagłówku to tylko zapisane fragmenty,
      // prawdziwy jest dalej, a dłuższa mapa fragmentów zajmuje bloki przed danymi.
      var shownSize = paxRealSize ?? size.toDouble();
      if (type == 0x53) {
        final real = _octal(h, 483, 12);
        if (real >= 0) shownSize = real.toDouble();
        var extended = h[482] != 0;
        while (extended) {
          final map = blocks.next();
          if (map == null) {
            notices.add(ArchiveNotice.truncated);
            return;
          }
          extended = map[504] != 0;
        }
      }
      final ustar = h[257] == 0x75 && h[262] == 0 && h[263] == 0x30;
      var name = _field(h, 0, 100);
      if (ustar) {
        final prefix = _field(h, 345, 155);
        if (prefix.isNotEmpty) name = '$prefix/$name';
      }
      name = paxPath ?? longName ?? name;
      // Zero to brak daty (jak w gz), nie 1 stycznia 1970; czas spoza zakresu dat
      // (pax „1e300”, „Infinity”) też.
      final rawTime = paxTime ?? _tarTime(h);
      final mtime = rawTime == 0 || !(rawTime.abs() <= _maxTime)
          ? double.nan
          : rawTime;
      var flags = 0;
      switch (type) {
        case 0x35:
          flags |= ArchiveFlag.folder;
        case 0x31 || 0x32:
          flags |= ArchiveFlag.link;
        case 0x33 || 0x34 || 0x36:
          flags |= ArchiveFlag.special;
      }
      if (name.endsWith('/') && type != 0x35 && size == 0) {
        flags |= ArchiveFlag.folder;
      }
      longName = null;
      paxPath = null;
      paxSize = null;
      paxTime = null;
      paxRealSize = null;
      final isData = flags & (ArchiveFlag.folder | ArchiveFlag.link) == 0;
      if (!add(name, isData ? shownSize : 0, mtime, flags)) return;
      // Dane wpisów specjalnych i linków nie są przechowywane (rozmiar 0).
      if (padded > 0 && !blocks.skip(padded)) {
        notices.add(ArchiveNotice.truncated);
        return;
      }
      if (++count % 1024 == 0) yield null;
    }
  }

  /// Rekordy pax `długość klucz=wartość\n`.
  static Map<String, String> _pax(Uint8List body) {
    final out = <String, String>{};
    var at = 0;
    while (at < body.length) {
      var space = at;
      while (space < body.length && body[space] != 0x20) {
        space++;
      }
      final length = int.tryParse(
        latin1.decode(Uint8List.sublistView(body, at, space)),
      );
      if (length == null || length <= 0 || at + length > body.length) break;
      final record = utf8.decode(
        Uint8List.sublistView(body, space + 1, at + length - 1),
        allowMalformed: true,
      );
      final eq = record.indexOf('=');
      if (eq > 0) out[record.substring(0, eq)] = record.substring(eq + 1);
      at += length;
    }
    return out;
  }

  // Drzewo.

  ArchiveListing result() {
    final problem = this.problem;
    if (problem != null) return ArchiveListing.failed(problem, kind);
    final names = <String>[''];
    final parents = <int>[-1];
    final flags = <int>[ArchiveFlag.folder];
    final sizes = <double>[0];
    final times = <double>[double.nan];
    final folders = <String, int>{};
    var unsafe = false;
    var encrypted = false;
    var used = 0;
    var parts = 0;
    var tooMany = false;

    int folder(int parent, String name, {required bool flagged}) {
      final key = '$parent\u0000$name';
      final known = folders[key];
      if (known != null) return known;
      final n = names.length;
      names.add(name);
      parents.add(parent);
      flags.add(
        ArchiveFlag.folder |
            ArchiveFlag.implicit |
            (flagged ? ArchiveFlag.unsafe : 0),
      );
      sizes.add(0);
      times.add(double.nan);
      folders[key] = n;
      return n;
    }

    for (final e in entries) {
      if (names.length >= ArchiveLimits.nodes) {
        tooMany = true;
        break;
      }
      final path = splitArchivePath(e.path);
      parts += path.segments.length;
      if (parts > ArchiveLimits.pathParts) {
        tooMany = true;
        break;
      }
      used++;
      if (path.segments.isEmpty) continue;
      var parent = 0;
      if (path.absolute != null) {
        parent = folder(0, path.absolute!, flagged: true);
        unsafe = true;
      }
      final isFolder = e.flags & ArchiveFlag.folder != 0;
      final last = path.segments.length - 1;
      for (var i = 0; i < last; i++) {
        final segment = path.segments[i];
        final bad = isUnsafeSegment(segment);
        if (bad) unsafe = true;
        parent = folder(parent, segment, flagged: bad);
      }
      final leaf = path.segments[last];
      final bad = isUnsafeSegment(leaf);
      if (bad) unsafe = true;
      if (e.flags & ArchiveFlag.encrypted != 0) encrypted = true;
      if (isFolder) {
        final n = folder(parent, leaf, flagged: bad);
        flags[n] &= ~ArchiveFlag.implicit;
        flags[n] |= e.flags & ~ArchiveFlag.folder;
        times[n] = e.time;
        continue;
      }
      names.add(leaf);
      parents.add(parent);
      flags.add(e.flags | (bad ? ArchiveFlag.unsafe : 0));
      sizes.add(e.size);
      times.add(e.time);
    }
    final count = names.length;
    final parentList = Int32List.fromList(parents);
    final flagList = Uint8List.fromList(flags);
    final sizeList = Float64List.fromList(sizes);
    final fileCounts = Int32List(count);
    // Rodzic zawsze przed dzieckiem: sumy od końca.
    for (var n = count - 1; n > 0; n--) {
      final p = parentList[n];
      fileCounts[p] += flagList[n] & ArchiveFlag.folder == 0
          ? 1
          : fileCounts[n];
      sizeList[p] += sizeList[n];
    }
    final depths = Int32List(count);
    for (var n = 1; n < count; n++) {
      depths[n] = depths[parentList[n]] + 1;
    }
    // Dzieci każdego folderu: foldery przed plikami, po nazwie.
    final childCounts = Int32List(count + 1);
    for (var n = 1; n < count; n++) {
      childCounts[parentList[n] + 1]++;
    }
    final childStart = Int32List(count + 1);
    for (var n = 0; n < count; n++) {
      childStart[n + 1] = childStart[n] + childCounts[n + 1];
    }
    final fill = Int32List.fromList(childStart);
    final children = Int32List(math.max(0, count - 1));
    for (var n = 1; n < count; n++) {
      children[fill[parentList[n]]++] = n;
    }
    final keys = [for (final name in names) name.toLowerCase()];
    for (var n = 0; n < count; n++) {
      final start = childStart[n];
      final end = childStart[n + 1];
      if (end - start < 2) continue;
      final slice = children.sublist(start, end)
        ..sort((a, b) {
          final fa = flagList[a] & ArchiveFlag.folder;
          final fb = flagList[b] & ArchiveFlag.folder;
          if (fa != fb) return fb - fa;
          final c = keys[a].compareTo(keys[b]);
          return c != 0 ? c : a - b;
        });
      children.setRange(start, end, slice);
    }
    return ArchiveListing(
      kind: kind,
      names: names,
      parents: parentList,
      flags: flagList,
      sizes: sizeList,
      times: Float64List.fromList(times),
      fileCounts: fileCounts,
      childStart: childStart,
      children: children,
      depths: depths,
      notices: {
        ...notices,
        if (tooMany) ArchiveNotice.tooManyEntries,
        if (unsafe) ArchiveNotice.unsafeNames,
        if (encrypted) ArchiveNotice.encrypted,
      },
      declaredEntries: declared,
      entryCount: used,
    );
  }
}

/// Bloki tar po 512 bajtów.
abstract class _Blocks {
  /// Następny blok; null na końcu danych.
  Uint8List? next();

  /// [count] bajtów (wielokrotność 512); null, gdy dane się skończyły.
  Uint8List? read(int count);

  /// Pomija [count] bajtów; false, gdy dane się skończyły.
  bool skip(int count);

  /// Dane skończyły się na granicy bloku (nie w środku nagłówka).
  bool get cleanEnd;
}

final class _MemoryBlocks implements _Blocks {
  _MemoryBlocks(this._bytes);

  final Uint8List _bytes;
  int _at = 0;

  @override
  bool cleanEnd = true;

  @override
  Uint8List? next() => read(512);

  @override
  Uint8List? read(int count) {
    if (_at + count > _bytes.length) {
      cleanEnd = _at == _bytes.length;
      _at = _bytes.length;
      return null;
    }
    final out = Uint8List.sublistView(_bytes, _at, _at + count);
    _at += count;
    return out;
  }

  @override
  bool skip(int count) {
    if (_at + count > _bytes.length) {
      _at = _bytes.length;
      return false;
    }
    _at += count;
    return true;
  }
}

/// Bloki z rozpakowywanego strumienia gz, z limitem rozpakowanych bajtów.
final class _GzBlocks implements _Blocks {
  _GzBlocks(this._input);

  final InputStream _input;
  final Uint8List _scratch = Uint8List(1 << 16);
  Uint8List? _peeked;
  int _total = 0;
  bool limitReached = false;

  @override
  bool cleanEnd = true;

  /// Pierwszy blok bez zużycia go (rozpoznanie tar w pliku `.gz`).
  Uint8List? peekBlock() => _peeked ??= _readExact(512);

  @override
  Uint8List? next() {
    final p = _peeked;
    if (p != null) {
      _peeked = null;
      return p;
    }
    return _readExact(512);
  }

  @override
  Uint8List? read(int count) => _readExact(count);

  Uint8List? _readExact(int count) {
    final out = Uint8List(count);
    var got = 0;
    while (got < count) {
      final n = _pull(out, got, count - got);
      if (n <= 0) {
        cleanEnd = got == 0;
        return null;
      }
      got += n;
    }
    return out;
  }

  int _pull(Uint8List into, int at, int count) {
    if (_total >= ArchiveLimits.unpacked) {
      limitReached = true;
      return 0;
    }
    final want = math.min(count, ArchiveLimits.unpacked - _total);
    int n;
    try {
      n = _input.readInto(into, at, want);
    } on Object {
      n = 0;
    }
    if (n > 0) _total += n;
    return n;
  }

  @override
  bool skip(int count) {
    var rest = count;
    while (rest > 0) {
      final n = _pull(_scratch, 0, math.min(rest, _scratch.length));
      if (n <= 0) return false;
      rest -= n;
    }
    return true;
  }
}
