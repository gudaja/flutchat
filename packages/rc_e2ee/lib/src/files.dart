// Pliki szyfrowane (E2E-04): `encryptFile`, `uploadFiles.ts`, `processMessageUploads.ts` i
// `public/enc.js` klienta web 9.1.2. AES-CTR 256, licznik 16 B, `length: 64`, SHA-256 jawnego
// pliku w metadanych, nazwa na serwerze = SHA-256 nazwy.

import 'dart:async';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/src/client.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_e2ee/src/errors.dart';

/// Plik przygotowany do wysłania: zaszyfrowana treść i zaszyfrowane metadane.
final class E2eFileUpload {
  const E2eFileUpload({
    required this.uploadName,
    required this.length,
    required this.read,
    required this.fileContent,
    required this.sha256,
    required this.name,
    required this.mimeType,
    required this._key,
  });

  /// Nazwa wysyłana na serwer: SHA-256 (hex) prawdziwej nazwy.
  final String uploadName;

  /// Rozmiar szyfrogramu (równy rozmiarowi pliku: CTR nie dopełnia).
  final int length;

  /// Zaszyfrowana treść od początku przy każdym wywołaniu.
  final Stream<List<int>> Function() read;

  /// Zaszyfrowane metadane: `{type, typeGroup, name, encryption, hashes}`.
  final E2eEncryptedContent fileContent;

  /// SHA-256 (hex) jawnego pliku.
  final String sha256;
  final String name;
  final String mimeType;
  final FileKey _key;

  /// `{key: <JWK>, iv}`. Tajne: trafia tylko do szyfrowanej treści.
  Json get encryption => _key.encryption;

  @override
  String toString() => 'E2eFileUpload($length B)';
}

/// Klucz i skrót pliku z załącznika albo metadanych (`encryption`, `hashes.sha256`).
final class E2eFileSecret {
  const E2eFileSecret._(this._key, this.sha256);

  /// Z odszyfrowanego załącznika albo metadanych pliku. Brak albo zły klucz:
  /// [E2eFormatException].
  static Future<E2eFileSecret> fromJson(Json json) async {
    final key = await FileKey.fromEncryption(json['encryption']);
    final hash = switch (json['hashes']) {
      {'sha256': final String sha} when sha.isNotEmpty => sha.toLowerCase(),
      _ => null,
    };
    return E2eFileSecret._(key, hash);
  }

  final FileKey _key;

  /// Oczekiwany SHA-256 (hex) jawnego pliku; null w metadanych bez skrótu.
  final String? sha256;

  @override
  String toString() => 'E2eFileSecret(***)';
}

/// Szyfrowanie i odszyfrowanie plików w pokojach klienta [_client].
final class E2eFiles {
  E2eFiles(this._client, this._api);

  final E2eClient _client;
  final RcE2eApi _api;

  /// Szyfruje plik do wysłania. [read] daje jawną treść od początku przy każdym wywołaniu
  /// (czytana dwa razy: raz do skrótu, raz do szyfrowania w trakcie wysyłki).
  Future<E2eFileUpload> prepare(
    String rid, {
    required String name,
    required String mimeType,
    required int length,
    required Stream<List<int>> Function() read,
  }) async {
    if (!_client.settings.encryptFiles) {
      throw const E2eBlockedException(E2eBlockReason.filesDisabled);
    }
    final digest = hex(await sha256Stream(read()));
    final key = await FileKey.generate();
    final metadata = <String, Object?>{
      'type': mimeType,
      'typeGroup': mimeType.split('/').first,
      'name': name,
      'encryption': key.encryption,
      'hashes': {'sha256': digest},
    };
    final fileContent = await _client.encryptContent(rid, metadata);
    return E2eFileUpload(
      uploadName: await sha256HexOfText(name),
      length: length,
      read: () => key.encryptStream(read()),
      fileContent: fileContent,
      sha256: digest,
      name: name,
      mimeType: mimeType,
      key: key,
    );
  }

