import 'package:flutchat/src/downloads/download_log.dart';
import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/media/file_keeper.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutchat/src/media/location_preference.dart';
import 'package:flutchat/src/media/location_scrubber.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/media_loader.dart';
import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/media/temp_files.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/preview/pdf/pdf_thumbnail.dart';
import 'package:flutter/painting.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

/// Pliki i obrazy zalogowanego konta złożone w jednym miejscu: adresy, pobieranie z danymi
/// logowania tylko dla serwera i jego CDN, pamięć podręczna konta i kolejka wysyłek.
///
/// Aplikacja tworzy jeden obiekt na konto (obok `Account`), zamyka go razem z kontem
/// ([close]), a po wylogowaniu wywołuje [wipe].
///
/// Z `archive` trzyma też kopie plików archiwum ([keeper], ARC-03); pobieranie i otwieranie
/// plików sięga najpierw po kopię.
final class AccountMedia {
  AccountMedia({
    required this.session,
    required RcRestApi api,
    required ServerSettings Function() settings,
    RcMediaClient? client,
    MediaCache? cache,
    String? cacheRoot,
    void Function()? clearImages,
    UploadEncryption? encryption,
    Stream<RealtimeStatus>? connection,
    PendingUploadRepository? pendingUploads,
    MessageArchive? archive,
    Stream<bool>? metered,
    Stream<Object?>? changes,
    LocationScrubber? locationScrubber,
    Future<bool> Function()? stripLocation,
    DownloadLog? downloads,
  }) : downloads = downloads ?? DownloadLog(),
       _clearImages = clearImages ?? _clearFlutterImages,
       urls = ServerMediaUrls.fromSettings(session.baseUrl, settings()),
       cache = cache ?? openMediaCache(session.accountKey, root: cacheRoot) {
    final network = client ?? DioMediaClient(session, urls);
    _ownClient = client == null ? network as DioMediaClient : null;
    final kept = this.cache.kept;
    final media = this.client = KeptMediaClient(network, kept);
    if (archive != null && kept != null) {
      keeper = FileKeeper(
        archive: archive,
        kept: kept,
        network: network,
        urls: urls,
        metered: metered,
        changes: changes,
      )..start();
    }
    loader = MediaLoader(
      accountKey: session.accountKey,
      client: media,
      cache: this.cache,
    );
    uploads = UploadManager(
      api: api,
      settings: settings,
      encryption: encryption,
      connection: connection,
      pending: pendingUploads,
      // Położenie ze zdjęć i filmów znika przed wysłaniem (ustawienie urządzenia).
      scrubber: locationScrubber ?? defaultLocationScrubber(),
      stripLocation: stripLocation ?? StripLocationPreference.instance.read,
    );
  }

  final Session session;

  /// Lista pobrań konta (SYS-09): każde zapisanie pliku z wiadomości dopisuje do niej wpis.
  final DownloadLog downloads;

  /// Adresy według ustawień z chwili utworzenia (`CDN_PREFIX` zmienia się rzadko; nowa wartość
  /// obowiązuje od kolejnego otwarcia konta).
  final ServerMediaUrls urls;
  final MediaCache cache;
  late final RcMediaClient client;
  late final MediaLoader loader;
  late final UploadManager uploads;

  /// Kopie plików archiwum w tle; null bez archiwum albo bez kopii (web).
  FileKeeper? keeper;

  /// Kopie plików archiwum; null, gdy pamięć ich nie obsługuje (web).
  KeptFiles? get kept => cache.kept;
  DioMediaClient? _ownClient;
  final void Function() _clearImages;

  /// Obrazy w pamięci Fluttera (zdekodowane i żywe).
  static void _clearFlutterImages() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }

  /// Awatar użytkownika dla `RcAvatar.image`. [size] to bok w px logicznych.
  ImageProvider userAvatar(
    String username, {
    required double size,
    required double devicePixelRatio,
    String? etag,
  }) => ServerImage(
    loader,
    urls.userAvatar(
      username,
      devicePixels: size * devicePixelRatio,
      etag: etag,
    ),
    kind: ServerImageKind.avatar,
  );

  /// Awatar pokoju (także rozmowy bezpośredniej) po jego id.
  ImageProvider roomAvatar(
    String rid, {
    required double size,
    required double devicePixelRatio,
    String? etag,
  }) => ServerImage(
    loader,
    urls.roomAvatar(rid, devicePixels: size * devicePixelRatio, etag: etag),
    kind: ServerImageKind.avatar,
  );

  /// Obrazek z wiadomości (`image_url`); null, gdy [link] nie jest adresem.
  ImageProvider? attachmentImage(String link) {
    final url = urls.file(link);
    return url == null ? null : ServerImage(loader, url);
  }

  /// Obrazek z wiadomości szyfrowanej end-to-end (odszyfrowany załącznik z `encryption`):
  /// pokazany dopiero po sprawdzeniu skrótu, na dysku tylko szyfrogram. Null, gdy załącznik
  /// nie ma adresu obrazu albo klucza pliku.
  ImageProvider? encryptedAttachmentImage(Attachment attachment) {
    final link = attachment.imageUrl;
    final url = link == null ? null : urls.file(link);
    if (url == null || attachment.encryption == null) return null;
    return ServerImage(loader, url, encrypted: attachment);
  }

  /// Obrazek własnego emoji serwera.
  ImageProvider customEmoji(CustomEmoji emoji) =>
      ServerImage(loader, urls.customEmoji(emoji), kind: ServerImageKind.emoji);

  /// Zatrzymuje wysyłki, przerywa pobierania obrazów i zwalnia klienta HTTP. Pamięć na dysku
  /// zostaje.
  Future<void> close() async {
    await keeper?.stop();
    loader.close();
    await uploads.close();
    _ownClient?.close(force: true);
  }

  /// Po wylogowaniu: usuwa pamięć konta z dysku (po zakończeniu zapisów w toku) i obrazy z pamięci
  /// Fluttera (`clearImages` z konstruktora zastępuje to drugie, np. w teście bez wiązania
  /// Fluttera). Przerwane pobrania kończą się błędem, więc nie trafią już do pamięci obrazów.
  Future<void> wipe() async {
    await close();
    await uploads.releaseAll();
    await cache.wipe();
    // Pliki otwarte w innej aplikacji (także odszyfrowane z pokojów E2EE).
    await deleteOpenedFiles();
    _clearImages();
    // Miniatury PDF (także z pokojów szyfrowanych) są tylko w pamięci.
    clearPdfThumbnails();
  }
}
