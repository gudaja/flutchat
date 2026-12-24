import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_temp_stub.dart'
    if (dart.library.io) 'package:flutchat/src/e2ee/screens/e2ee_temp_io.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/download.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Klucz pliku szyfrowanego end-to-end, pobierany dopiero przy pobraniu albo odtworzeniu.
typedef E2eSecretLoader = Future<E2eFileSecret?> Function();

/// Klucz pliku z załącznika wiadomości; null dla zwykłego pliku.
E2eSecretLoader? attachmentSecretLoader(Attachment attachment) =>
    attachment.encryption == null ? null : () => attachmentSecret(attachment);

/// Klucz pliku z listy plików pokoju; null dla zwykłego pliku.
E2eSecretLoader? roomFileSecretLoader(RoomFile file) =>
    file.encryption == null ? null : () => roomFileSecret(file);

/// Źródło klucza pliku z załącznika (`encryption`, `hashes`) do zapisania we wpisie listy
/// pobrań; null dla zwykłego pliku.
Json? attachmentSecretJson(Attachment attachment) =>
    switch (attachment.encryption) {
      final Json encryption => {
        'encryption': encryption,
        'hashes': ?attachment.hashes,
      },
      null => null,
    };

/// [attachmentSecretJson] dla pliku z listy plików pokoju.
Json? roomFileSecretJson(RoomFile file) => switch (file.encryption) {
  final Json encryption => {'encryption': encryption, 'hashes': ?file.hashes},
  null => null,
};

/// Klucz pliku z zapisanego źródła ([attachmentSecretJson]); null dla zwykłego pliku.
E2eSecretLoader? secretLoaderFromJson(Json? json) =>
    json == null ? null : () => E2eFileSecret.fromJson(json);

/// Obraz z załącznika spod [link]: szyfrowany odszyfrowany po sprawdzeniu skrótu.
ImageProvider? attachmentImageOf(
  AccountMedia media,
  Attachment attachment,
  String link,
) => attachment.encryption == null
    ? media.attachmentImage(link)
    : media.encryptedAttachmentImage(attachment.copyWith(imageUrl: link));

/// Obraz pliku pokoju. Plik z pokoju szyfrowanego bez klucza (szyfrogram): null, bo
/// serwer ma tylko nieczytelne bajty.
ImageProvider? roomFileImage(AccountMedia media, RoomFile file) {
  final url = file.url;
  if (url == null) return null;
  if (file.encryption != null) {
    return media.encryptedAttachmentImage(
      Attachment(
        type: 'file',
        imageUrl: url,
        imageType: file.type,
        encryption: file.encryption,
        hashes: file.hashes,
      ),
    );
  }
  return file.isEncrypted ? null : media.attachmentImage(url);
}

/// Błąd odszyfrowania pliku jednym zdaniem; null dla innych błędów.
String? e2eFileErrorText(AppLocalizations l10n, Object error) =>
    switch (error) {
      E2eFileIntegrityException() => l10n.e2eFileCorrupted,
      E2eException() => l10n.e2eFileUnavailable,
      _ => null,
    };

/// Przy starcie aplikacji: usuwa odszyfrowane pliki po poprzednim zamknięciu albo awarii.
Future<void> sweepDecryptedMedia() => sweepE2eTemp();

/// Przy wylogowaniu: usuwa odszyfrowane pliki odtwarzacza tego procesu.
Future<void> deleteDecryptedMedia() => deleteE2eTempFiles();

/// Odszyfrowany plik dla odtwarzacza. Poza web plik tymczasowy (gotowy dopiero po
/// sprawdzeniu skrótu), w przeglądarce adres `data:` z pamięci. [dispose] go usuwa.
final class DecryptedMedia {
  const DecryptedMedia(this.uri, this._dispose);

  final Uri uri;
  final Future<void> Function() _dispose;

  Future<void> dispose() => _dispose();
}

/// Pobiera i odszyfrowuje plik [url] do odtworzenia. Rzuca [RcException] albo
/// [E2eException].
Future<DecryptedMedia> openDecryptedMedia(
  AccountMedia media,
  Uri url,
  E2eFileSecret secret, {
  String? mimeType,
}) async {
  final type = mimeType ?? 'application/octet-stream';
  if (kIsWeb) {
    final loaded = await media.loader.loadDecrypted(
      url,
      secret,
      contentType: type,
    );
    return DecryptedMedia(
      Uri.dataFromBytes(loaded.bytes, mimeType: type),
      () async {},
    );
  }
  final temp = await createTempFile('media');
  try {
    await downloadDecryptedToFile(
      media.client,
      url,
      temp.path,
      secret,
      contentType: type,
    );
  } on Object {
    await temp.delete();
    rethrow;
  }
  return DecryptedMedia(Uri.file(temp.path), temp.delete);
}
