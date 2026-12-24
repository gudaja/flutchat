import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Dlaczego udostępnionego pliku nie skopiowano.
enum ShareSkipReason {
  /// Adres spoza `content://` albo od dostawcy tej aplikacji (mógłby wskazywać nasze pliki).
  forbidden,

  /// Większy niż limit kopiowania albo wolne miejsce.
  tooLarge,

  /// Nie dało się czytać (brak prawa, błąd aplikacji, która go podała).
  unreadable,

  /// Ponad limit plików w jednym udostępnieniu.
  tooMany,
}

/// Skopiowany plik z innej aplikacji: [path] w katalogu aplikacji, [name] już bezpieczna.
@immutable
final class SharedFile {
  const SharedFile({
    required this.path,
    required this.name,
    required this.size,
    this.mimeType,
  });

  final String path;
  final String name;
  final int size;

  /// Typ podany przez aplikację, jeśli ma poprawną postać; inaczej wynika z rozszerzenia.
  final String? mimeType;

  @override
  bool operator ==(Object other) =>
      other is SharedFile &&
      other.path == path &&
      other.name == name &&
      other.size == size &&
      other.mimeType == mimeType;

  @override
  int get hashCode => Object.hash(path, name, size, mimeType);

  @override
  String toString() => 'SharedFile($name, $size)';
}

/// Plik, którego nie da się wysłać, z bezpieczną nazwą (null, gdy nieznana).
@immutable
final class SkippedFile {
  const SkippedFile(this.reason, {this.name, this.size});

  final ShareSkipReason reason;
  final String? name;
  final int? size;

  @override
  bool operator ==(Object other) =>
      other is SkippedFile &&
      other.reason == reason &&
      other.name == name &&
      other.size == size;

  @override
  int get hashCode => Object.hash(reason, name, size);

  @override
  String toString() => 'SkippedFile(${reason.name}, $name)';
}

/// Jedno udostępnienie z innej aplikacji: tekst albo odnośnik i pliki.
@immutable
final class SharedBatch {
  const SharedBatch({
    required this.id,
    required this.dir,
    this.text,
    this.files = const [],
    this.skipped = const [],
  });

  /// `<czas w ms>-<uuid>`; czas mówi, kiedy paczka powstała (sprzątanie).
  final String id;

  /// Katalog kopii (usuwany, gdy paczka nie jest już potrzebna).
  final String dir;

  /// Tekst albo odnośnik; null, gdy go nie ma.
  final String? text;
  final List<SharedFile> files;
  final List<SkippedFile> skipped;

  bool get isEmpty => text == null && files.isEmpty && skipped.isEmpty;

  /// Kiedy paczka powstała; null, gdy [id] ma inną postać.
  DateTime? get createdAt => batchCreatedAt(id);

  SharedBatch copyWith({List<SharedFile>? files, List<SkippedFile>? skipped}) =>
      SharedBatch(
        id: id,
        dir: dir,
        text: text,
        files: files ?? this.files,
        skipped: skipped ?? this.skipped,
      );

  @override
  String toString() =>
      'SharedBatch($id, tekst: ${text != null}, pliki: ${files.length})';
}

final _batchId = RegExp(
  r'^(\d{1,16})-[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
);

/// Czas utworzenia paczki z jej identyfikatora; null, gdy to nie jest identyfikator paczki.
DateTime? batchCreatedAt(String id) {
  final match = _batchId.firstMatch(id);
  if (match == null) return null;
  return DateTime.fromMillisecondsSinceEpoch(
    int.parse(match.group(1)!),
    isUtc: true,
  );
}

