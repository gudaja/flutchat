import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';

/// Litery bez ogonków dla znaków od U+00C0 do U+017F (`.`: znak bez zmiany poza małą literą).
/// `ł` nie rozkłada się w Unicode na `l` ze znakiem łączącym, więc tabela jest własna.
const _latin =
    // U+00C0–U+00FF
    'aaaaaa.ceeeeiiiidnooooo.ouuuuy..aaaaaa.ceeeeiiiidnooooo.ouuuuy.y'
    // U+0100–U+017F
    'aaaaaaccccccccddddeeeeeeeeeegggggggghhhhiiiiiiiiii..jjkkklllllllll'
    'lnnnnnnnnnoooooo..rrrrrrssssssssttttttuuuuuuuuuuuuwwyyyzzzzzzs';

final Uint16List _table = () {
  final table = Uint16List(0x250);
  for (var c = 0; c < table.length; c++) {
    final lower = String.fromCharCode(c).toLowerCase();
    table[c] = lower.length == 1 ? lower.codeUnitAt(0) : c;
    if (c >= 0xC0 && c < 0xC0 + _latin.length && _latin[c - 0xC0] != '.') {
      table[c] = _latin.codeUnitAt(c - 0xC0);
    }
  }
  // Rumuńskie ș i ț z przecinkiem (U+0218–U+021B).
  table[0x218] = table[0x219] = 0x73;
  table[0x21A] = table[0x21B] = 0x74;
  return table;
}();

/// Tekst do szukania: małe litery i litery bez ogonków (`Zażółć` → `zazolc`). Każda jednostka
/// UTF-16 przechodzi w dokładnie jedną, więc położenia w wyniku są położeniami w [text].
String foldForSearch(String text) {
  final units = Uint16List(text.length);
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c < _table.length) {
      units[i] = _table[c];
    } else if (c < 0xD800 || c > 0xDFFF) {
      final lower = String.fromCharCode(c).toLowerCase();
      units[i] = switch (c) {
        0x0451 || 0x0401 => 0x0435, // ё → е
        _ => lower.length == 1 ? lower.codeUnitAt(0) : c,
      };
    } else {
      units[i] = c;
    }
  }
  return String.fromCharCodes(units);
}

/// Słowa i frazy zapytania po ujednoliceniu. Fraza to tekst w cudzysłowie (`"…"`, `„…”`,
/// `“…”`, `«…»`); niezamknięty cudzysłów obejmuje resztę zapytania.
List<String> searchTerms(String query) {
  const opening = {'"': '"', '„': '”', '“': '”', '«': '»', '”': '”'};
  final terms = <String>[];
  final word = StringBuffer();
  void flush() {
    final term = foldForSearch(word.toString().trim());
    if (term.isNotEmpty && !terms.contains(term)) terms.add(term);
    word.clear();
  }

  String? closing;
  for (final char in query.split('')) {
    if (closing != null) {
      if (char == closing || (closing == '”' && char == '"')) {
        flush();
        closing = null;
      } else {
        word.write(char);
      }
    } else if (opening[char] case final close?) {
      flush();
      closing = close;
    } else if (char.trim().isEmpty) {
      flush();
    } else {
      word.write(char);
    }
  }
  flush();
  return terms;
}

/// Wykluczone słowa i frazy po ujednoliceniu, bez pustych i powtórzeń. Każdy element to
/// jeden napis (bez rozbioru na słowa): fraza wyklucza się tylko w całości.
List<String> searchExclusions(List<String> exclude) => [
  for (final term in {
    for (final text in exclude)
      foldForSearch(text.replaceAll('\n', ' ').trim()),
  })
    if (term.isNotEmpty) term,
];

/// Bity `search_docs.flags`.
abstract final class SearchFlags {
  static const file = 1;
  static const link = 2;
  static const pinned = 4;
}

final _link = RegExp(r'(?:https?://|www\.)\S', caseSensitive: false);

/// Czy [message] trafia do indeksu: zwykła wiadomość z serwera (także szyfrowana), bez
/// wiadomości systemowych.
bool searchable(Message message) =>
    message.delivery == DeliveryStatus.sent && !message.isSystem;

/// Pola wiadomości do szukania w kolejności zapisu w dokumencie.
Iterable<(SearchField, int, String)> searchFields(Message message) sync* {
  yield (SearchField.text, 0, message.text);
  yield (SearchField.author, 0, message.author.username ?? '');
  yield (SearchField.author, 1, message.author.name ?? '');
  for (final (i, attachment) in message.attachments.indexed) {
    if (attachment.isQuote) continue;
    yield (SearchField.attachmentTitle, i, attachment.title ?? '');
    yield (SearchField.attachmentDescription, i, attachment.description ?? '');
  }
  for (final (i, file) in message.files.indexed) {
    yield (SearchField.fileName, i, file.name);
  }
}

/// Treść dokumentu: pola rozdzielone znakiem nowej linii, którego zapytanie nie zawiera, więc
/// trafienie nie przechodzi z jednego pola w drugie.
String searchBody(Message message) => [
  for (final (_, _, value) in searchFields(message))
    if (value.isNotEmpty) foldForSearch(value.replaceAll('\n', ' ')),
].join('\n');

int searchFlags(Message message) =>
    (message.files.isNotEmpty ||
            message.attachments.any(
              (a) => !a.isQuote && (a.type == 'file' || a.titleLink != null),
            )
        ? SearchFlags.file
        : 0) |
    (message.urls.isNotEmpty || _link.hasMatch(message.text)
        ? SearchFlags.link
        : 0) |
    (message.pinned ? SearchFlags.pinned : 0);

/// Wszystkie wystąpienia [terms] w polach [message], posortowane i bez nakładania się.
List<SearchHighlight> searchHighlights(Message message, List<String> terms) {
  final result = <SearchHighlight>[];
  for (final (field, index, value) in searchFields(message)) {
    if (value.isEmpty) continue;
    final folded = foldForSearch(value);
    final ranges = <(int, int)>[];
    for (final term in terms) {
      for (var at = folded.indexOf(term); at >= 0;) {
        ranges.add((at, at + term.length));
        at = folded.indexOf(term, at + 1);
      }
    }
    ranges.sort((a, b) => a.$1.compareTo(b.$1));
    (int, int)? open;
    for (final range in ranges) {
      if (open != null && range.$1 <= open.$2) {
        open = (open.$1, range.$2 > open.$2 ? range.$2 : open.$2);
        continue;
      }
      if (open != null) {
        result.add(SearchHighlight(field, open.$1, open.$2, index: index));
      }
      open = range;
    }
    if (open != null) {
      result.add(SearchHighlight(field, open.$1, open.$2, index: index));
    }
  }
  return result;
}
