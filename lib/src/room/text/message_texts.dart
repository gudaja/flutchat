import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_texts.dart';
import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_names.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/text/date_texts.dart';
import 'package:flutchat/src/room/text/system_messages.dart';
import 'package:intl/intl.dart';
import 'package:rc_core/emoji.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';

/// Znacznik czasu z treści (`<t:…>`) jako tekst w języku i strefie czytelnika; format `R`
/// względem [now] (domyślnie teraz).
String timestampText(
  AppLocalizations l10n,
  MdTimestamp timestamp, {
  LocalTime toLocal = deviceLocalTime,
  DateTime? now,
}) {
  final locale = l10n.localeName;
  final wall = toLocal(timestamp.time);
  String both(DateFormat date) =>
      '${date.format(wall)} ${DateFormat.jm(locale).format(wall)}';
  return switch (timestamp.format) {
    MdTimestampFormat.shortTime => DateFormat.jm(locale).format(wall),
    MdTimestampFormat.longTime => DateFormat.jms(locale).format(wall),
    MdTimestampFormat.shortDate => DateFormat.yMd(locale).format(wall),
    MdTimestampFormat.longDate => DateFormat.yMMMMd(locale).format(wall),
    MdTimestampFormat.shortDateTime => both(DateFormat.yMMMMd(locale)),
    MdTimestampFormat.relative => relativeTimeText(
      l10n,
      timestamp.time,
      now ?? DateTime.now(),
    ),
    MdTimestampFormat.longDateTime => both(DateFormat.yMMMMEEEEd(locale)),
  };
}

/// Odległość [time] od [now] w największej pełnej jednostce, jak „2 godziny temu”
/// albo „za 3 dni” w oryginale.
String relativeTimeText(AppLocalizations l10n, DateTime time, DateTime now) {
  final distance = time.difference(now);
  final span = distance.abs();
  final days = span.inDays;
  final text = switch (span) {
    _ when days >= 365 => l10n.relativeTimeYears(days ~/ 365),
    _ when days >= 30 => l10n.relativeTimeMonths(days ~/ 30),
    _ when days >= 1 => l10n.relativeTimeDays(days),
    _ when span.inHours >= 1 => l10n.relativeTimeHours(span.inHours),
    _ when span.inMinutes >= 1 => l10n.relativeTimeMinutes(span.inMinutes),
    _ => l10n.relativeTimeSeconds(span.inSeconds),
  };
  return distance.isNegative
      ? l10n.relativeTimeAgo(text)
      : l10n.relativeTimeIn(text);
}

final _shortcode = RegExp(r':([a-z0-9_+\-]+):');

/// Treść zwykłej wiadomości jednym wierszem, bez składni (przez [plainText] z `rc_core`);
/// spoilery ukryte, kody emoji (`:smile:`) jako znaki, jak w podglądach oryginału i w
/// powiadomieniach; własne emoji serwera zostają kodem. Pusta dla wiadomości z samym
/// załącznikiem.
String messagePlainText(
  AppLocalizations l10n,
  Message message, {
  LocalTime toLocal = deviceLocalTime,
}) => plainText(
  messageBlocks(message),
  formatTimestamp: (timestamp) =>
      timestampText(l10n, timestamp, toLocal: toLocal),
).replaceAllMapped(_shortcode, (m) => EmojiTable.charOf(m[1]!) ?? m[0]!);

