import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/server.dart';

/// Plik wgrany przez `rooms.media`, jeszcze bez wiadomości (tymczasowy: serwer usuwa go po
/// 24 h bez potwierdzenia).
final class UploadedFile {
  const UploadedFile({required this.id, required this.url, this.serverTime});

  final String id;

  /// Ścieżka względna wobec serwera, np. `/file-upload/<id>/<nazwa>`.
  final String url;

  /// Czas serwera z odpowiedzi (nagłówek `Date`, dokładność do sekundy). Wiadomość z tym plikiem
  /// nie może mieć wcześniejszego `_updatedAt`, więc od tej chwili szuka się jej po niepewnym
  /// potwierdzeniu. Null, gdy nagłówka nie ma (np. przeglądarka go nie udostępnia).
  final DateTime? serverTime;

  @override
  String toString() => 'UploadedFile($id)';
}

/// Własne emoji serwera (`emoji-custom.list`).
final class CustomEmoji {
  const CustomEmoji({
    required this.id,
    required this.name,
    required this.extension,
    this.aliases = const [],
    this.etag,
    this.updatedAt,
  });

  /// Null, gdy wartości nie da się odczytać (brak `_id`, nazwy albo rozszerzenia).
  static CustomEmoji? fromJson(Json json) {
    final id = json['_id'];
    final name = json['name'];
    final extension = json['extension'];
    if (id is! String || name is! String || extension is! String) return null;
    if (id.isEmpty || name.isEmpty || extension.isEmpty) return null;
    return CustomEmoji(
      id: id,
      name: name,
      extension: extension,
      aliases: [
        for (final alias in json['aliases'] as List<Object?>? ?? const [])
          if (alias is String && alias.isNotEmpty) alias,
      ],
      etag: switch (json['etag']) {
        final String etag when etag.isNotEmpty => etag,
        _ => null,
      },
      updatedAt: parseRcDate(json['_updatedAt']),
    );
  }

  final String id;

  /// Kod bez dwukropków, np. `parrot`.
  final String name;
  final List<String> aliases;

  /// Rozszerzenie pliku obrazka, np. `png`, `gif`.
  final String extension;

  /// Wersja obrazka: zmienia się po podmianie pliku.
  final String? etag;
  final DateTime? updatedAt;

  /// Nazwa i aliasy: wszystkie kody, pod którymi emoji jest dostępne.
  List<String> get codes => [name, ...aliases];

  Json toJson() => {
    '_id': id,
    'name': name,
    'aliases': aliases,
    'extension': extension,
    'etag': ?etag,
    '_updatedAt': ?updatedAt?.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is CustomEmoji &&
      other.id == id &&
      other.name == name &&
      other.extension == extension &&
      other.etag == etag &&
      other.updatedAt == updatedAt &&
      _sameList(other.aliases, aliases);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    extension,
    etag,
    updatedAt,
    Object.hashAll(aliases),
  );

  @override
  String toString() => 'CustomEmoji(:$name:)';
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Zmiany własnych emoji od podanego czasu.
///
/// `latest` to największy czas serwera ze zmian (zmiana albo usunięcie); null, gdy zmian nie było.
typedef CustomEmojiChanges = ({
  List<CustomEmoji> updated,
  List<String> removedIds,
  DateTime? latest,
});

/// Dlaczego pliku nie wolno wysłać.
enum UploadRejection {
  /// Wysyłanie plików jest wyłączone na serwerze (`FileUpload_Enabled`).
  disabled,

  /// Wysyłanie plików w rozmowach bezpośrednich jest wyłączone (`FileUpload_Enabled_Direct`).
  disabledInDirect,

  /// Pusty plik (serwer i klient web takich nie przyjmują).
  empty,

  /// Plik większy niż `FileUpload_MaxFileSize`.
  tooLarge,

  /// Typ na czarnej liście albo spoza białej listy.
  typeNotAllowed,
}

/// Zasady wysyłania plików z ustawień publicznych serwera. Sprawdzane przed wysłaniem, żeby nie
/// przesyłać pliku, który serwer i tak odrzuci (te same reguły co w kliencie web).
final class FileUploadRules {
  const FileUploadRules({
    this.enabled = true,
    this.enabledInDirect = true,
    this.maxFileSize = -1,
    this.whiteList = const [],
    this.blackList = const [],
  });

  factory FileUploadRules.fromSettings(ServerSettings settings) =>
      FileUploadRules(
        enabled: settings.flag('FileUpload_Enabled', orElse: true),
        enabledInDirect: settings.flag(
          'FileUpload_Enabled_Direct',
          orElse: true,
        ),
        maxFileSize: settings.maxFileSize,
        whiteList: _typeList(settings.text('FileUpload_MediaTypeWhiteList')),
        blackList: _typeList(settings.text('FileUpload_MediaTypeBlackList')),
      );

  final bool enabled;
  final bool enabledInDirect;

  /// Największy rozmiar w bajtach; ujemny oznacza brak limitu.
  final int maxFileSize;