/// Paczka z kanału Androida (`ShareInChannel.kt`). Kanał jest nasz, ale nazwy i typy pochodzą
/// z obcej aplikacji: nazwa przechodzi przez [safeFileName], typ przez [safeMimeType], a ścieżki
/// muszą leżeć w katalogu paczki pod [root]. Null, gdy dane nie mają oczekiwanej postaci.
SharedBatch? parseSharedBatch(Object? raw, {required String root}) {
  if (raw is! Map) return null;
  final id = raw['id'];
  final dir = raw['dir'];
  if (id is! String || batchCreatedAt(id) == null || dir != '$root/$id') {
    return null;
  }
  final files = <SharedFile>[];
  final skipped = <SkippedFile>[];
  final rawFiles = raw['files'];
  if (rawFiles is List) {
    for (final (index, file) in rawFiles.indexed) {
      if (file is! Map) continue;
      final path = file['path'];
      final size = file['size'];
      final mimeType = safeMimeType(_string(file['mimeType']));
      final name = safeFileName(_string(file['name']), mimeType: mimeType);
      if (path is! String || !_inside(path, dir as String) || size is! int) {
        skipped.add(SkippedFile(ShareSkipReason.unreadable, name: name));
        continue;
      }
      files.add(
        SharedFile(
          path: path,
          name: _unique(name, index, files),
          size: size,
          mimeType: mimeType,
        ),
      );
    }
  }
  final rawSkipped = raw['skipped'];
  if (rawSkipped is List) {
    for (final item in rawSkipped) {
      if (item is! Map) continue;
      final reason = ShareSkipReason.values
          .where((r) => r.name == item['reason'])
          .firstOrNull;
      final rawName = _string(item['name']);
      final size = item['size'];
      skipped.add(
        SkippedFile(
          reason ?? ShareSkipReason.unreadable,
          name: rawName == null ? null : safeFileName(rawName),
          size: size is int && size >= 0 ? size : null,
        ),
      );
    }
  }
  String? blankToNull(String? text) =>
      text == null || text.trim().isEmpty ? null : text;
  return SharedBatch(
    id: id,
    dir: dir as String,
    text:
        blankToNull(_string(raw['text'])) ??
        blankToNull(_string(raw['subject'])),
    files: files,
    skipped: skipped,
  );
}

String? _string(Object? value) => value is String ? value : null;

/// Ścieżka `<dir>/<n>/<plik>` bez `..` i pustych części.
bool _inside(String path, String dir) {
  if (!path.startsWith('$dir/')) return false;
  final rest = path.substring(dir.length + 1).split('/');
  return rest.length == 2 &&
      RegExp(r'^\d{1,4}$').hasMatch(rest[0]) &&
      rest[1].isNotEmpty &&
      rest[1] != '.' &&
      rest[1] != '..';
}

/// Dwa pliki o tej samej nazwie dostają numer, jak przy zapisie w systemie.
String _unique(String name, int index, List<SharedFile> files) {
  if (!files.any((f) => f.name == name)) return name;
  final dot = name.lastIndexOf('.');
  final base = dot > 0 ? name.substring(0, dot) : name;
  final extension = dot > 0 ? name.substring(dot) : '';
  return '$base (${index + 1})$extension';
}

/// Najdłuższa nazwa w bajtach UTF-8 (systemy plików mają limit 255).
const maxSharedNameBytes = 150;

/// Najdłuższe rozszerzenie, które zostaje przy skracaniu nazwy.
const _maxExtension = 16;

/// Znaki sterujące, sterujące kierunkiem pisma (np. „U+202E” odwraca `gpj.exe`) i znaki,
/// których nie przyjmuje część systemów plików.
final _unsafe = RegExp(
  '[\\x00-\\x1f\\x7f-\\x9f\\u061c\\u200b-\\u200f\\u202a-\\u202e\\u2066-\\u2069\\ufeff<>:"|?*]',
);