/// Podgląd ostatniej wiadomości pokoju na liście pokoi.
///
/// „Brak wiadomości”, tekst wiadomości systemowej albo usuniętej, a dla zwykłej treść
/// bez składni (lub „Wysłano załącznik”) z przedrostkiem „Ty:” dla własnej i „autor:”
/// w pokojach i rozmowach grupowych. W rozmowie jeden na jeden cudza wiadomość jest bez
/// autora, jak w oryginale.
String lastMessagePreview(
  AppLocalizations l10n,
  RoomEntry entry, {
  required String myUserId,
  bool useRealName = false,
  LocalTime toLocal = deviceLocalTime,
}) {
  final room = entry.room;
  final oneToOne =
      entry.type == RoomType.direct &&
      (room == null || (room.uids.length <= 2 && room.usernames.length <= 2));
  return messagePreview(
    l10n,
    room?.lastMessage,
    myUserId: myUserId,
    showAuthor: !oneToOne,
    useRealName: useRealName,
    toLocal: toLocal,
  );
}

/// Podgląd jednej wiadomości; patrz [lastMessagePreview]. [showAuthor] dodaje autora
/// przed cudzą wiadomością.
String messagePreview(
  AppLocalizations l10n,
  Message? message, {
  required String myUserId,
  bool showAuthor = true,
  bool useRealName = false,
  LocalTime toLocal = deviceLocalTime,
}) {
  if (message == null) return l10n.previewNoMessages;
  if (message.isSystem) {
    return systemMessageText(l10n, message, useRealName: useRealName);
  }
  // Odszyfrowana wiadomość E2EE dalej ma `t: "e2e"`: wtedy jej treść, jak w oryginale.
  final text = switch (message.systemType) {
    'e2e' when message.e2e == null || message.isUndecryptable =>
      l10n.sysEncrypted,
    _ => switch (messagePlainText(l10n, message, toLocal: toLocal)) {
      final String text when text.isNotEmpty => text,
      _ when message.attachments.isNotEmpty || message.files.isNotEmpty =>
        l10n.previewAttachment,
      _ => l10n.previewMessage,
    },
  };
  if (message.author.id == myUserId && (message.alias ?? '').isEmpty) {
    return l10n.previewYou(text);
  }
  if (!showAuthor) return text;
  return l10n.previewAuthor(
    authorName(message, useRealName: useRealName),
    text,
  );
}

/// Wiadomość jest tylko na urządzeniu, bo serwer usunął ją po terminie. Zachowanej przy
/// opuszczeniu pokoju ([leftAt], ARC-09) tak nie opisujemy: cały pokój jest kopią.
bool archivedByServer(Message message, {DateTime? leftAt}) =>
    switch (message.archivedAt) {
      null => false,
      final at => leftAt == null || !at.isAtSameMomentAs(leftAt),
    };

/// Opis wiadomości dla czytnika ekranu (etykieta `Semantics`): autor i godzina, treść
/// z opisem załączników, liczba odpowiedzi w wątku, reakcje, edycja i stan wysyłki.
/// Wiadomość systemowa: jej tekst i godzina.
String messageSemanticsLabel(
  AppLocalizations l10n,
  Message message, {
  bool useRealName = false,
  DateTime? leftAt,
  LocalTime toLocal = deviceLocalTime,
  MessageDateFormats formats = const MessageDateFormats(),
}) {
  final time = messageTimeText(
    l10n,
    message.ts,
    formats: formats,
    toLocal: toLocal,
  );
  if (message.isSystem) {
    return l10n.a11yAuthorTime(
      systemMessageText(l10n, message, useRealName: useRealName),
      time,
    );
  }
  final parts = [
    l10n.a11yAuthorTime(authorName(message, useRealName: useRealName), time),
    if (message.systemType == 'e2e' &&
        (message.e2e == null || message.isUndecryptable))
      e2eMessageStateText(l10n, message.e2e) ?? l10n.sysEncrypted
    else
      messagePlainText(l10n, message, toLocal: toLocal),
    if (message.e2e == E2eMessageState.encrypted) l10n.e2eMsgEncrypted,
    for (final attachment in message.attachments)
      ..._attachmentLabel(l10n, attachment),
    if (message.threadCount > 0) l10n.a11yThreadReplies(message.threadCount),
    if (message.reactions.isNotEmpty)
      l10n.a11yReactions(
        [
          for (final MapEntry(:key, :value) in message.reactions.entries)
            if (value.usernames.isNotEmpty)
              l10n.a11yReaction(emojiName(l10n, key), value.usernames.length),
        ].join(', '),
      ),
    if (message.isEdited) l10n.a11yEdited,
    if (archivedByServer(message, leftAt: leftAt)) l10n.messageTileArchived,
    switch (message.delivery) {
      DeliveryStatus.sent => '',
      DeliveryStatus.pending => l10n.a11ySending,
      DeliveryStatus.failed => l10n.a11yNotSent,
      DeliveryStatus.waiting => l10n.a11yWaiting,
    },
    if (message.sendBlock case final reason?) e2eSendBlockText(l10n, reason),
  ];
  return _sentences(parts);
}

