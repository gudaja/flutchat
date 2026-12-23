import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';

typedef SpotlightResult = ({List<UserRef> users, List<Room> rooms});

/// Wybór plików i schowek sterowane z testu.
class FakeMediaPicker implements MediaPicker {
  List<MediaSource> picked = const [];
  List<MediaSource> clipboard = const [];
  Exception? pickError;
  int picks = 0;
  int pastes = 0;

  @override
  Future<List<MediaSource>> pick({
    MediaPickKind kind = MediaPickKind.any,
    bool multiple = true,
  }) async {
    picks++;
    if (pickError case final error?) throw error;
    return picked;
  }

  @override
  Future<List<MediaSource>> paste() async {
    pastes++;
    return clipboard;
  }
}

/// Plik w pamięci o podanej treści.
MediaSource memoryFile(String name, List<int> bytes, {String? mimeType}) =>
    BytesMediaSource(name, Uint8List.fromList(bytes), mimeType: mimeType);

/// Konto pola wiadomości: serwer plików i `spotlight` w pamięci, emoji, operacje i wybór
/// plików z atrap. `data` i `realtime` to atrapy pokoju z `test/room/fakes.dart`.
final class ComposerDeps {
  ComposerDeps({
    required AccountRepository data,
    required RcRealtime realtime,
    List<CustomEmoji> customEmoji = const [],
    List<String> recentEmoji = const [],
  }) : emoji = FakeEmojiRepository(recent: recentEmoji) {
    emoji.custom = customEmoji;
    when(() => api.session).thenReturn(testSession());
    when(() => api.spotlight(any())).thenAnswer((invocation) async {
      final query = invocation.positionalArguments.single as String;
      queries.add(query);
      return spotlight(query);
    });
    account = testAccount(
      api: api,
      realtime: realtime,
      data: data,
      emoji: emoji,
      operations: operations,
      mediaClient: media,
    );
  }

  final api = FakeUploadApi();
  final FakeEmojiRepository emoji;
  final operations = FakeMessageOperations();
  final picker = FakeMediaPicker();

  /// Obrazy serwera (awatary, własne emoji).
  final media = FakeMediaClient();
  late final Account account;

  /// Własne emoji serwera z obrazkiem PNG.
  void addCustomEmoji(CustomEmoji emoji) {
    this.emoji.custom = [...this.emoji.custom, emoji];
    media.serve(account.media.urls.customEmoji(emoji), FakeMedia(tinyPng));
  }

  /// Zapytania `spotlight` w kolejności.
  final queries = <String>[];

  /// Odpowiedź serwera na `spotlight`.
  FutureOr<SpotlightResult> Function(String query) spotlight = (_) =>
      (users: const <UserRef>[], rooms: const <Room>[]);
}
