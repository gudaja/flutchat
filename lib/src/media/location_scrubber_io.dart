import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutchat/src/media/location/location_strip.dart';
import 'package:flutchat/src/media/location/location_strip_io.dart';
import 'package:flutchat/src/media/location_scrubber.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/temp_files_io.dart' show captureTempPrefix;

/// Początek nazwy katalogu z kopią bez położenia. Zaczyna się jak katalog pliku z aparatu,
/// więc kopię usuwa to samo co zdjęcie z aparatu (`discardCapturedFile`: po wysłaniu,
/// usunięciu z listy i wylogowaniu; `sweepCapturedFiles` przy starcie). Numer procesu
/// pozwala od razu usunąć kopie po poprzednich uruchomieniach.
const cleanCopyPrefix = '${captureTempPrefix}clean-';

LocationScrubber defaultLocationScrubber() => IoLocationScrubber();

/// Usuwanie położenia poza wątkiem interfejsu (`Isolate.run`): plik z dysku czytany
/// i zapisywany kawałkami do kopii w katalogu tymczasowym, plik w pamięci (schowek) w pamięci.
final class IoLocationScrubber implements LocationScrubber {
  IoLocationScrubber({this._root, this.inlineLimit = 256 * 1024});

  final Directory? _root;

  /// Pliki do tej wielkości przetwarzane od razu, bez osobnego wątku: to ułamek milisekundy
  /// (kilka nagłówków), a uruchomienie wątku trwa dłużej.
  final int inlineLimit;
  static bool _swept = false;

  Directory get _base => _root ?? Directory.systemTemp;

  @override
  Future<LocationScrubResult> scrub(MediaSource source) async {
    if (!_swept && _root == null) {
      _swept = true;
      unawaited(sweepCleanCopies());
    }
    final name = source.name;
    final mimeType = source.mimeType;
    if (source is DiskMediaSource) {
      final path = source.path;
      final sep = Platform.pathSeparator;
      Directory? dir;
      try {
        dir = _base.createTempSync('$cleanCopyPrefix$pid-');
      } on FileSystemException {
        // Brak miejsca albo dostępu: plik bez położenia i tak może iść bez zmian (kopia nie
        // jest potrzebna); dopiero zapis kopii do tej ścieżki się nie uda i zatrzyma plik.
        dir = null;
      }
      final target = dir == null
          ? '${_base.path}$sep$cleanCopyPrefix$pid-brak$sep${_safe(name)}'
          : '${dir.path}$sep${_safe(name)}';
      FileStripResult run() =>
          stripLocationFile(path, target, name: name, mimeType: mimeType);
      final FileStripResult result;
      try {
        result = source.length <= inlineLimit ? run() : await Isolate.run(run);
      } on Object {
        if (dir != null) _deleteDir(dir);
        rethrow;
      }
      if (dir != null && result.status != LocationStripStatus.cleaned) {
        _deleteDir(dir);
      }
      return switch (result.status) {
        LocationStripStatus.unchanged => const LocationKept(),
        LocationStripStatus.failed => LocationNotRemoved(result.reason ?? ''),
        LocationStripStatus.cleaned => LocationRemoved(
          _CopySource(File(target), name, mimeType),
          result.found,
          copyPath: target,
        ),
      };
    }
    final data = await _collect(source.openRead());
    if (data.length <= inlineLimit) {
      return _fromMemory(
        stripLocationInMemory(data, name: name, mimeType: mimeType),
        name,
        mimeType,
      );
    }
    final transfer = TransferableTypedData.fromList([data]);
    final result = await Isolate.run(() {
      final stripped = stripLocationInMemory(
        transfer.materialize().asUint8List(),
        name: name,
        mimeType: mimeType,
      );
      final out = stripped.bytes;
      return (
        stripped.status,
        stripped.found,
        stripped.reason,
        out == null ? null : TransferableTypedData.fromList([out]),
      );
    });
    return _fromMemory(
      MemoryStripResult(
        result.$1,
        result.$2,
        result.$4?.materialize().asUint8List(),
        result.$3,
      ),
      name,
      mimeType,
    );
  }

  static LocationScrubResult _fromMemory(
    MemoryStripResult result,
    String name,
    String? mimeType,
  ) => switch (result.status) {
    LocationStripStatus.unchanged => const LocationKept(),
    LocationStripStatus.failed => LocationNotRemoved(result.reason ?? ''),
    LocationStripStatus.cleaned => LocationRemoved(
      BytesMediaSource(name, result.bytes!, mimeType: mimeType),
      result.found,
    ),
  };

  static String _safe(String name) {
    final cleaned = name.replaceAll(RegExp(r'[/\\\x00]'), '_');
    return cleaned.isEmpty || cleaned == '.' || cleaned == '..'
        ? 'plik'
        : cleaned;
  }

  static Future<Uint8List> _collect(Stream<List<int>> stream) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  static void _deleteDir(Directory dir) {
    try {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Sprzątnie start aplikacji.
    }
  }
}

/// Kopia bez położenia na dysku, pod nazwą oryginału (nazwa kopii mogła zostać poprawiona).
final class _CopySource implements DiskMediaSource {
  _CopySource(this._file, this.name, this.mimeType)
    : length = _file.lengthSync();

  final File _file;

  @override
  final String name;

  @override
  final String? mimeType;

  @override
  final int length;

  @override
  String get path => _file.path;

  @override
  Stream<List<int>> openRead() => _file.openRead();
}

/// Usuwa kopie bez położenia zostawione przez wcześniejsze uruchomienia (po awarii albo
/// zabiciu procesu). Katalogi działającego procesu zostają.
Future<int> sweepCleanCopies({
  Directory? root,
  bool Function(int pid)? isRunning,
}) async {
  final running = isRunning ?? _running;
  var removed = 0;
  try {
    await for (final entity in (root ?? Directory.systemTemp).list()) {
      if (entity is! Directory) continue;
      final name = entity.uri.pathSegments.lastWhere(
        (s) => s.isNotEmpty,
        orElse: () => '',
      );
      if (!name.startsWith(cleanCopyPrefix)) continue;
      final owner = int.tryParse(
        name.substring(cleanCopyPrefix.length).split('-').first,
      );
      if (owner == pid || (owner != null && running(owner))) continue;
      try {
        await entity.delete(recursive: true);
        removed++;
      } on FileSystemException {
        continue;
      }
    }
  } on FileSystemException {
    return removed;
  }
  return removed;
}

bool _running(int pid) =>
    Directory('/proc/self').existsSync() &&
    Directory('/proc/$pid').existsSync();
