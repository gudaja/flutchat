import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';

/// Kopia pliku z wiadomości trzymana przez archiwum (ARC-03).
@immutable
final class KeptFile {
  const KeptFile({
    required this.key,
    required this.messageId,
    required this.rid,
    required this.ts,
    this.size = 0,
    this.contentType,
  });

  /// Adres pliku bez tokenu ([ServerMediaUrls.cacheKey]), jak w pamięci podręcznej.
  final String key;
  final String messageId;
  final String rid;

  /// Czas wiadomości: po przekroczeniu limitu znikają kopie z najstarszych.
  final DateTime ts;

  /// Rozmiar na dysku.
  final int size;
  final String? contentType;

  KeptFile withSize(int size, String? contentType) => KeptFile(
    key: key,
    messageId: messageId,
    rid: rid,
    ts: ts,
    size: size,
    contentType: contentType,
  );

  Map<String, Object?> toJson() => {
    'key': key,
    'messageId': messageId,
    'rid': rid,
    'ts': ts.millisecondsSinceEpoch,
    'size': size,
    'contentType': contentType,
  };

  /// Null, gdy dane są niepełne albo obce.
  static KeptFile? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final key = json['key'];
    final messageId = json['messageId'];
    final rid = json['rid'];
    final ts = json['ts'];
    final size = json['size'];
    final contentType = json['contentType'];
    if (key is! String ||
        messageId is! String ||
        rid is! String ||
        ts is! int ||
        size is! int ||
        size < 0 ||
        (contentType != null && contentType is! String)) {
      return null;
    }
    return KeptFile(
      key: key,
      messageId: messageId,
      rid: rid,
      ts: DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true),
      size: size,
      contentType: contentType as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KeptFile &&
      other.key == key &&
      other.messageId == messageId &&
      other.rid == rid &&
      other.ts == ts &&
      other.size == size &&
      other.contentType == contentType;

  @override
  int get hashCode => Object.hash(key, messageId, rid, ts, size, contentType);

  @override
  String toString() => 'KeptFile($key, $messageId, $size)';
}

/// Plik większy niż dopuszczalny dla kopii.
final class KeptFileTooLarge implements Exception {
  const KeptFileTooLarge();

  @override
  String toString() => 'KeptFileTooLarge';
}

/// Kopie plików konta w trwałym katalogu danych aplikacji (`DiskMediaCache.keptDirectory`),
/// usuwane razem z pamięcią plików konta przy wylogowaniu. Spis kopii jest w pamięci po [load], więc
/// [has] działa od razu. Poza web; w przeglądarce kopii nie ma.
abstract class KeptFiles extends ChangeNotifier {
  /// Wczytuje spis z dysku i usuwa niedokończone zapisy. Kolejne wywołania czekają na
  /// pierwsze.
  Future<void> load();

  bool get loaded;

  bool has(String key);

  Iterable<KeptFile> get entries;

  int get totalBytes;

  /// Zapisuje kopię [body] (najpierw do pliku tymczasowego). Więcej niż [maxBytes] bajtów
  /// przerywa zapis błędem [KeptFileTooLarge]. Rozmiar i typ w wyniku są z zapisu.
  Future<KeptFile> keep(
    KeptFile file,
    Stream<List<int>> body, {
    int? maxBytes,
    String? contentType,
  });

  /// Treść kopii strumieniem; null, gdy jej nie ma.
  MediaResponse? open(String key);

  /// Ścieżka kopii na dysku (dla odtwarzacza); null, gdy jej nie ma.
  String? path(String key);

  Future<void> remove(Iterable<String> keys);

  /// Usuwa wszystkie kopie.
  Future<void> clear();
}

/// Klient plików, który najpierw sięga po kopię z [kept], a dopiero potem do serwera:
/// plik usunięty z serwera da się dalej otworzyć, pobrać i zapisać, także bez sieci.
final class KeptMediaClient implements RcMediaClient {
  KeptMediaClient(this.network, this.kept);

  /// Klient sieciowy (pobieranie kopii idzie tylko przez niego).
  final RcMediaClient network;
  final KeptFiles? kept;

  @override
  bool isTrusted(Uri url) => network.isTrusted(url);

  @override
  Future<MediaResponse> open(Uri url, {RcCancelToken? cancel}) async {
    final local = kept?.open(ServerMediaUrls.cacheKey(url));
    if (local != null) return local;
    return network.open(url, cancel: cancel);
  }
}

/// Adres pliku z wiadomości do skopiowania.
typedef KeptLink = ({String link, bool image, int? size});

/// Pliki z załączników [attachments], które archiwum kopiuje w trybie [mode]: obrazy (podgląd
/// i oryginał) albo wszystkie pliki. Rozmiar tylko, gdy wiadomo, że dotyczy tego adresu.
List<KeptLink> keptLinks(List<Attachment> attachments, KeptFilesMode mode) {
  if (mode == KeptFilesMode.off) return const [];
  final links = <String, KeptLink>{};
  void add(String? link, {required bool image, int? size}) {
    final value = link?.trim();
    if (value == null || value.isEmpty || links.containsKey(value)) return;
    links[value] = (link: value, image: image, size: size);
  }

  for (final a in attachments) {
    if (a.type != 'file' || a.isQuote) continue;
    final image = a.imageUrl != null;
    if (image) {
      add(a.imageUrl, image: true, size: a.imageSize);
      add(a.titleLink, image: true, size: a.size);
    } else if (mode == KeptFilesMode.all) {
      add(a.titleLink, image: false, size: a.size);
      add(a.audioUrl, image: false);
      add(a.videoUrl, image: false);
    }
  }
  return links.values.toList();
}

/// Załączniki sprzed usunięcia plików przez serwer ([Message.prunedAttachments]), gdy każdy
/// ich plik ma kopię; null, gdy wiadomość ma pokazać to, co podał serwer.
List<Attachment>? keptAttachments(
  Message message,
  KeptFiles? kept,
  ServerMediaUrls urls,
) {
  final pruned = message.prunedAttachments;
  if (pruned == null || kept == null) return null;
  var any = false;
  for (final a in pruned) {
    if (a.type != 'file' || a.isQuote) continue;
    final link = a.imageUrl ?? a.titleLink ?? a.audioUrl ?? a.videoUrl;
    final url = link == null ? null : urls.file(link);
    if (url == null || !kept.has(ServerMediaUrls.cacheKey(url))) return null;
    any = true;
  }
  return any ? pruned : null;
}
