import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/media/location/location_strip.dart';

/// Wynik usuwania położenia z pliku na dysku (do przesłania między wątkami).
final class FileStripResult {
  FileStripResult(this.status, this.found, [this.reason]);

  final LocationStripStatus status;
  final Set<LocationKind> found;
  final String? reason;
}

/// Usuwa położenie z pliku [path], zapisując kopię do [target]; oryginału nigdy nie zmienia.
/// Czyta i zapisuje kawałkami, więc duży film nie trafia do pamięci. Dla
/// [LocationStripStatus.cleaned] kopia jest w [target]; w pozostałych przypadkach [target]
/// nie istnieje. Synchroniczne: wołać w osobnym wątku (`Isolate.run`).
FileStripResult stripLocationFile(
  String path,
  String target, {
  String name = '',
  String? mimeType,
}) {
  final file = File(path).openSync();
  try {
    final src = FileBytes(file, file.lengthSync());
    final plan = planLocationRemoval(src, name: name, mimeType: mimeType);
    if (!plan.isMedia) {
      return FileStripResult(LocationStripStatus.unchanged, const {});
    }
    if (plan.problems.isNotEmpty) {
      return FileStripResult(
        LocationStripStatus.failed,
        plan.found,
        plan.problems.first,
      );
    }
    if (plan.patches.isEmpty) {
      return _scanOnly(src, plan.benign)
          ? FileStripResult(
              LocationStripStatus.failed,
              plan.found,
              'ślad położenia w nieznanym miejscu',
            )
          : FileStripResult(LocationStripStatus.unchanged, const {});
    }
    final (changed, leftover) = _copyWithPatches(
      src,
      plan.patches,
      target,
      plan.benign,
    );
    if (!changed || leftover) {
      _delete(target);
      if (leftover) {
        return FileStripResult(
          LocationStripStatus.failed,
          plan.found,
          changed ? 'ślad położenia po usunięciu' : 'ślad położenia',
        );
      }
      return FileStripResult(LocationStripStatus.unchanged, const {});
    }
    return FileStripResult(LocationStripStatus.cleaned, plan.found);
  } on Object {
    _delete(target);
    rethrow;
  } finally {
    file.closeSync();
  }
}

const _block = 1024 * 1024;

bool _scanOnly(FileBytes src, List<(int, int)> benign) {
  final scanner = LocationScanner(ignore: benign);
  for (var at = 0; at < src.length && !scanner.found; at += _block) {
    scanner.add(src.readFresh(at, _block));
  }
  return scanner.found;
}

/// Kopia z naniesionymi zmianami; zwraca, czy coś się zmieniło i czy w wyniku został ślad
/// położenia.
(bool, bool) _copyWithPatches(
  FileBytes src,
  List<Patch> patches,
  String target,
  List<(int, int)> benign,
) {
  final out = File(target).openSync(mode: FileMode.writeOnly);
  final scanner = LocationScanner(ignore: benign);
  var changed = false;
  var first = 0;
  try {
    for (var at = 0; at < src.length; at += _block) {
      final chunk = src.readFresh(at, _block);
      final chunkEnd = at + chunk.length;
      while (first < patches.length && patches[first].end <= at) {
        first++;
      }
      for (var i = first; i < patches.length; i++) {
        final patch = patches[i];
        if (patch.offset >= chunkEnd) break;
        if (!changed && patch.differs(chunk, at)) changed = true;
        patch.applyTo(chunk, at);
      }
      scanner.add(chunk);
      out.writeFromSync(chunk);
    }
    out.flushSync();
  } finally {
    out.closeSync();
  }
  return (changed, scanner.found);
}

void _delete(String path) {
  try {
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
  } on FileSystemException {
    // Sprzątnie katalog właściciel kopii.
  }
}

/// Plik na dysku do odczytu w dowolnym miejscu, z pamięcią ostatnio czytanego bloku
/// (parsery czytają wiele małych nagłówków obok siebie).
final class FileBytes implements RandomBytes {
  FileBytes(this._file, this.length);

  final RandomAccessFile _file;

  @override
  final int length;

  static const _cacheSize = 64 * 1024;
  int _cacheStart = -1;
  Uint8List _cache = Uint8List(0);

  @override
  Uint8List read(int offset, int count) {
    if (offset < 0 || count <= 0 || offset >= length) return Uint8List(0);
    final want = count > length - offset ? length - offset : count;
    if (_cacheStart >= 0 &&
        offset >= _cacheStart &&
        offset + want <= _cacheStart + _cache.length) {
      return Uint8List.sublistView(
        _cache,
        offset - _cacheStart,
        offset - _cacheStart + want,
      );
    }
    if (want <= _cacheSize) {
      _cache = readFresh(offset, _cacheSize);
      _cacheStart = offset;
      return Uint8List.sublistView(_cache, 0, want);
    }
    return readFresh(offset, want);
  }

  /// Nowy bufor (można go zmieniać) z [count] bajtami od [offset].
  Uint8List readFresh(int offset, int count) {
    if (offset >= length) return Uint8List(0);
    final want = count > length - offset ? length - offset : count;
    _file.setPositionSync(offset);
    final data = Uint8List(want);
    var got = 0;
    while (got < want) {
      final n = _file.readIntoSync(data, got, want);
      if (n <= 0) break;
      got += n;
    }
    return got == want ? data : Uint8List.sublistView(data, 0, got);
  }
}
