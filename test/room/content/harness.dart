import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/fakes.dart';
import '../../helpers/media_fakes.dart';
import '../../helpers/thread_fakes.dart';

/// Wiadomość z `test/fixtures/md/<name>.json` (tak, jak podał ją serwer).
Message fixtureMessage(String name) {
  final file = File('test/fixtures/md/$name.json');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  return Message.fromJson(json['message']! as Map<String, Object?>);
}

/// Wszystkie fixtures wiadomości (`test/fixtures/md`), bez ramek DDP.
List<String> allMessageFixtures() => [
  for (final f in Directory('test/fixtures/md').listSync())
    if (f.path.endsWith('.json') && !f.path.contains('/ddp-'))
      f.uri.pathSegments.last.replaceAll('.json', ''),
]..sort();

/// Konto z atrapami i dziennik akcji części wiadomości.
final class ContentHarness {
  ContentHarness({AccountRepository? data, RcUiKitApi? uiKit}) {
    // Klucz obrazu to konto i adres, a konto testowe jest zawsze to samo: obraz z
    // poprzedniego testu nie może podmienić wyniku.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    final api = MockRestApi();
    when(() => api.session).thenReturn(testSession(userId: 'uAnna'));
    final realtime = MockRealtime();
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    when(() => realtime.statusChanges).thenAnswer((_) => const Stream.empty());
    account = testAccount(
      api: api,
      realtime: realtime,
      data: data ?? FakeAccountRepository(),
      uiKit: uiKit,
      emoji: emoji,
      threads: threads,
      mediaClient: media,
    );
  }

  final media = FakeMediaClient();
  final emoji = FakeEmojiRepository();
  final threads = FakeThreadRepository();
  late final Account account;
  final calls = <String>[];

  late MessagePartsActions actions = MessagePartsActions(
    onReaction: (id, code) => calls.add('reakcja $id $code'),
    onLink: (url, _) => calls.add('link $url'),
    onUserMention: (username) => calls.add('osoba $username'),
    onRoomMention: (room) => calls.add('pokój $room'),
    onOpenThread: (id) => calls.add('wątek $id'),
    onAddReaction: (id) => calls.add('dodaj reakcję $id'),
    onFillComposer: (text) => calls.add('do pola $text'),
    onQuoteMessage: (id) => calls.add('cytat $id'),
  );

  /// Bez czekania: subskrypcje powstały w udawanym czasie testu widżetów.
  void close() => unawaited(account.close());

  /// Wszystkie części [message] jedna pod drugą, jak w kafelku.
  Widget parts(Message message, {void Function(MessageParts)? onParts}) =>
      Builder(
        builder: (context) {
          final parts = buildMessageParts(
            context,
            message,
            account: account,
            useRealName: false,
            actions: actions,
          );
          onParts?.call(parts);
          final m = RcMetrics.of(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(4),
            children: [
              parts.body,
              ?parts.attachments,
              ?parts.linkPreview,
              ?parts.reactions,
              ?parts.thread,
            ],
          );
        },
      );

  /// Rysuje części [message] w oknie [width] × [height] i zwraca je.
  Future<MessageParts> pump(
    WidgetTester tester,
    Message message, {
    double width = 600,
    double height = 800,
    double textScale = 1,
    RcThemeBundle? theme,
  }) async {
    tester.view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late MessageParts result;
    await tester.pumpWidget(
      app(
        MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: parts(message, onParts: (p) => result = p),
              ),
            ),
          ),
        ),
        theme: theme,
      ),
    );
    await tester.pumpAndSettle();
    return result;
  }
}

/// Aplikacja testowa z motywem (domyślnie jasny desktop) i polskim językiem.
Widget app(Widget home, {RcThemeBundle? theme}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: buildThemeData(theme ?? RcThemes.light()),
  themeAnimationDuration: Duration.zero,
  locale: const Locale('pl'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  home: home,
);

/// Dekoduje obrazy widoczne w drzewie (dekodowanie wymaga prawdziwego czasu).
Future<void> loadImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate().toList()) {
      final image = (element.widget as Image).image;
      await precacheImage(image, element, onError: (_, _) {});
    }
  });
  await tester.pumpAndSettle();
}

/// Obraz PNG [width]×[height] w jednym kolorze (np. klatka filmu w testach).
Uint8List solidPng(int width, int height, Color color) {
  final pixel = [
    (color.r * 255).round(),
    (color.g * 255).round(),
    (color.b * 255).round(),
  ];
  final raw = <int>[
    for (var y = 0; y < height; y++) ...[
      0,
      for (var x = 0; x < width; x++) ...pixel,
    ],
  ];
  List<int> u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
  int crc(List<int> bytes) {
    var c = 0xffffffff;
    for (final b in bytes) {
      c ^= b;
      for (var k = 0; k < 8; k++) {
        c = c & 1 == 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
      }
    }
    return c ^ 0xffffffff;
  }

  List<int> chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    return [...u32(data.length), ...body, ...u32(crc(body))];
  }

  return Uint8List.fromList([
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, //
    ...chunk('IHDR', [...u32(width), ...u32(height), 8, 2, 0, 0, 0]),
    ...chunk('IDAT', zlib.encode(raw)),
    ...chunk('IEND', const []),
  ]);
}

/// Cały tekst w drzewie.
String allText(WidgetTester tester) => tester
    .widgetList<RichText>(find.byType(RichText))
    .map((w) => w.text.toPlainText())
    .join('\n');

/// Wiadomość testowa z treścią [text] i dodatkami.
Message message({
  String id = 'm1',
  String text = '',
  List<Object?>? md,
  List<Attachment> attachments = const [],
  List<UrlPreview> urls = const [],
  Map<String, Reaction> reactions = const {},
  int threadCount = 0,
  DateTime? threadLastReplyAt,
  List<String> threadParticipants = const [],
  String? threadId,
}) => Message(
  id: id,
  rid: 'r1',
  text: text,
  md: md,
  ts: DateTime.utc(2025, 1, 2, 10),
  author: const UserRef(id: 'uBob', username: 'bob'),
  attachments: attachments,
  urls: urls,
  reactions: reactions,
  threadCount: threadCount,
  threadLastReplyAt: threadLastReplyAt,
  threadParticipants: threadParticipants,
  threadId: threadId,
);

/// Obraz z załącznika pliku, jak po `rooms.mediaConfirm`.
Attachment imageAttachment({
  String name = 'zdjecie.png',
  String? link,
  double? width = 64,
  double? height = 48,
  String? preview,
  int size = 446,
}) => Attachment(
  type: 'file',
  title: name,
  titleLink: link ?? '/file-upload/F1/$name',
  imageUrl: link ?? '/file-upload/F1/$name',
  imageType: 'image/png',
  imageSize: size,
  imagePreview: preview,
  imageDimensions: width == null || height == null
      ? null
      : ImageDimensions(width: width, height: height),
);
