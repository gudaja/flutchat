import 'dart:typed_data';

import 'package:flutchat/src/preview/text/text_charset.dart';
import 'package:rc_core/md.dart';

/// Dostosowuje dokument do gramatyki wiadomości Rocket.Chat, która zna tylko nagłówki
/// `#`–`####` pisane na początku wiersza: `#####` i `######` stają się `####`, a nagłówki
/// podkreślone (`===`, `---` pod tekstem) zwykłymi `#` i `##`. Bloki kodu zostają bez zmian.
String documentMarkdown(String source) {
  final lines = source.split('\n');
  final out = <String>[];
  var fence = false;
  final heading56 = RegExp(r'^#{5,6}(?=\s)');
  final setext1 = RegExp(r'^ {0,3}=+\s*$');
  final setext2 = RegExp(r'^ {0,3}-+\s*$');
  for (final raw in lines) {
    final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
    if (line.trimLeft().startsWith('```')) {
      fence = !fence;
      out.add(line);
      continue;
    }
    if (fence) {
      out.add(line);
      continue;
    }
    final previous = out.isEmpty ? '' : out.last;
    final plainPrevious =
        previous.trim().isNotEmpty &&
        !previous.startsWith('#') &&
        !previous.trimLeft().startsWith(RegExp(r'[-*+>|]|\d+\.'));
    if (plainPrevious && setext1.hasMatch(line)) {
      out.last = '# ${previous.trim()}';
      continue;
    }
    if (plainPrevious && setext2.hasMatch(line)) {
      out.last = '## ${previous.trim()}';
      continue;
    }
    out.add(line.replaceFirst(heading56, '####'));
  }
  return out.join('\n');
}

/// Bloki dokumentu (w tle): tekst w rozpoznanym kodowaniu, gramatyka wiadomości bez limitu
/// długości (budżet kroków parsera i tak trzyma czas liniowy).
List<MdBlock> markdownDocumentBlocks(Uint8List bytes) {
  final detected = detectCharset(bytes);
  final text = decodeText(bytes, detected.bom, bytes.length, detected.charset);
  final source = documentMarkdown(text);
  final md = markdownToMd(
    source,
    options: const MarkdownOptions(maxLength: null),
  );
  return parseMd(md, source: source);
}
