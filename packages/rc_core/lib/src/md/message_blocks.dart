import 'package:rc_core/src/md/nodes.dart';
import 'package:rc_core/src/md/parser.dart';
import 'package:rc_core/src/md/urls.dart';
import 'package:rc_core/src/models/message.dart';

/// Treść wiadomości jako bloki.
///
/// Bierze drzewo [Message.md], a gdy go brak (albo nic z niego nie zostało),
/// zwykły tekst w postaci z [textBlocks].
List<MdBlock> messageBlocks(Message message) {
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
  return textBlocks(message.text);
}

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
