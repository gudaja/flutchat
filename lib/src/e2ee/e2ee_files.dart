import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart' show sendBlockReason;
import 'package:rc_e2ee/rc_e2ee.dart';

/// Plik przygotowany do wysłania do pokoju szyfrowanego (szyfrogram i zaszyfrowane
/// metadane). Kolejka go nie zagląda: przekazuje go z powrotem do [UploadEncryption], które go
/// utworzyło, do przesłania i potwierdzenia (także przy ponowieniu niepewnego).
abstract interface class EncryptedUpload {}

final class _E2eUpload implements EncryptedUpload {
  const _E2eUpload(this.file, this.imageSize);

  final E2eFileUpload file;

  /// Wymiary obrazu do `image_dimensions` (serwer nie zobaczy ich w szyfrogramie).
  final ImageSize? imageSize;

  @override
  String toString() => 'EncryptedUpload(${file.length} B)';
}

/// Szyfrowanie plików w kolejce wysyłek (`UploadManager`).
abstract interface class UploadEncryption {
  /// Null: pokój nie wymaga szyfrowania, plik idzie zwykłą wysyłką. Pokój szyfrowany bez
  /// gotowego klucza albo z wyłączonym szyfrowaniem plików: [RcE2eBlockedException].
  Future<EncryptedUpload?> prepare(
    String rid, {
    required String name,
    required String mimeType,
    required int length,
    required Stream<List<int>> Function() read,
  });

  /// Przesyła szyfrogram (`rooms.media` z nazwą = skrót prawdziwej nazwy).
  Future<UploadedFile> upload(
    String rid,
    EncryptedUpload upload, {
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  });

  /// Tworzy wiadomość z plikiem (`rooms.mediaConfirm` z zaszyfrowaną treścią). [text]
  /// i [description] są tylko w szyfrogramie.
  Future<Message> confirm(
    String rid,
    EncryptedUpload upload,
    UploadedFile uploaded, {
    String? text,
    String? description,
    String? threadId,
  });
}

/// Szerokość i wysokość obrazu w pikselach.
typedef ImageSize = ({int width, int height});

/// Odczytuje wymiary obrazu z jego bajtów; null, gdy to nie obraz albo jest za duży.
typedef ImageSizeReader = Future<ImageSize?> Function(
  int length,
  Stream<List<int>> Function() read,
);

/// Największy obraz, którego wymiary czytamy przy wysyłce do pokoju szyfrowanego.
const maxImageSizeProbe = 32 * 1024 * 1024;

/// Wymiary obrazu z nagłówka (`ImageDescriptor`, bez dekodowania pikseli), jak
/// `getHeightAndWidthFromDataUrl` klienta web: po obrocie z orientacji EXIF, bo tak obraz
/// pokaże przeglądarka (dekoder silnika podaje je już po obrocie, NAP-27).
///
/// Na web `ImageDescriptor.encoded` nie zna wymiarów (`UnsupportedError`), więc tam, albo
/// z [decode], obraz dekoduje przeglądarka (kodek), która też uwzględnia obrót.
Future<ImageSize?> readImageSize(
  int length,
  Stream<List<int>> Function() read, {
  bool decode = kIsWeb,
}) async {
  if (length > maxImageSizeProbe) return null;
  try {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in read()) {
      bytes.add(chunk);
      if (bytes.length > maxImageSizeProbe) return null;
    }
    final data = bytes.takeBytes();
    final size = decode ? await _decodedSize(data) : await _headerSize(data);
    return size.width > 0 && size.height > 0 ? size : null;
  } on Object {
    return null;
  }
}

Future<ImageSize> _headerSize(Uint8List data) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(data);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final size = (width: descriptor.width, height: descriptor.height);
    descriptor.dispose();
    return size;
  } finally {
    buffer.dispose();
  }
}

Future<ImageSize> _decodedSize(Uint8List data) async {
  final codec = await ui.instantiateImageCodec(data);
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final size = (width: image.width, height: image.height);
    image.dispose();
    return size;
  } finally {
    codec.dispose();
  }
}

/// [UploadEncryption] na kliencie E2EE konta.
final class E2eUploadEncryption implements UploadEncryption {
  E2eUploadEncryption(
    this._client,
    this._api, {
    required this._transform,
    this._imageSize = readImageSize,
  }) : _files = E2eFiles(_client, _api);

  final E2eClient _client;
  final RcE2eApi _api;
  final MessagesTransform _transform;
  final E2eFiles _files;
  final ImageSizeReader _imageSize;

  @override
  Future<EncryptedUpload?> prepare(
    String rid, {
    required String name,
    required String mimeType,
    required int length,
    required Stream<List<int>> Function() read,
  }) async {
    // Ta sama decyzja co dla tekstu (pokój, klucz, porzucone szyfrowanie).
    switch (await _client.prepareText(rid, '')) {
      case E2eSendPlain() when _clientNotRunning(rid):
        // Tekst chroni zamiar szyfrowania zapisany w kolejce, plik nie ma takiej kopii:
        // pokój zapisany jako szyfrowany czeka, aż klient E2EE ruszy.
        throw const RcE2eBlockedException(E2eSendBlockReason.notReady);
      case E2eSendPlain():
        return null;
      case E2eSendBlocked(:final reason):
        throw RcE2eBlockedException(sendBlockReason(reason));
      case E2eSendEncrypted():
    }
    try {
      return _E2eUpload(
        await _files.prepare(
          rid,
          name: name,
          mimeType: mimeType,
          length: length,
          read: read,
        ),
        // Bez wymiarów klient web rysuje obraz w złych proporcjach.
        mimeType.startsWith('image/') ? await _imageSize(length, read) : null,
      );
    } on E2eBlockedException catch (error) {
      throw RcE2eBlockedException(sendBlockReason(error.reason));
    } on E2eNotReadyException {
      throw const RcE2eBlockedException(E2eSendBlockReason.waitingForKey);
    }
  }