final _whitespace = RegExp(r'\s+');

String _oneLine(String? text) =>
    (text ?? '').replaceAll(_whitespace, ' ').trim();

/// Opis załącznika: widoczny opis pliku (stoi nad nim, więc czytany pierwszy), potem rodzaj
/// i nazwa.
List<String> _attachmentLabel(AppLocalizations l10n, Attachment attachment) {
  String named(String kind, List<String?> names) {
    final name = names.map(_oneLine).where((n) => n.isNotEmpty).firstOrNull;
    return name == null ? kind : l10n.a11yAttachmentNamed(kind, name);
  }

  if (attachment.isQuote) {
    final text = _oneLine(attachment.text);
    final author = _oneLine(attachment.authorName);
    return [
      named(l10n.a11yQuote, [
        if (author.isNotEmpty && text.isNotEmpty)
          l10n.previewAuthor(author, text)
        else
          text,
      ]),
    ];
  }
  final description = _oneLine(attachment.description);
  if (attachment.imageUrl != null) {
    return [
      description,
      named(l10n.a11yImage, [attachment.imageAlt, attachment.title]),
    ];
  }
  if (attachment.audioUrl != null) {
    return [
      description,
      named(l10n.a11yAudio, [attachment.title]),
    ];
  }
  if (attachment.videoUrl != null) {
    return [
      description,
      named(l10n.a11yVideo, [attachment.title]),
    ];
  }
  if (attachment.type == 'file' || attachment.titleLink != null) {
    return [
      description,
      named(l10n.a11yFile, [attachment.title]),
    ];
  }
  // Karta z integracji: sam tytuł albo tekst.
  return [
    if (_oneLine(attachment.title).isNotEmpty)
      _oneLine(attachment.title)
    else
      _oneLine(attachment.text),
  ];
}

/// Nazwa emoji o kodzie [code] (jak klucz reakcji) dla czytnika: z nazw emoji w języku
/// aplikacji ([EmojiNames]), a przed ich wczytaniem i dla kodów spoza tabeli Unicode
/// [emojiCodeName]. Z [catalog] własne emoji serwera zostaje przy kodzie.
String emojiName(AppLocalizations l10n, String code, {EmojiCatalog? catalog}) =>
    EmojiNames.instance.nameOfCode(code, l10n.localeName, catalog: catalog) ??
    emojiCodeName(code);

/// Kod emoji dla czytnika: `:thumbsup:` → `thumbsup`, `:white_check_mark:` →
/// `white check mark`.
String emojiCodeName(String code) {
  final name = code.replaceAll(':', '').replaceAll('_', ' ').trim();
  return name.isEmpty ? code : name;
}

final _sentenceEnd = RegExp(r'[.!?…]$');

/// Łączy niepuste części w zdania.
String _sentences(List<String> parts) {
  final out = StringBuffer();
  for (final part in parts.map((p) => p.trim()).where((p) => p.isNotEmpty)) {
    if (out.isNotEmpty) out.write(' ');
    out.write(part);
    if (!_sentenceEnd.hasMatch(part)) out.write('.');
  }
  return out.toString();
}
