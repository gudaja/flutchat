import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

/// Najmniejszy poprawny PNG 1×1 (czerwony piksel).
final tinyPng = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==',
);

/// Obraz zastępczy z inicjałem, tak jak podaje go serwer dla awatara bez zdjęcia.
const initialsSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200"> '
    '<rect width="100%" height="100%" fill="#6C727A"/><text>A</text></svg>';

/// Odpowiedź atrapy klienta plików.
final class FakeMedia {
  FakeMedia(
    this.bytes, {
    this.contentType = 'image/png',
    this.fileName,
    this.redirectedTo,
    this.sendsLength = true,
  });

  FakeMedia.svg()
    : this(utf8.encode(initialsSvg), contentType: 'image/svg+xml');

  final List<int> bytes;
  final String? contentType;
  final String? fileName;

  /// Adres po przekierowaniach (jak [MediaResponse.url]); null: adres żądania.
  final Uri? redirectedTo;

  /// Czy odpowiedź podaje długość (serwer z `Transfer-Encoding: chunked` jej nie podaje).
  final bool sendsLength;
}

/// [RcMediaClient] w pamięci: adres (bez tokenu) → treść albo błąd. Zapisuje żądania.
class FakeMediaClient implements RcMediaClient {
  final responses = <String, Object>{};
  final requests = <Uri>[];

  /// Tokeny przerwania kolejnych żądań (null: żądanie bez tokenu).
  final cancels = <RcCancelToken?>[];

  /// Gdy ustawione, odpowiedź czeka na zakończenie (np. żeby sprawdzić dzielenie pobrań).
  Completer<void>? gate;

  /// Ile bajtów na kawałek treści.
  int chunkSize = 1 << 20;

  void serve(Uri url, Object response) => responses['$url'] = response;

  @override
  bool isTrusted(Uri url) => url.host == 'chat.example.com';

  @override
  Future<MediaResponse> open(Uri url, {RcCancelToken? cancel}) async {
    requests.add(url);
    cancels.add(cancel);
    await gate?.future;
    if (cancel?.isCancelled ?? false) {
      throw RcCancelledException('GET ${url.path}: przerwano');
    }
    final response = responses['$url'];
    switch (response) {
      case final RcException error:
        throw error;
      case final FakeMedia media:
        final chunks = [
          for (var i = 0; i < media.bytes.length; i += chunkSize)
            Uint8List.fromList(
              media.bytes.sublist(
                i,
                i + chunkSize < media.bytes.length
                    ? i + chunkSize
                    : media.bytes.length,
              ),
            ),
        ];
        return MediaResponse(
          body: Stream.fromIterable(chunks),
          contentType: media.contentType,
          length: media.sendsLength ? media.bytes.length : null,
          fileName: media.fileName,
          url: media.redirectedTo ?? url,
        );
      default:
        throw RcApiException('GET ${url.path}: HTTP 404', statusCode: 404);
    }
  }
}

/// Własne emoji i ostatnio używane w pamięci.
class FakeEmojiRepository implements EmojiRepository {
  FakeEmojiRepository({List<String> recent = const []})
    : recent = List.of(recent);

  final _custom = StreamController<List<CustomEmoji>>.broadcast();
  List<CustomEmoji> custom = const [];
  List<String> recent;

  /// Gdy ustawione, [recentEmoji] czeka na zakończenie.
  Completer<void>? recentGate;
  final saved = <List<String>>[];
  int refreshes = 0;

  void setCustom(List<CustomEmoji> value) {
    custom = value;
    _custom.add(value);
  }

  @override
  Stream<List<CustomEmoji>> watchCustomEmoji() async* {
    yield custom;
    yield* _custom.stream;
  }

  @override
  Future<void> refreshCustomEmoji() async => refreshes++;

  @override
  Future<List<String>> recentEmoji() async {
    await recentGate?.future;
    return List.of(recent);
  }

  @override
  void saveRecentEmoji(List<String> codes) {
    recent = List.of(codes);
    saved.add(List.of(codes));
  }
}

/// Serwer plików dla wysyłek: `rooms.media`, `rooms.mediaConfirm`, zmiany i historia pokoju.
///
/// Każde wywołanie trafia do [calls]. [uploadGate] i [confirmGate] przytrzymują odpowiedź.
/// [confirmError] rzuca po wykonaniu potwierdzenia (wiadomość powstaje, klient dostaje błąd),
/// [confirmRefusal] przed nim. [serverTime] null udaje przeglądarkę bez nagłówka `Date`.
class FakeUploadApi extends Mock implements RcRestApi {
  final calls = <String>[];
  final messages = <Message>[];
  Completer<void>? uploadGate;
  Completer<void>? confirmGate;
  RcException? uploadError;
  RcException? confirmError;
  RcException? confirmRefusal;
  RcException? searchError;
  DateTime? serverTime = DateTime.utc(2026, 12, 22, 12);
  int _files = 0;
  int _messages = 0;

  /// Treść ostatnio wysłanego pliku.
  final uploadedBytes = <String, List<int>>{};

  /// Dane konta po połączeniu: takie same jak z logowania.
  @override
  Future<Me> me() async => session.me;