  /// Pokój [rid] jest szyfrowany, a klient E2EE nie działa z powodu po stronie aplikacji:
  /// ustawienia serwera nieznane (`notStarted`) albo klient zatrzymany (odrzucony token) przy
  /// serwerze z E2EE. Serwer z wyłączonym E2EE (`disabled` bez `E2E_Enable`) przyjmuje pliki
  /// jawnie, jak w kliencie web.
  bool _clientNotRunning(String rid) =>
      (_client.roomInfo(rid)?.encrypted ?? false) &&
      (_client.state == E2eState.notStarted ||
          (_client.state == E2eState.disabled && _client.settings.enabled));

  @override
  Future<UploadedFile> upload(
    String rid,
    EncryptedUpload upload, {
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) {
    final file = (upload as _E2eUpload).file;
    return _api.uploadEncryptedMedia(
      rid,
      fileName: file.uploadName,
      length: file.length,
      read: file.read,
      content: file.fileContent,
      onProgress: onProgress,
      cancel: cancel,
    );
  }

  @override
  Future<Message> confirm(
    String rid,
    EncryptedUpload upload,
    UploadedFile uploaded, {
    String? text,
    String? description,
    String? threadId,
  }) async {
    final prepared = upload as _E2eUpload;
    final file = prepared.file;
    final size = prepared.imageSize;
    final record = {
      '_id': uploaded.id,
      'name': file.name,
      'type': file.mimeType,
      'size': file.length,
      'format': fileExtension(file.name),
    };
    final E2eEncryptedContent content;
    try {
      content = await _client.encryptContent(rid, {
        'attachments': [
          encryptedFileAttachment(
            file,
            url: uploaded.url,
            fileId: uploaded.id,
            imageDimensions: size == null
                ? null
                : {'width': size.width, 'height': size.height},
            description: description,
          ),
        ],
        'files': [record],
        'file': record,
        'msg': text ?? '',
      });
    } on E2eNotReadyException {
      // Klucz pokoju zniknął (np. wylogowanie) między przesłaniem a potwierdzeniem.
      throw const RcE2eBlockedException(E2eSendBlockReason.notReady);
    }
    final raw = await _api.confirmEncryptedMedia(
      rid,
      uploaded.id,
      content: content,
      fileContent: file.fileContent,
      threadId: threadId,
    );
    return (await _transform([Message.fromJson(raw)])).single;
  }
}

/// Załącznik pliku w szyfrowanej treści, jak `getAttachmentForFile` klienta web (i
/// `E2eFiles.send`): klucz i skrót pliku są tylko w szyfrogramie.
Json encryptedFileAttachment(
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
      'description': ?description,
    };
  }
  return {
    ...base,
    '${kind}_url': url,
    '${kind}_type': upload.mimeType,
    '${kind}_size': upload.length,
    if (kind == 'image' && imageDimensions != null)
      'image_dimensions': imageDimensions,
    // Opis jest podpisem jak w pokoju zwykłym (serwer daje tam `description`); przy
    // obrazie także tekstem alternatywnym, jak `altText` klienta web.
    if (kind == 'image' && description != null) 'image_alt': description,
    'description': ?description,
  };
}

/// Klucz i skrót pliku z odszyfrowanego załącznika; null, gdy załącznik nie jest szyfrowany.
/// Zły klucz: [E2eFormatException].
Future<E2eFileSecret?> attachmentSecret(Attachment attachment) async {
  final encryption = attachment.encryption;
  if (encryption == null) return null;
  return E2eFileSecret.fromJson({
    'encryption': encryption,
    'hashes': ?attachment.hashes,
  });
}

/// Klucz i skrót pliku z listy plików pokoju po [e2eRoomFiles]; null dla zwykłego pliku.
Future<E2eFileSecret?> roomFileSecret(RoomFile file) async {
  final encryption = file.encryption;
  if (encryption == null) return null;
  return E2eFileSecret.fromJson({
    'encryption': encryption,
    'hashes': ?file.hashes,
  });
}

/// Odszyfrowuje metadane plików pokoju szyfrowanego (`DioRestApi.fileTransform`): prawdziwa
/// nazwa, typ i klucz pliku. Plik, którego nie da się odszyfrować (brak klucza pokoju),
/// zostaje ze skrótem nazwy.
RoomFilesTransform e2eRoomFiles(E2eClient client, RcE2eApi api) {
  final files = E2eFiles(client, api);
  return (rid, list) => Future.wait([
    for (final file in list)
      if (file.e2eContent case final Json content)
        files
            .decryptFileRecord(rid, {'content': content})
            .then(
              (metadata) => metadata == null ? file : file.decrypted(metadata),
              onError: (Object _) => file,
            )
      else
        Future.value(file),
  ]);
}