  /// Dozwolone typy MIME (`image/png`, `image/*`); pusta lista dopuszcza każdy.
  final List<String> whiteList;

  /// Zabronione typy MIME, z tymi samymi symbolami wieloznacznymi.
  final List<String> blackList;

  /// Null, gdy plik wolno wysłać.
  ///
  /// Typ jak na serwerze ([effectiveMimeType]): podany przez źródło pliku, a gdy go nie ma albo
  /// to `application/octet-stream`, wynikający z rozszerzenia [fileName]. Rozmiar jak w kliencie
  /// web: pusty plik jest odrzucany, ujemny limit oznacza brak limitu, a zerowy odrzuca każdy plik.
  UploadRejection? check({
    required String fileName,
    required int size,
    String? mimeType,
    bool direct = false,
  }) {
    if (!enabled) return UploadRejection.disabled;
    if (direct && !enabledInDirect) return UploadRejection.disabledInDirect;
    if (size <= 0) return UploadRejection.empty;
    if (maxFileSize > -1 && size > maxFileSize) return UploadRejection.tooLarge;
    if (!isTypeAllowed(effectiveMimeType(fileName, mimeType))) {
      return UploadRejection.typeNotAllowed;
    }
    return null;
  }

  /// Czarna lista ma pierwszeństwo; `image/*` obejmuje każdy typ `image/…`.
  bool isTypeAllowed(String mimeType) {
    final type = mimeType.toLowerCase();
    if (_onList(type, blackList)) return false;
    return whiteList.isEmpty || _onList(type, whiteList);
  }

  static bool _onList(String type, List<String> list) {
    if (list.contains(type)) return true;
    final slash = type.indexOf('/');
    if (slash <= 0) return false;
    return list.contains('${type.substring(0, slash)}/*');
  }

  /// Lista po przecinkach; `*` (jak pusta) to brak ograniczeń.
  static List<String> _typeList(String value) => [
    for (final item in value.split(','))
      if (item.trim().isNotEmpty && item.trim() != '*')
        item.trim().toLowerCase(),
  ];
}

/// Typ MIME pliku tak, jak ustala go serwer (`getMimeType`): podany, a gdy go nie ma albo to
/// `application/octet-stream`, z rozszerzenia nazwy, a w końcu `application/octet-stream`.
String effectiveMimeType(String fileName, String? mimeType) {
  final given = mimeType?.split(';').first.trim().toLowerCase();
  // Typ bez podtypu albo ze spacją (np. `image`, `a/b c`) nie nadaje się do nagłówka.
  if (given != null &&
      given != _octetStream &&
      _mimeTypePattern.hasMatch(given)) {
    return given;
  }
  return mimeTypeForFileName(fileName) ?? _octetStream;
}

const _octetStream = 'application/octet-stream';

/// `typ/podtyp` ze znaków dozwolonych w tokenie HTTP (RFC 9110).
final _mimeTypePattern = RegExp(r"^[\w!#$%&'*+.^`|~-]+/[\w!#$%&'*+.^`|~-]+$");

/// Typ MIME z rozszerzenia nazwy pliku; null dla nieznanego.
String? mimeTypeForFileName(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot < 0 || dot == fileName.length - 1) return null;
  return _mimeTypes[fileName.substring(dot + 1).toLowerCase()];
}

const _mimeTypes = {
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'bmp': 'image/bmp',
  'svg': 'image/svg+xml',
  'heic': 'image/heic',
  'heif': 'image/heif',
  'avif': 'image/avif',
  'ico': 'image/x-icon',
  'tif': 'image/tiff',
  'tiff': 'image/tiff',
  'mp3': 'audio/mpeg',
  'm4a': 'audio/mp4',
  'aac': 'audio/aac',
  'ogg': 'audio/ogg',
  'oga': 'audio/ogg',
  'opus': 'audio/opus',
  'wav': 'audio/wav',
  'weba': 'audio/webm',
  'flac': 'audio/flac',
  'mp4': 'video/mp4',
  'm4v': 'video/mp4',
  'mov': 'video/quicktime',
  'webm': 'video/webm',
  'mkv': 'video/x-matroska',
  'avi': 'video/x-msvideo',
  'ogv': 'video/ogg',
  '3gp': 'video/3gpp',
  'txt': 'text/plain',
  'log': 'text/plain',
  'md': 'text/markdown',
  'csv': 'text/csv',
  'html': 'text/html',
  'htm': 'text/html',
  'css': 'text/css',
  'js': 'text/javascript',
  'json': 'application/json',
  'xml': 'application/xml',
  'pdf': 'application/pdf',
  'zip': 'application/zip',
  'gz': 'application/gzip',
  'tar': 'application/x-tar',
  '7z': 'application/x-7z-compressed',
  'rar': 'application/vnd.rar',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'odt': 'application/vnd.oasis.opendocument.text',
  'ods': 'application/vnd.oasis.opendocument.spreadsheet',
  'odp': 'application/vnd.oasis.opendocument.presentation',
  'rtf': 'application/rtf',
  'apk': 'application/vnd.android.package-archive',
};
