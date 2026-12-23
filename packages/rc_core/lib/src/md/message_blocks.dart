import 'package:rc_core/src/md/markdown_options.dart';
import 'package:rc_core/src/md/markdown_parser.dart';
import 'package:rc_core/src/md/nodes.dart';
import 'package:rc_core/src/md/parser.dart';
import 'package:rc_core/src/md/urls.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/user.dart';

/// Treść wiadomości jako bloki.
///
/// Bierze drzewo [Message.md] z serwera, a gdy go brak (albo nic z niego nie zostało), rozkłada
/// tekst parserem ([markdownBlocks]), tak jak zrobiłby to serwer. Dotyczy to np. wiadomości
/// niewysłanej, odszyfrowanej (E2E) albo przyszłej z serwera, który `md` nie liczy.
/// Komunikaty systemowe nie są markdownem: zostają zwykłym tekstem ([textBlocks]).
///
/// [options] to ustawienia parsera z serwera ([MarkdownOptions.fromSettings]).
List<MdBlock> messageBlocks(
  Message message, {
  MarkdownOptions options = const MarkdownOptions(),
}) {
  final md = message.md;
  if (md != null && md.isNotEmpty) {
    final blocks = parseMd(
      md,
      source: message.text,
      mentions: message.mentions,
      channels: message.channels,
    );
    if (blocks.isNotEmpty) return blocks;
  }
  if (message.isSystem) return textBlocks(message.text);
  return markdownBlocks(
    message.text,
    options: options,
    mentions: message.mentions,
    channels: message.channels,
  );
}

/// Bloki z drzewa [md] serwera, a bez niego z [text] rozłożonego parserem.
///
/// Dla treści, które serwer opisuje parą tekst i drzewo, np. załącznika (`text` i `md`,
/// `description` i `descriptionMd`).
List<MdBlock> contentBlocks(
  List<Object?>? md,
  String? text, {
  MarkdownOptions options = const MarkdownOptions(),
  List<UserRef> mentions = const [],
  List<ChannelRef> channels = const [],
}) {
  if (md != null && md.isNotEmpty) {
    final blocks = parseMd(
      md,
      source: text ?? '',
      mentions: mentions,
      channels: channels,
    );
    if (blocks.isNotEmpty) return blocks;
  }
  return markdownBlocks(
    text ?? '',
    options: options,
    mentions: mentions,
    channels: channels,
  );
}

/// Tekst rozłożony parserem markdown tak jak na serwerze ([markdownToMd]).
///
/// Najpierw, jak serwer przed zapisem, domyka niedomknięty blok kodu
/// ([closeUnclosedCodeBlock]). Tekst dłuższy niż [MarkdownOptions.maxLength] serwer zostawia
/// bez `md`; tu staje się wtedy zwykłym tekstem z linkami ([textBlocks]).
List<MdBlock> markdownBlocks(
  String text, {
  MarkdownOptions options = const MarkdownOptions(),
  List<UserRef> mentions = const [],
  List<ChannelRef> channels = const [],
}) {
  final limit = options.maxLength;
  if (text.trim().isEmpty || (limit != null && text.length > limit)) {
    return textBlocks(text);
  }
  final source = closeUnclosedCodeBlock(text);
  final blocks = parseMd(
    markdownToMd(source, options: options),
    source: source,
    mentions: mentions,
    channels: channels,
  );
  return blocks.isNotEmpty ? blocks : textBlocks(text);
}

final _fence = RegExp('```');

/// Domyka blok kodu, gdy liczba ``` jest nieparzysta (`closeUnclosedCodeBlock` z serwera
/// 9.1.2; tak zmieniony tekst serwer zapisuje jako `msg`).
String closeUnclosedCodeBlock(String text) =>
    _fence.allMatches(text).length.isOdd ? '$text\n```' : text;

/// Zwykły tekst jako bloki, tak jak robi to serwer: każda linia to akapit,
/// każda pusta linia to [MdLineBreak]. Adresy http(s) stają się [MdLink].
List<MdBlock> textBlocks(String text) {
  final lines = text.replaceAll('\r\n', '\n').split('\n');
  var first = 0;
  var last = lines.length;
  while (first < last && lines[first].trim().isEmpty) {
    first++;
  }
  while (last > first && lines[last - 1].trim().isEmpty) {
    last--;
  }
  return List.unmodifiable([
    for (final line in lines.sublist(first, last))
      if (line.trim().isEmpty)
        const MdLineBreak()
      else
        MdParagraph(
          List.unmodifiable([
            for (final segment in splitHttpUrls(line))
              if (segment.isUrl)
                MdLink(segment.text, [MdText(segment.text)])
              else
                MdText(segment.text),
          ]),
        ),
  ]);
}