  @override
  Future<UploadedFile> uploadMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    calls.add('upload $rid $fileName');
    final bytes = <int>[];
    final total = length + 100;
    await for (final chunk in read()) {
      bytes.addAll(chunk);
      onProgress?.call(bytes.length, total);
    }
    final gate = uploadGate;
    if (gate != null) {
      await Future.any([gate.future, if (cancel != null) cancel.whenCancelled]);
    }
    if (cancel?.isCancelled ?? false) {
      throw const RcCancelledException('POST rooms.media: przerwano');
    }
    if (uploadError case final RcException error) {
      uploadError = null;
      throw error;
    }
    onProgress?.call(total, total);
    final id = 'F${++_files}';
    uploadedBytes[id] = bytes;
    return UploadedFile(
      id: id,
      url: '/file-upload/$id/$fileName',
      serverTime: serverTime,
    );
  }

  @override
  Future<Message> confirmMedia(
    String rid,
    String fileId, {
    String? text,
    String? description,
    String? threadId,
    String? fileName,
  }) async {
    calls.add('confirm $rid $fileId');
    await confirmGate?.future;
    if (confirmRefusal case final RcException error) {
      confirmRefusal = null;
      throw error;
    }
    final message = Message(
      id: 'M${++_messages}',
      rid: rid,
      text: text ?? '',
      ts: DateTime.utc(2026, 12, 22, 12, 0, _messages),
      updatedAt: DateTime.utc(2026, 12, 22, 12, 0, _messages),
      author: const UserRef(id: 'me', username: 'ja'),
      threadId: threadId,
      files: [MessageFile(id: fileId, name: fileName ?? 'plik')],
      attachments: [Attachment(fileId: fileId, description: description)],
    );
    messages.add(message);
    if (confirmError case final RcException error) {
      confirmError = null;
      throw error;
    }
    return message;
  }

  @override
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) async {
    calls.add('updated $rid $cursor');
    if (searchError case final RcException error) {
      searchError = null;
      throw error;
    }
    final since = int.parse(cursor);
    return (
      updated: [
        for (final m in messages)
          if (m.rid == rid && m.updatedAt!.millisecondsSinceEpoch > since) m,
      ],
      deleted: const <({String id, DateTime deletedAt})>[],
      next: null,
    );
  }

  @override
  Future<HistoryPage> history(
    String rid, {
    int count = 50,
    String? older,
    String? newer,
    String? aroundId,
  }) async {
    calls.add('history $rid');
    return (
      messages: [
        for (final m in messages.reversed)
          if (m.rid == rid && m.threadId == null) m,
      ].take(count).toList(),
      older: null,
      newer: null,
    );
  }
}

/// Kopie plików archiwum w pamięci.
class MemoryKeptFiles extends KeptFiles {
  final _files = <String, (KeptFile, Uint8List)>{};
  bool _loaded = false;

  /// Dodaje kopię bez zapisu strumieniem.
  void put(KeptFile file, List<int> bytes) {
    _files[file.key] = (
      file.withSize(bytes.length, file.contentType),
      Uint8List.fromList(bytes),
    );
    notifyListeners();
  }

  @override
  Future<void> load() async => _loaded = true;

  @override
  bool get loaded => _loaded;

  @override
  bool has(String key) => _files.containsKey(key);

  @override
  Iterable<KeptFile> get entries => [for (final (f, _) in _files.values) f];

  @override
  int get totalBytes => entries.fold(0, (sum, f) => sum + f.size);

  @override
  Future<KeptFile> keep(
    KeptFile file,
    Stream<List<int>> body, {
    int? maxBytes,
    String? contentType,
  }) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in body) {
      bytes.add(chunk);
      if (maxBytes != null && bytes.length > maxBytes) {
        throw const KeptFileTooLarge();
      }
    }
    final kept = file.withSize(bytes.length, contentType ?? file.contentType);
    _files[file.key] = (kept, bytes.takeBytes());
    notifyListeners();
    return kept;
  }

  @override
  MediaResponse? open(String key) => switch (_files[key]) {
    // Porcjami jak odczyt pliku z dysku.
    (final file, final bytes) => MediaResponse(
      body: Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += 1 << 16)
          Uint8List.sublistView(bytes, i, min(i + (1 << 16), bytes.length)),
      ]),
      contentType: file.contentType,
      length: bytes.length,
    ),
    null => null,
  };

  @override
  String? path(String key) => null;

  @override
  Future<void> remove(Iterable<String> keys) async {
    for (final key in keys.toList()) {
      _files.remove(key);
    }
    notifyListeners();
  }

  @override
  Future<void> clear() => remove(_files.keys);
}

/// Pamięć plików w RAM z kopiami archiwum w pamięci.
final class KeptMemoryCache implements MediaCache {
  KeptMemoryCache([MemoryKeptFiles? kept]) : kept = kept ?? MemoryKeptFiles();

  final _cache = MemoryMediaCache();

  @override
  final MemoryKeptFiles kept;

  @override
  Future<CachedMedia?> read(String key) => _cache.read(key);

  @override
  Future<void> write(String key, CachedMedia media) => _cache.write(key, media);

  @override
  Future<void> wipe() async {
    await _cache.wipe();
    await kept.clear();
  }
}
