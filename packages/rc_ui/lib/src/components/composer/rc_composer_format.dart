import 'package:flutter/services.dart';

/// Formatowanie z paska kompozytora w składni Rocket.Chat
/// (`client/lib/messageBoxFormatting.ts` w 9.1.2), w kolejności paska.
enum RcFormat {
  bold,
  italic,
  strike,
  inlineCode,
  codeBlock,
  bulletedList,
  numberedList,
  link,

  /// Pomoc składni KaTeX (link); tekstu nie zmienia.
  katex,
}

/// Nakłada albo zdejmuje [format] na zaznaczeniu [value].
///
/// Znaczniki obejmują zaznaczenie, a zaznaczenie zostaje na tym samym
/// tekście; bez zaznaczenia kursor staje między znacznikami. Drugie użycie
/// na tym samym tekście zdejmuje znaczniki. Listy działają na całych
/// liniach objętych zaznaczeniem.
TextEditingValue rcApplyFormat(TextEditingValue value, RcFormat format) =>
    switch (format) {
      RcFormat.bold => _toggleWrap(value, '*', '*'),
      RcFormat.italic => _toggleWrap(value, '_', '_'),
      RcFormat.strike => _toggleWrap(value, '~', '~'),
      RcFormat.inlineCode => _toggleWrap(value, '`', '`'),
      RcFormat.codeBlock => _toggleWrap(value, '```\n', '\n```'),
      RcFormat.bulletedList => _toggleLinePrefix(value, ordered: false),
      RcFormat.numberedList => _toggleLinePrefix(value, ordered: true),
      RcFormat.link => _toggleLink(value),
      RcFormat.katex => value,
    };

/// Zaznaczenie jako (początek, koniec); bez zaznaczenia koniec tekstu.
(int, int) _range(TextEditingValue value) {
  final s = value.selection;
  if (!s.isValid) return (value.text.length, value.text.length);
  return (s.start, s.end);
}

TextEditingValue _edit(String text, int start, int end) => TextEditingValue(
  text: text,
  selection: TextSelection(baseOffset: start, extentOffset: end),
);

TextEditingValue _toggleWrap(
  TextEditingValue value,
  String before,
  String after,
) {
  final text = value.text;
  final (start, end) = _range(value);
  final selected = text.substring(start, end);
  // Znaczniki tuż obok zaznaczenia: zdejmujemy je jak `wrapSelection`.
  if (start >= before.length &&
      text.startsWith(before, start - before.length) &&
      text.startsWith(after, end)) {
    final from = start - before.length;
    return _edit(
      text.replaceRange(from, end + after.length, selected),
      from,
      from + selected.length,
    );
  }
  // Zaznaczenie razem ze znacznikami: zostaje sam środek.
  if (selected.length >= before.length + after.length &&
      selected.isNotEmpty &&
      selected.startsWith(before) &&
      selected.endsWith(after)) {
    final inner = selected.substring(
      before.length,
      selected.length - after.length,
    );
    return _edit(
      text.replaceRange(start, end, inner),
      start,
      start + inner.length,
    );
  }
  return _edit(
    text.replaceRange(start, end, '$before$selected$after'),
    start + before.length,
    end + before.length,
  );
}

final _markdownLink = RegExp(r'^\[([^\]]*)\]\([^)]*\)$');

/// `[tekst]()`: kursor w nawiasie na adres, a bez zaznaczenia w nawiasie
/// na tekst. Zaznaczony cały link wraca do samego tekstu.
TextEditingValue _toggleLink(TextEditingValue value) {
  final text = value.text;
  final (start, end) = _range(value);
  final selected = text.substring(start, end);
  final link = _markdownLink.firstMatch(selected);
  if (link != null) {
    final label = link[1]!;
    return _edit(
      text.replaceRange(start, end, label),
      start,
      start + label.length,
    );
  }
  final caret = selected.isEmpty ? start + 1 : start + selected.length + 3;
  return _edit(text.replaceRange(start, end, '[$selected]()'), caret, caret);
}

// Znaczniki list jak `toggleLinePrefix.ts`: punkt `-` albo `*` (bez pola
// zadania `[ ]`), numer `1.`.
const _unorderedMarker = r'[-*][ \t]+(?!\[[ x]\][ \t]+)';
const _orderedMarker = r'\d+\.[ \t]+';
final _unordered = RegExp('^$_unorderedMarker');
final _ordered = RegExp('^$_orderedMarker');
final _anyMarker = RegExp('^(?:$_unorderedMarker|$_orderedMarker)');

TextEditingValue _toggleLinePrefix(
  TextEditingValue value, {
  required bool ordered,
}) {
  final text = value.text;
  final (start, end) = _range(value);
  final blockStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
  final nextBreak = text.indexOf('\n', end);
  final blockEnd = nextBreak == -1 ? text.length : nextBreak;
  final marker = ordered ? _ordered : _unordered;

  final lines = text.substring(blockStart, blockEnd).split('\n');
  final filled = lines.where((l) => l.trim().isNotEmpty).toList();
  final removing = filled.isNotEmpty && filled.every(marker.hasMatch);

  // Dla każdej linii: nowa treść oraz długość starego i nowego znacznika.
  final changed = <(String, int, int)>[];
  var index = 0;
  for (final line in lines) {
    if (removing) {
      final old = marker.matchAsPrefix(line)?.end ?? 0;
      changed.add((line.substring(old), old, 0));
    } else if (filled.isNotEmpty && line.trim().isEmpty) {
      changed.add((line, 0, 0));
    } else {
      final old = _anyMarker.matchAsPrefix(line)?.end ?? 0;
      final prefix = ordered ? '${++index}. ' : '- ';
      changed.add(('$prefix${line.substring(old)}', old, prefix.length));
    }
  }

  // Pozycja po zmianie: w obrębie linii przesuwa się o różnicę znaczników,
  // a pozycja wewnątrz starego znacznika staje za nowym. Początek linii na
  // starcie zaznaczenia zostaje na początku, żeby objąć nowy znacznik.
  int map(int offset, {required bool keepLineStart}) {
    var oldLine = blockStart;
    var newLine = blockStart;
    for (final (i, line) in lines.indexed) {
      final (content, oldLen, newLen) = changed[i];
      if (offset <= oldLine + line.length) {
        final column = offset - oldLine;
        if (column == 0 && keepLineStart) return newLine;
        return newLine + (column <= oldLen ? newLen : column - oldLen + newLen);
      }
      oldLine += line.length + 1;
      newLine += content.length + 1;
    }
    return newLine;
  }

  final block = changed.map((c) => c.$1).join('\n');
  final collapsed = start == end;
  final newStart = map(start, keepLineStart: !collapsed);
  final newEnd = collapsed ? newStart : map(end, keepLineStart: false);
  return _edit(
    text.replaceRange(blockStart, blockEnd, block),
    newStart,
    newEnd,
  );
}
