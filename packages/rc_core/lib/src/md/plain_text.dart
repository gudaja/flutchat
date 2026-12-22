import 'package:rc_core/src/md/nodes.dart';

/// Wstawiany przez [plainText] w miejsce ukrytej treści spoilera.
const mdSpoilerPlaceholder = '•••';

final _whitespace = RegExp(r'\s+');

/// Jednowierszowy tekst bloków do podglądu na liście pokoi i do powiadomień.
///
/// Bez znaczników formatowania; białe znaki są zwinięte do pojedynczych spacji.
/// Treść spoilerów zastępuje [mdSpoilerPlaceholder], chyba że [showSpoilers],
/// bo powiadomienie na zablokowanym ekranie nie powinno jej zdradzać.
/// [formatTimestamp] pozwala pokazać czas w języku użytkownika; domyślnie
/// czas lokalny w zapisie `rrrr-mm-dd gg:mm`.
String plainText(
  List<MdBlock> blocks, {
  bool showSpoilers = false,
  String Function(MdTimestamp timestamp)? formatTimestamp,
}) {
  final out = StringBuffer();
  _PlainText(out, showSpoilers, formatTimestamp ?? _defaultTime).blocks(blocks);
  return out.toString().replaceAll(_whitespace, ' ').trim();
}

class _PlainText {
  _PlainText(this.out, this.showSpoilers, this.formatTimestamp);

  final StringBuffer out;
  final bool showSpoilers;
  final String Function(MdTimestamp) formatTimestamp;

  void blocks(List<MdBlock> blocks) {
    for (final block in blocks) {
      this.block(block);
      out.write(' ');
    }
  }

  void block(MdBlock block) {
    switch (block) {
      case MdParagraph(:final children) || MdHeading(:final children):
        inlines(children);
      case MdQuote(:final children):
        blocks(children);
      case MdSpoilerBlock(:final children):
        if (showSpoilers) {
          blocks(children);
        } else {
          out.write(mdSpoilerPlaceholder);
        }
      case MdCode(:final lines):
        out.writeAll(lines.map((line) => line.text), ' ');
      case MdUnorderedList(:final items) || MdOrderedList(:final items):
        for (final item in items) {
          inlines(item.children);
          out.write(' ');
          blocks(item.nested);
        }
      case MdTasks(:final tasks):
        for (final task in tasks) {
          inlines(task.children);
          out.write(' ');
          blocks(task.nested);
        }
      case MdTable(:final header, :final rows):
        cells(header);
        for (final row in rows) {
          cells(row.cells);
        }
      case MdKatex(:final tex):
        out.write(tex);
      case MdBigEmoji(:final emoji):
        out.writeAll(emoji.map((e) => e.text), ' ');
      case MdHorizontalRule() || MdLineBreak():
        break;
    }
  }

  void cells(List<MdTableCell> cells) {
    for (final cell in cells) {
      inlines(cell.children);
      out.write(' ');
    }
  }

  void inlines(List<MdInline> inlines) {
    for (final node in inlines) {
      inline(node);
    }
  }

  void inline(MdInline node) {
    switch (node) {
      case MdText(:final text) ||
          MdFallback(:final text) ||
          MdInlineCode(:final text):
        out.write(text);
      case MdSpoiler(:final children):
        if (showSpoilers) {
          inlines(children);
        } else {
          out.write(mdSpoilerPlaceholder);
        }
      case MdMarkup(:final children):
        inlines(children);
      case MdInlineKatex(:final tex):
        out.write(tex);
      case MdLink(:final url, :final label):
        if (label.isEmpty) {
          out.write(url);
        } else {
          inlines(label);
        }
      case MdImage(:final url, :final alt):
        out.write(alt.isEmpty ? url : alt);
      case MdUserMention(:final username):
        out.write('@$username');
      case MdChannelMention(:final name):
        out.write('#$name');
      case MdEmoji():
        out.write(node.text);
      case MdColor():
        out.write('color:${node.hex}');
      case MdTimestamp():
        out.write(formatTimestamp(node));
    }
  }
}

String _defaultTime(MdTimestamp timestamp) {
  final t = timestamp.time.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  final date =
      '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-'
      '${two(t.day)}';
  final time = '${two(t.hour)}:${two(t.minute)}';
  return switch (timestamp.format) {
    MdTimestampFormat.shortTime => time,
    MdTimestampFormat.longTime => '$time:${two(t.second)}',
    MdTimestampFormat.shortDate || MdTimestampFormat.longDate => date,
    MdTimestampFormat.longDateTime => '$date $time:${two(t.second)}',
    MdTimestampFormat.shortDateTime ||
    MdTimestampFormat.relative => '$date $time',
  };
}
