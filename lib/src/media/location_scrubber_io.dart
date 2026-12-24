import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutchat/src/media/file_media_source.dart';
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
  IoLocationScrubber({this._root});

  final Directory? _root;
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
      final dir = await _base.createTemp('$cleanCopyPrefix$pid-');
      final target = '${dir.path}${Platform.pathSeparator}${_safe(name)}';
      final FileStripResult result;
      try {
        result = await Isolate.run(
          () => stripLocationFile(path, target, name: name, mimeType: mimeType),
        );
      } on Object {
        await _deleteDir(dir);
        rethrow;
      }
      switch (result.status) {
        case LocationStripStatus.unchanged:
          await _deleteDir(dir);
          return const LocationKept();
        case LocationStripStatus.failed:
          await _deleteDir(dir);
          return LocationNotRemoved(result.reason ?? '');
        case LocationStripStatus.cleaned:
          final copy = await fileMediaSource(target, mimeType: mimeType);
          return LocationRemoved(
            _Renamed(copy, name),
            result.found,
            copyPath: target,
          );
      }
    }
    final data = await _collect(source.openRead());
    final transfer = TransferableTypedData.fromList([data]);
    final result = await Isolate.run(() {
      final bytes = transfer.materialize().asUint8List();
      final stripped = stripLocationInMemory(
        bytes,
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
    return switch (result.$1) {
      LocationStripStatus.unchanged => const LocationKept(),
      LocationStripStatus.failed => LocationNotRemoved(result.$3 ?? ''),
      LocationStripStatus.cleaned => LocationRemoved(
        BytesMediaSource(
          name,
          result.$4!.materialize().asUint8List(),
          mimeType: mimeType,
        ),
        result.$2,
      ),
    };
  }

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

  static Future<void> _deleteDir(Directory dir) async {
    try {
      if (dir.existsSync()) await dir.delete(recursive: true);
    } on FileSystemException {
      // Sprzątnie start aplikacji.
    }
  }
}

/// Kopia pod nazwą oryginału (nazwa kopii na dysku mogła zostać poprawiona).
final class _Renamed implements DiskMediaSource {
  _Renamed(this._source, this.name);

  final MediaSource _source;

  @override
  final String name;

  @override
  String get path => (_source as DiskMediaSource).path;

  @override
  int get length => _source.length;

  @override
  String? get mimeType => _source.mimeType;

  @override
  Stream<List<int>> openRead() => _source.openRead();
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