  /// Wysyła plik do pokoju szyfrowanego i tworzy wiadomość z [text]
  /// (`rooms.media` + `rooms.mediaConfirm`). Zwraca surową wiadomość.
  ///
  /// [imageDimensions] (`{width, height}`) i [description] (tekst alternatywny obrazu)
  /// trafiają do szyfrowanego załącznika.
  Future<Json> send(
    String rid, {
    required String name,
    required String mimeType,
    required int length,
    required Stream<List<int>> Function() read,
    String text = '',
    String? threadId,
    Json? imageDimensions,
    String? description,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    final upload = await prepare(
      rid,
      name: name,
      mimeType: mimeType,
      length: length,
      read: read,
    );
    final uploaded = await _api.uploadEncryptedMedia(
      rid,
      fileName: upload.uploadName,
      length: upload.length,
      read: upload.read,
      content: upload.fileContent,
      onProgress: onProgress,
      cancel: cancel,
    );
    final file = {
      '_id': uploaded.id,
      'name': name,
      'type': mimeType,
      'size': length,
      'format': fileExtension(name),
    };
    final content = await _client.encryptContent(rid, {
      'attachments': [
        fileAttachment(
          upload,
          url: uploaded.url,
          fileId: uploaded.id,
          imageDimensions: imageDimensions,
          description: description,
        ),
      ],
      'files': [file],
      'file': file,
      'msg': text,
    });
    return _api.confirmEncryptedMedia(
      rid,
      uploaded.id,
      content: content,
      fileContent: upload.fileContent,
      threadId: threadId,
    );
  }

  /// Odszyfrowane metadane pliku z listy plików pokoju (`content` w `groups.files`): prawdziwa
  /// nazwa, typ i klucz. Null, gdy się nie da.
  Future<Json?> decryptFileRecord(String rid, Json record) async {
    final content = E2eEncryptedContent.fromJson(record['content']);
    if (content == null) return null;
    return _client.decryptContent(rid, content);
  }
}

/// Załącznik pliku w szyfrowanej treści (`getAttachmentForFile`).
Json fileAttachment(
  E2eFileUpload upload, {
  required String url,
  required String fileId,
  Json? imageDimensions,
  String? description,
}) {
  final base = <String, Object?>{
    'title': upload.name,
    'type': 'file',
    'title_link': url,
    'title_link_download': true,
    'encryption': upload.encryption,
    'hashes': {'sha256': upload.sha256},
    'fileId': fileId,
  };
  final kind = RegExp(r'^(image|audio|video)/.+')
      .firstMatch(upload.mimeType)
      ?.group(1);
  if (kind == null) {
    return {
      ...base,
      'size': upload.length,
      'format': fileExtension(upload.name),
    };
  }
  return {
    ...base,
    '${kind}_url': url,
    '${kind}_type': upload.mimeType,
    '${kind}_size': upload.length,
    if (kind == 'image' && imageDimensions != null)
      'image_dimensions': imageDimensions,
    if (kind == 'image' && description != null) 'image_alt': description,
  };
}

/// Rozszerzenie jak `getFileExtension` klienta web: wielkimi literami, `file` gdy go nie ma.
String fileExtension(String name) {
  final parts = name.split('.');
  if (parts.length < 2 || (parts.first.isEmpty && parts.length == 2)) {
    return 'file';
  }
  final last = parts.last.toUpperCase();
  return last.isEmpty ? 'file' : last;
}

/// Odszyfrowuje plik strumieniowo. Na końcu sprawdza SHA-256: niezgodność albo błąd danych
/// kończy strumień [E2eFileIntegrityException].
///
/// **Bajty przed końcem strumienia nie są jeszcze sprawdzone** (CTR nie ma uwierzytelnienia).
/// Do pokazania pliku zapisz go tymczasowo i użyj dopiero po udanym końcu strumienia albo
/// użyj [decryptFileBytes].
Stream<Uint8List> decryptFileStream(
  Stream<List<int>> encrypted,
  E2eFileSecret secret,
) async* {
  final expected = secret.sha256;
  final hashInput = StreamController<List<int>>();
  final digest = expected == null ? null : sha256Stream(hashInput.stream);
  var finished = false;
  try {
    await for (final chunk in secret._key.decryptStream(encrypted)) {
      if (digest != null) hashInput.add(chunk);
      yield chunk;
    }
    finished = true;
  } on RcException {
    rethrow;
  } on Object {
    throw const E2eFileIntegrityException('uszkodzony plik');
  } finally {
    await hashInput.close();
    if (!finished) unawaited(digest?.then((_) {}, onError: (_) {}));
  }
  if (digest != null && hex(await digest) != expected) {
    throw const E2eFileIntegrityException('skrót pliku się nie zgadza');
  }
}

/// Odszyfrowuje cały plik w pamięci i sprawdza SHA-256 przed zwróceniem.
Future<Uint8List> decryptFileBytes(
  List<int> encrypted,
  E2eFileSecret secret,
) async {
  final Uint8List plain;
  try {
    plain = await secret._key.decryptBytes(encrypted);
  } on CryptoFailure {
    throw const E2eFileIntegrityException('uszkodzony plik');
  }
  final expected = secret.sha256;
  if (expected != null && hex(await sha256(plain)) != expected) {
    throw const E2eFileIntegrityException('skrót pliku się nie zgadza');
  }
  return plain;
}