/// Bezpieczna nazwa pliku z nazwy podanej przez obcą aplikację.
///
/// Tylko ostatnia część ścieżki (`../../x` → `x`), bez znaków sterujących i zmieniających
/// kierunek pisma, bez kropek i spacji na początku i końcu (`..`, ukryte pliki), najwyżej
/// [maxSharedNameBytes] bajtów z zachowanym rozszerzeniem. Pusta nazwa to `file`; brak
/// rozszerzenia uzupełnia typ [mimeType], jeśli jest znany.
String safeFileName(String? raw, {String? mimeType}) {
  var name = raw ?? '';
  name = name
      .split(RegExp(r'[/\\]'))
      .lastWhere((part) => part.trim().isNotEmpty, orElse: () => '');
  name = name
      .replaceAll(_unsafe, '_')
      .replaceAll(RegExp(r'^[\s.]+|[\s.]+$'), '')
      .replaceAll(RegExp(r'_+'), '_');
  if (name.isEmpty || name == '_') name = 'file';
  final dot = name.lastIndexOf('.');
  var extension = dot > 0 ? name.substring(dot + 1) : '';
  var base = dot > 0 ? name.substring(0, dot) : name;
  if (extension.isEmpty ||
      extension.length > _maxExtension ||
      extension.contains(' ')) {
    base = name;
    extension = _extensionFor(mimeType) ?? '';
  }
  final suffix = extension.isEmpty ? '' : '.$extension';
  final room = maxSharedNameBytes - utf8.encode(suffix).length;
  base = _truncateUtf8(base, room).replaceAll(RegExp(r'[\s.]+$'), '');
  if (base.isEmpty) base = 'file';
  return '$base$suffix';
}

/// Najdłuższy początek [text], który ma najwyżej [bytes] bajtów UTF-8, bez rozcinania znaku.
String _truncateUtf8(String text, int bytes) {
  if (utf8.encode(text).length <= bytes) return text;
  final out = StringBuffer();
  var used = 0;
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final size = utf8.encode(char).length;
    if (used + size > bytes) break;
    out.write(char);
    used += size;
  }
  return out.toString();
}

final _mimeType = RegExp(
  r'^[a-z0-9][a-z0-9!#$&^_.+\-]{0,63}/[a-z0-9][a-z0-9!#$&^_.+\-]{0,126}$',
);

/// Typ MIME w postaci `typ/podtyp` (małe litery, bez parametrów); null dla innej postaci
/// i dla wzorców (`image/*`).
String? safeMimeType(String? raw) {
  if (raw == null) return null;
  final type = raw.split(';').first.trim().toLowerCase();
  return _mimeType.hasMatch(type) ? type : null;
}

/// Rozszerzenie dla częstych typów, gdy aplikacja nie podała nazwy z rozszerzeniem.
String? _extensionFor(String? mimeType) => switch (mimeType) {
  'image/jpeg' => 'jpg',
  'image/png' => 'png',
  'image/gif' => 'gif',
  'image/webp' => 'webp',
  'image/heic' => 'heic',
  'image/heif' => 'heif',
  'image/bmp' => 'bmp',
  'image/svg+xml' => 'svg',
  'video/mp4' => 'mp4',
  'video/quicktime' => 'mov',
  'video/webm' => 'webm',
  'video/3gpp' => '3gp',
  'video/x-matroska' => 'mkv',
  'audio/mpeg' => 'mp3',
  'audio/mp4' => 'm4a',
  'audio/aac' => 'aac',
  'audio/ogg' => 'ogg',
  'audio/opus' => 'opus',
  'audio/wav' || 'audio/x-wav' => 'wav',
  'audio/webm' => 'weba',
  'application/pdf' => 'pdf',
  'application/zip' => 'zip',
  'application/json' => 'json',
  'text/plain' => 'txt',
  'text/html' => 'html',
  'text/csv' => 'csv',
  'text/x-vcard' || 'text/vcard' => 'vcf',
  'text/calendar' => 'ics',
  'application/msword' => 'doc',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document' =>
    'docx',
  'application/vnd.ms-excel' => 'xls',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' => 'xlsx',
  'application/vnd.ms-powerpoint' => 'ppt',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation' =>
    'pptx',
  'application/vnd.oasis.opendocument.text' => 'odt',
  'application/vnd.android.package-archive' => 'apk',
  _ => null,
};
