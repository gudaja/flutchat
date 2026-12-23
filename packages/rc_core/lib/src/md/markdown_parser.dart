import 'package:rc_core/src/md/autolink.dart';
import 'package:rc_core/src/md/markdown_options.dart';
import 'package:rc_core/src/md/markdown_tables.g.dart';

/// Rozkłada tekst wiadomości tak jak serwer: wynik ma postać pola `md` (lista węzłów JSON).
///
/// Wierny port gramatyki `@rocket.chat/message-parser` 0.33.1 z Rocket.Chat 9.1.2 (peggy, bez
/// pamięci podręcznej), łącznie ze znacznikami blokującymi powtórne wejście w pogrubienie,
/// kursywę, przekreślenie i linki. Pracuje na jednostkach UTF-16, więc zakresy `fallback`
/// zgadzają się z serwerem.
///
/// Nigdy nie rzuca. Pusty tekst daje pustą listę. Tekst dłuższy niż
/// [MarkdownOptions.maxLength] nie jest rozkładany (jak na serwerze i w kliencie mobilnym):
/// każda linia staje się akapitem ze zwykłym tekstem. Tak samo kończy się rozkład, który
/// przekroczy budżet kroków ([markdownStepBudget]), od bloku, w którym to się stało: dzięki
/// temu czas jest najwyżej liniowy względem długości tekstu, a złośliwe wejście (tysiące `*`,
/// `[`, `>`) nie powoduje wykładniczego cofania. Głębokość rekurencji ogranicza sama gramatyka.
///
/// [now] i [localTimeIsUtc] służą testom: data ISO bez strefy (`<t:2025-01-01T10:00:00>`)
/// serwer liczy w swojej strefie, a klient w strefie urządzenia; godzina ze strefą
/// (`<t:10:00+02:00>`) liczy się od bieżącej daty UTC. Sama godzina bez strefy (`<t:10:00>`)
/// daje na serwerze 9.1.2 znacznik `0` i tak samo tutaj.
List<Map<String, Object?>> markdownToMd(
  String text, {
  MarkdownOptions options = const MarkdownOptions(),
  DateTime Function()? now,
  bool localTimeIsUtc = false,
}) => parseMarkdownDetailed(
  text,
  options: options,
  now: now,
  localTimeIsUtc: localTimeIsUtc,
).md;

/// [markdownToMd] z informacją, ile kroków zużył rozkład i czy skończył się budżet (wtedy
/// część tekstu od bloku, w którym to się stało, jest zwykłym tekstem). Dla testów i pomiarów.
({List<Map<String, Object?>> md, int steps, bool exhausted})
parseMarkdownDetailed(
  String text, {
  MarkdownOptions options = const MarkdownOptions(),
  DateTime Function()? now,
  bool localTimeIsUtc = false,
}) {
  if (text.isEmpty) return (md: [], steps: 0, exhausted: false);
  final limit = options.maxLength;
  if (limit != null && text.length > limit) {
    return (md: _plainLines(text, 0), steps: 0, exhausted: false);
  }
  final grammar = _Grammar(
    text,
    options,
    markdownStepBudget(text.length),
    now ?? DateTime.now,
    localTimeIsUtc,
  );
  try {
    final md = grammar.start();
    return (md: md, steps: grammar.steps, exhausted: grammar.exhausted);
  } on Object {
    // Błąd w porcie gramatyki nie może zepsuć wyświetlania: zostaje zwykły tekst.
    return (md: _plainLines(text, 0), steps: grammar.steps, exhausted: true);
  }
}

/// Budżet kroków parsera dla tekstu o [length] jednostkach UTF-16.
///
/// Krok to wejście w regułę albo jeden znak przejrzany w pętli. Wiadomości z korpusu zgodności
/// zużywają do ok. 100 kroków na znak (krótkie do 50, długie zwykle 10–30); więcej potrzebują
/// tylko teksty patologiczne, na których gramatyka jest kwadratowa (np. `*a*a*a…`, `[] [] […`).
/// Dla 10 000 znaków budżet to ok. 5 mln kroków, czyli najwyżej kilkaset milisekund.
int markdownStepBudget(int length) => 500 * length + 100000;

typedef _Node = Map<String, Object?>;

_Node _plain(String value) => {'type': 'PLAIN_TEXT', 'value': value};

_Node _paragraph(List<Object?> value) => {'type': 'PARAGRAPH', 'value': value};

_Node _link(String src, [List<Object?>? label]) => {
  'type': 'LINK',
  'value': {
    'src': _plain(src),
    'label': label ?? [_plain(src)],
  },
};

_Node _emoji(String shortCode, String written) => {
  'type': 'EMOJI',
  'value': _plain(written),
  'shortCode': shortCode,
};

/// Każda linia jako akapit ze zwykłym tekstem, pusta linia jako `LINE_BREAK` (tak dzieli tekst
/// serwer). Używane, gdy tekstu nie wolno albo nie warto rozkładać.
List<_Node> _plainLines(String text, int from) {
  final out = <_Node>[];
  var pos = from;
  final n = text.length;
  while (pos < n) {
    var end = pos;
    while (end < n) {
      final c = text.codeUnitAt(end);
      if (c == 0x0A || c == 0x0D) break;
      end++;
    }
    final line = text.substring(pos, end);
    var next = end;
    if (next < n) {
      next += text.startsWith('\r\n', next) ? 2 : 1;
    }
    if (line.trim().isEmpty && end < n) {
      out.add({'type': 'LINE_BREAK'});
    } else {
      out.add(_paragraph([_plain(line)]));
    }
    pos = next;
  }
  return out;
}

final class _BudgetExceeded implements Exception {
  const _BudgetExceeded();
}

bool _inRanges(int c, List<int> ranges) {
  var lo = 0;
  var hi = (ranges.length >> 1) - 1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (c < ranges[mid * 2]) {
      hi = mid - 1;
    } else if (c > ranges[mid * 2 + 1]) {
      lo = mid + 1;
    } else {
      return true;
    }
  }
  return false;
}

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;
bool _isHex(int c) =>
    _isDigit(c) || (c >= 0x41 && c <= 0x46) || (c >= 0x61 && c <= 0x66);
bool _isAlphaDigit(int c) =>
    _isDigit(c) || (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
bool _isAsciiAlpha(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
bool _isSpace(int c) => c == 0x20 || c == 0x09 || c == 0xA0;
bool _isEolChar(int c) => c == 0x0A || c == 0x0D;

/// `AnyText = [\x20-\x27\x2B-\x40\x41-\x5A\x61-\x7A] / NonASCII`.
bool _isAnyText(int c) =>
    (c >= 0x20 && c <= 0x27) ||
    (c >= 0x2B && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    c >= 0x80;

bool _isAlphaNumeric(int c) =>
    c >= 0 &&
    (_inRanges(c, alphaCharRanges) || _inRanges(c, decimalNumberRanges));

bool _isAlphaNumericOrMark(int c) =>
    c >= 0 &&
    (_inRanges(c, alphaCharRanges) ||
        _inRanges(c, emojiCharRanges) ||
        _inRanges(c, markCharRanges) ||
        _inRanges(c, decimalNumberRanges));

/// `Extra = [.,!%~*\"':;()=~]`.
bool _isExtra(int c) =>
    c == 0x2E ||
    c == 0x2C ||
    c == 0x21 ||
    c == 0x25 ||
    c == 0x7E ||
    c == 0x2A ||
    c == 0x22 ||
    c == 0x27 ||
    c == 0x3A ||
    c == 0x3B ||
    c == 0x28 ||
    c == 0x29 ||
    c == 0x3D;

/// `Safe = [$@&+\__#?-]`.
bool _isSafe(int c) =>
    c == 0x24 ||
    c == 0x40 ||
    c == 0x26 ||
    c == 0x2B ||
    c == 0x5F ||
    c == 0x23 ||
    c == 0x3F ||
    c == 0x2D;

/// `[*\[\/\]\^_`{}~]` z reguł adresów.
bool _isUrlPunct(int c) =>
    c == 0x2A ||
    c == 0x5B ||
    c == 0x2F ||
    c == 0x5D ||
    c == 0x5E ||
    c == 0x5F ||
    c == 0x60 ||
    c == 0x7B ||
    c == 0x7D ||
    c == 0x7E;

/// `LocalPartSpecialChars = [!#$%&'*+/=?^_\`{|}~-]`.
bool _isLocalSpecial(int c) =>
    c == 0x21 ||
    (c >= 0x23 && c <= 0x27) ||
    c == 0x2A ||
    c == 0x2B ||
    c == 0x2F ||
    c == 0x3D ||
    c == 0x3F ||
    (c >= 0x5E && c <= 0x60) ||
    (c >= 0x7B && c <= 0x7E) ||
    c == 0x2D;

bool _isVs(int c) => c >= 0xFE00 && c <= 0xFE0F;

/// Emotikony w kolejności alternatyw gramatyki, pogrupowane po pierwszym znaku.
const _emoticons = <int, List<(String, String)>>{
  0x3A: [
    (':-D', 'smiley'),
    (':D', 'smiley'),
    (":')", 'joy'),
    (":'-)", 'joy'),
    (':-)', 'slight_smile'),
    (':)', 'slight_smile'),
    (':]', 'slight_smile'),
    (':-*', 'kissing_heart'),
    (':*', 'kissing_heart'),
    (':^*', 'kissing_heart'),
    (':-P', 'stuck_out_tongue'),
    (':P', 'stuck_out_tongue'),
    (':-Þ', 'stuck_out_tongue'),
    (':Þ', 'stuck_out_tongue'),
    (':-b', 'stuck_out_tongue'),
    (':b', 'stuck_out_tongue'),
    (':-(', 'disappointed'),
    (':(', 'disappointed'),
    (':-[', 'disappointed'),
    (':[', 'disappointed'),
    (':-/', 'confused'),
    (':-.', 'confused'),
    (':/', 'confused'),
    (r':\', 'confused'),
    (':L', 'confused'),
    (":'(", 'cry'),
    (':@', 'angry'),
    (r':$', 'flushed'),
    (':-X', 'no_mouth'),
    (':X', 'no_mouth'),
    (':-#', 'no_mouth'),
    (':#', 'no_mouth'),
    (':-O', 'open_mouth'),
    (':O', 'open_mouth'),
  ],
  0x3B: [
    (';)', 'wink'),
    (';-)', 'wink'),
    (';-]', 'wink'),
    (';]', 'wink'),
    (';D', 'wink'),
    (';^)', 'wink'),
    (';(', 'cry'),
    (';-(', 'cry'),
  ],
  0x3C: [('</3', 'broken_heart'), ('<3', 'heart')],
  0x3E: [
    ('>:)', 'laughing'),
    ('>;)', 'laughing'),
    ('>:-)', 'laughing'),
    ('>=)', 'laughing'),
    ('>.<', 'persevere'),
    ('>:P', 'stuck_out_tongue_winking_eye'),
    (r'>:\', 'confused'),
    ('>;/', 'confused'),
    ('>:(', 'angry'),
    ('>:-(', 'angry'),
    ('>:[', 'disappointed'),
    ('>:O', 'open_mouth'),
  ],
  0x3D: [
    ('=D', 'smiley'),
    ('=]', 'slight_smile'),
    ('=)', 'slight_smile'),
    ('=*', 'kissing_heart'),
    ('=P', 'stuck_out_tongue'),
    ('=(', 'disappointed'),
    ('=/', 'confused'),
    (r'=\', 'confused'),
    ('=L', 'confused'),
    (r'=$', 'flushed'),
    ('=X', 'no_mouth'),
    ('=#', 'no_mouth'),
  ],
  0x44: [('D:', 'fearful')],
  0x42: [('B-)', 'sunglasses'), ('B)', 'sunglasses'), ('B-D', 'sunglasses')],
  0x38: [('8)', 'sunglasses'), ('8-)', 'sunglasses'), ('8-D', 'sunglasses')],
  0x27: [
    ("':)", 'sweat_smile'),
    ("':-)", 'sweat_smile'),
    ("'=)", 'sweat_smile'),
    ("':D", 'sweat_smile'),
    ("':-D", 'sweat_smile'),
    ("'=D", 'sweat_smile'),
    ("':(", 'sweat'),
    ("':-(", 'sweat'),
    ("'=(", 'sweat'),
  ],
  0x4F: [
    ('O:-)', 'innocent'),
    ('O:)', 'innocent'),
    ('O;-)', 'innocent'),
    ('O=)', 'innocent'),
    ('O:-3', 'innocent'),
    ('O:3', 'innocent'),
    ('O_O', 'open_mouth'),
  ],
  0x30: [
    ('0:-3', 'innocent'),
    ('0:3', 'innocent'),
    ('0:-)', 'innocent'),
    ('0:)', 'innocent'),
    ('0;^)', 'innocent'),
    ('0;-)', 'innocent'),
  ],
  0x2A: [
    ('*-)', 'wink'),
    ('*)', 'wink'),
    (r'*\0/*', 'person_gesturing_ok'),
    (r'*\O/*', 'person_gesturing_ok'),
  ],
  0x58: [
    ('X-P', 'stuck_out_tongue_winking_eye'),
    ('X)', 'dizzy_face'),
    ('X-)', 'dizzy_face'),
  ],
  0x23: [('#-)', 'dizzy_face'), ('#)', 'dizzy_face')],
  0x25: [('%-)', 'dizzy_face'), ('%)', 'dizzy_face')],
  0x28: [('(y)', 'thumbsup')],
  0x2D: [
    ('-___-', 'expressionless'),
    ('-__-', 'expressionless'),
    ('-_-', 'expressionless'),
  ],
  0x5C: [(r'\0\/', 'person_gesturing_ok'), (r'\O\/', 'person_gesturing_ok')],
};

/// Znaki pierwszej alternatywy `UnicodeEmojiTextPresentation` (wymagają U+FE0F).
bool _isTextPresentation(int c) =>
    c == 0x00A9 ||
    c == 0x00AE ||
    c == 0x203C ||
    c == 0x2049 ||
    c == 0x2122 ||
    c == 0x2139 ||
    (c >= 0x2196 && c <= 0x2199) ||
    (c >= 0x21A9 && c <= 0x21AA) ||
    c == 0x24C2 ||
    (c >= 0x25AA && c <= 0x25AB) ||
    c == 0x25B6 ||
    c == 0x25C0 ||
    (c >= 0x25FB && c <= 0x25FE) ||
    (c >= 0x2934 && c <= 0x2935) ||
    (c >= 0x2B05 && c <= 0x2B07) ||
    c == 0x2B50 ||
    c == 0x2B55 ||
    c == 0x3030 ||
    c == 0x303D ||
    c == 0x3297 ||
    c == 0x3299;

final _leadingSpace = RegExp(r'^\s+');
final _trailingSpace = RegExp(r'\s+$');

/// `String.prototype.trim() !== ''` z JS (inne białe znaki niż `String.trim` w Darcie).
bool _hasNonSpace(String text) => text.replaceFirst(_leadingSpace, '') != '';

/// Wynik `| 0` w JS: obcięcie do liczby całkowitej ze znakiem na 32 bitach.
int _toInt32(num value) {
  if (value.isNaN || value.isInfinite) return 0;
  return value.truncate().toSigned(32);
}

final class _Grammar {
  _Grammar(this.s, this.o, this.budget, this.now, this.localTimeIsUtc)
    : n = s.length;

  final String s;
  final int n;
  final MarkdownOptions o;
  final int budget;
  final DateTime Function() now;
  final bool localTimeIsUtc;

  int pos = 0;
  int steps = 0;
  bool exhausted = false;
  bool skipBold = false;
  bool skipItalic = false;
  bool skipStrikethrough = false;
  bool skipReferences = false;
  String codeFence = '';

  void tick([int count = 1]) {
    steps += count;
    if (steps > budget) throw const _BudgetExceeded();
  }

  int at(int i) => i < n ? s.codeUnitAt(i) : -1;

  bool lit(String text) {
    if (!s.startsWith(text, pos)) return false;
    pos += text.length;
    return true;
  }

  bool peek(String text) => s.startsWith(text, pos);

  // --- Start -----------------------------------------------------------------------------

  List<_Node> start() {
    try {
      final big = bigEmoji();
      if (big != null && pos == n) return [big];
    } on _BudgetExceeded {
      exhausted = true;
      return _plainLines(s, 0);
    }
    pos = 0;
    final out = <_Node>[];
    while (pos < n) {
      final from = pos;
      _Node? block;
      try {
        block = blocks() ?? paragraph() ?? eolParagraph();
      } on _BudgetExceeded {
        exhausted = true;
        block = null;
      }
      if (block == null) {
        skipBold = skipItalic = skipStrikethrough = skipReferences = false;
        out.addAll(_plainLines(s, from));
        break;
      }
      out.add(block);
    }
    return out;
  }

  _Node? eolParagraph() => eol() ? _paragraph([_plain('')]) : null;

  bool eol() {
    final c = at(pos);
    if (c == 0x0D) {
      pos += at(pos + 1) == 0x0A ? 2 : 1;
      return true;
    }
    if (c == 0x0A) {
      pos++;
      return true;
    }
    return false;
  }

  bool atEol(int i) => _isEolChar(at(i));

  // --- BigEmoji --------------------------------------------------------------------------

  _Node? bigEmoji() {
    tick();
    final p0 = pos;
    skipEolOrSpace();
    final list = <Object?>[];
    while (list.length < 3) {
      final e = emoji() ?? emoticon();
      if (e == null) break;
      list.add(e);
      skipEolOrSpace();
    }
    if (list.isEmpty) {
      pos = p0;
      return null;
    }
    return {'type': 'BIG_EMOJI', 'value': list};
  }

  void skipEolOrSpace() {
    while (true) {
      tick();
      if (eol()) continue;
      if (_isSpace(at(pos))) {
        pos++;
        continue;
      }
      return;
    }
  }

  // --- Bloki -----------------------------------------------------------------------------

  _Node? blocks() {
    tick();
    return blockquote() ??
        blockSpoiler() ??
        longCode() ??
        code() ??
        horizontalRule() ??
        table() ??
        heading() ??
        tasks() ??
        orderedList() ??
        unorderedList() ??
        katex() ??
        lineBreak();
  }

  _Node? blockquote() {
    final lines = <Object?>[];
    while (true) {
      final line = blockquoteLine();
      if (line == null) break;
      lines.add(line);
    }
    return lines.isEmpty ? null : {'type': 'QUOTE', 'value': lines};
  }

  _Node? blockquoteLine() {
    tick();
    final p0 = pos;
    if (at(pos) != 0x3E) return null;
    pos++;
    while (at(pos) == 0x20 || at(pos) == 0x09) {
      pos++;
    }
    if (eol()) return _paragraph([_plain('')]);
    final p = paragraph();
    if (p != null) return p;
    pos = p0;
    return null;
  }

  _Node? blockSpoiler() {
    tick();
    final p0 = pos;
    if (!lit('||') || !eol()) {
      pos = p0;
      return null;
    }
    final items = <Object?>[];
    while (!peek('||')) {
      final p = paragraph();
      if (p == null) break;
      items.add(p);
    }
    if (items.isEmpty) {
      pos = p0;
      return null;
    }
    eol();
    if (!lit('||')) {
      pos = p0;
      return null;
    }
    return {'type': 'SPOILER_BLOCK', 'value': items};
  }

  String? codeLanguage() {
    final p0 = pos;
    while (true) {
      final c = at(pos);
      if (_isAlphaDigit(c) ||
          c == 0x20 ||
          c == 0x5F ||
          c == 0x2D ||
          c == 0x2E) {
        pos++;
        tick();
      } else {
        break;
      }
    }
    return pos > p0 ? s.substring(p0, pos) : null;
  }

  _Node _code(List<Object?> lines, String? language) => {
    'type': 'CODE',
    'language': language == null || language.isEmpty ? 'none' : language,
    'value': lines,
  };

  _Node _codeLine(String text) => {'type': 'CODE_LINE', 'value': _plain(text)};

  _Node? longCode() {
    tick();
    final p0 = pos;
    var k = 0;
    while (at(pos + k) == 0x60) {
      k++;
    }
    if (k < 4) return null;
    codeFence = s.substring(pos, pos + k);
    pos += k;
    final language = codeLanguage();
    if (!eol()) {
      pos = p0;
      return null;
    }
    final lines = <Object?>[];
    while (true) {
      tick();
      final lineStart = pos;
      if (longCodeClose()) {
        pos = lineStart;
        break;
      }
      while (pos < n && !atEol(pos)) {
        pos++;
        tick();
      }
      final text = s.substring(lineStart, pos);
      if (!eol()) {
        pos = lineStart;
        break;
      }
      lines.add(_codeLine(text));
    }
    if (lines.isEmpty || !longCodeClose()) {
      pos = p0;
      return null;
    }
    return _code(lines, language);
  }

  bool longCodeClose() {
    final p0 = pos;
    var k = 0;
    while (at(pos + k) == 0x60) {
      k++;
    }
    if (k == 0 || s.substring(pos, pos + k) != codeFence) return false;
    pos += k;
    while (at(pos) == 0x20 || at(pos) == 0x09) {
      pos++;
    }
    if (pos < n && !atEol(pos)) {
      pos = p0;
      return false;
    }
    return true;
  }

  _Node? code() {
    tick();
    final p0 = pos;
    if (!lit('```')) return null;
    final language = codeLanguage();
    if (!eol()) {
      pos = p0;
      return null;
    }
    final lines = <Object?>[];
    while (true) {
      final line = codeLine();
      if (line == null) break;
      lines.add(line);
    }
    if (lines.isEmpty || !eol() || !lit('```')) {
      pos = p0;
      return null;
    }
    return _code(lines, language);
  }

  _Node? codeLine() {
    tick();
    final chunk = codeChunk();
    if (chunk != null) return _codeLine(chunk);
    if (at(pos) != 0x0A) return null;
    final p0 = pos;
    pos++;
    final next = codeChunk();
    if (next != null) return _codeLine(next);
    if (!peek('```')) return _codeLine('');
    pos = p0;
    return null;
  }

  String? codeChunk() {
    final p0 = pos;
    bool isPlain(int c) => c >= 0 && c != 0x60 && c != 0x0D && c != 0x0A;
    bool isEnd(int c) => c < 0 || c == 0x0D || c == 0x0A;
    while (true) {
      tick();
      final c = at(pos);
      if (isPlain(c)) {
        pos++;
        continue;
      }
      if (c != 0x60) break;
      final c1 = at(pos + 1);
      if (isPlain(c1)) {
        pos += 2;
        continue;
      }
      if (c1 == 0x60) {
        final c2 = at(pos + 2);
        if (isPlain(c2)) {
          pos += 3;
          continue;
        }
        if (isEnd(c2)) {
          pos += 2;
          continue;
        }
        break;
      }
      if (isEnd(c1)) {
        pos++;
        continue;
      }
      break;
    }
    return pos > p0 ? s.substring(p0, pos) : null;
  }

  _Node? horizontalRule() {
    tick();
    final p0 = pos;
    while (at(pos) == 0x20 || at(pos) == 0x09) {
      pos++;
    }
    final markers = pos;
    while (at(pos) == 0x2D) {
      pos++;
      tick();
    }
    if (pos - markers < 3) {
      pos = p0;
      return null;
    }
    final markersEnd = pos;
    while (at(pos) == 0x20 || at(pos) == 0x09) {
      pos++;
    }
    if (!eol() && pos < n) {
      pos = p0;
      return null;
    }
    return {
      'type': 'HORIZONTAL_RULE',
      'fallback': [markers, markersEnd],
    };
  }

  _Node? table() {
    tick();
    final p0 = pos;
    final header = tableRowLine();
    if (header == null) return null;
    final aligns = tableDelimiterRow();
    if (aligns == null) {
      pos = p0;
      return null;
    }
    final body = <List<List<Object?>>>[];
    while (true) {
      final row = tableRowLine();
      if (row == null) break;
      body.add(row);
    }
    _Node cell(List<Object?> value, String? align) => {
      'type': 'TABLE_CELL',
      'align': ?align,
      'value': _trimCell(value),
    };
    return {
      'type': 'TABLE',
      'value': {
        'header': [
          for (var i = 0; i < header.length; i++)
            cell(header[i], i < aligns.length ? aligns[i] : null),
        ],
        'rows': [
          for (final cells in body)
            {
              'type': 'TABLE_ROW',
              'value': [
                for (var i = 0; i < header.length; i++)
                  cell(
                    i < cells.length ? cells[i] : const [],
                    i < aligns.length ? aligns[i] : null,
                  ),
              ],
            },
        ],
      },
      'fallback': [p0, pos],
    };
  }

  List<Object?> _trimCell(List<Object?> value) {
    final result = [...value];
    if (result.isNotEmpty && _isPlain(result.first)) {
      final trimmed = _text(result.first).replaceFirst(_leadingSpace, '');
      if (trimmed.isEmpty) {
        result.removeAt(0);
      } else {
        result[0] = _plain(trimmed);
      }
    }
    if (result.isNotEmpty && _isPlain(result.last)) {
      final trimmed = _text(result.last).replaceFirst(_trailingSpace, '');
      if (trimmed.isEmpty) {
        result.removeLast();
      } else {
        result[result.length - 1] = _plain(trimmed);
      }
    }
    return result;
  }

  List<List<Object?>>? tableRowLine() {
    tick();
    final p0 = pos;
    if (at(pos) != 0x7C) return null;
    pos++;
    final cells = <List<Object?>>[];
    while (true) {
      final iteration = pos;
      final cell = tableCell();
      if (at(pos) != 0x7C) {
        pos = iteration;
        break;
      }
      pos++;
      cells.add(cell);
    }
    if (cells.isEmpty) {
      pos = p0;
      return null;
    }
    eol();
    return cells;
  }

  List<Object?> tableCell() {
    final items = <Object?>[];
    while (true) {
      tick();
      if (peek(r'\|')) {
        pos += 2;
        items.add(_plain('|'));
        continue;
      }
      final c = at(pos);
      if (c < 0 || c == 0x7C || _isEolChar(c)) break;
      final item = inlineItemPattern() ?? any();
      if (item == null) break;
      items.add(item);
    }
    return reducePlainTexts(items);
  }

  List<String?>? tableDelimiterRow() {
    tick();
    final p0 = pos;
    if (at(pos) != 0x7C) return null;
    pos++;
    final aligns = <String?>[];
    while (true) {
      final iteration = pos;
      while (at(pos) == 0x20 || at(pos) == 0x09) {
        pos++;
      }
      final left = at(pos) == 0x3A;
      if (left) pos++;
      final dashes = pos;
      while (at(pos) == 0x2D) {
        pos++;
        tick();
      }
      if (pos == dashes) {
        pos = iteration;
        break;
      }
      final right = at(pos) == 0x3A;
      if (right) pos++;
      while (at(pos) == 0x20 || at(pos) == 0x09) {
        pos++;
      }
      if (at(pos) != 0x7C) {
        pos = iteration;
        break;
      }
      pos++;
      aligns.add(
        left && right
            ? 'center'
            : right
            ? 'right'
            : left
            ? 'left'
            : null,
      );
    }
    if (aligns.isEmpty) {
      pos = p0;
      return null;
    }
    eol();
    return aligns;
  }

  _Node? heading() {
    tick();
    final p0 = pos;
    var level = 0;
    while (level < 4 && at(pos) == 0x23) {
      level++;
      pos++;
    }
    if (level == 0 || !(at(pos) == 0x20 || at(pos) == 0x09)) {
      pos = p0;
      return null;
    }
    while (at(pos) == 0x20 || at(pos) == 0x09) {
      pos++;
    }
    final items = <Object?>[];
    while (true) {
      final item = inlineItemPattern() ?? any();
      if (item == null) break;
      items.add(item);
    }
    if (items.isEmpty) {
      pos = p0;
      return null;
    }
    eol();
    return {
      'type': 'HEADING',
      'level': level,
      'value': reducePlainTexts(items),
    };
  }

  bool taskFlag(List<bool> out) {
    final c = at(pos);
    if (c == 0x78) {
      out.add(true);
    } else if (c == 0x20) {
      out.add(false);
    } else {
      return false;
    }
    pos++;
    return true;
  }

  bool spacesOrTabs() {
    final p0 = pos;
    while (at(pos) == 0x20 || at(pos) == 0x09) {
      pos++;
    }
    return pos > p0;
  }

  _Node? tasks() {
    final items = <Object?>[];
    while (true) {
      final t = task();
      if (t == null) break;
      items.add(t);
    }
    return items.isEmpty ? null : {'type': 'TASKS', 'value': items};
  }

  _Node? task() {
    tick();
    final p0 = pos;
    final flag = <bool>[];
    if (!lit('- [') || !taskFlag(flag) || !lit(']') || !spacesOrTabs()) {
      pos = p0;
      return null;
    }
    final text = inline();
    if (text == null) {
      pos = p0;
      return null;
    }
    return _task(text, flag.single, nestedLists());
  }

  _Node _task(List<Object?> value, bool status, [List<Object?>? nested]) => {
    'type': 'TASK',
    'status': status,
    'value': value,
    'nested': ?nested,
  };

  _Node _listItem(
    List<Object?> value, [
    Object? number,
    List<Object?>? nested,
  ]) => {
    'type': 'LIST_ITEM',
    'value': value,
    'number': ?number,
    'nested': ?nested,
  };

  /// `parseInt(digits, 10)`: liczba JS, czyli double dla wielkich numerów.
  Object _number(String digits) {
    if (digits.length <= 15) return int.parse(digits);
    final value = double.parse(digits);
    return value.abs() < 9.2e18 ? value.toInt() : value;
  }

  String? digits() {
    final p0 = pos;
    while (_isDigit(at(pos))) {
      pos++;
      tick();
    }
    return pos > p0 ? s.substring(p0, pos) : null;
  }

  _Node? orderedList() {
    final items = <Object?>[];
    while (true) {
      tick();
      final p0 = pos;
      final number = digits();
      if (number == null || !lit('.') || !spacesOrTabs()) {
        pos = p0;
        break;
      }
      final text = inline();
      if (text == null) {
        pos = p0;
        break;
      }
      items.add(_listItem(text, _number(number), nestedLists()));
    }
    return items.isEmpty ? null : {'type': 'ORDERED_LIST', 'value': items};
  }

  _Node? unorderedList() {
    final items = <Object?>[];
    while (true) {
      tick();
      final p0 = pos;
      if (!lit('-') || !spacesOrTabs()) {
        pos = p0;
        break;
      }
      final text = inline();
      if (text == null) {
        pos = p0;
        break;
      }
      items.add(_listItem(text, null, nestedLists()));
    }
    if (items.isEmpty) {
      while (true) {
        tick();
        final p0 = pos;
        if (!lit('*') || !spacesOrTabs()) {
          pos = p0;
          break;
        }
        final text = unorderedListItemContent();
        if (text == null) {
          pos = p0;
          break;
        }
        items.add(_listItem(text, null, nestedLists()));
      }
    }
    return items.isEmpty ? null : {'type': 'UNORDERED_LIST', 'value': items};
  }

  List<Object?>? unorderedListItemContent() {
    tick();
    final p0 = pos;
    final items = <Object?>[];
    while (true) {
      final item = inlineItemPattern() ?? (at(pos) == 0x2A ? null : any());
      if (item == null) break;
      items.add(item);
    }
    if (items.isEmpty || at(pos) == 0x2A) {
      pos = p0;
      return null;
    }
    eol();
    return reducePlainTexts(items);
  }

  List<Object?>? nestedLists() {
    final lines = <(int, String, _Node)>[];
    while (true) {
      tick();
      final p0 = pos;
      var width = 0;
      while (true) {
        final c = at(pos);
        if (c == 0x20) {
          width++;
        } else if (c == 0x09) {
          width += 4 - width % 4;
        } else {
          break;
        }
        pos++;
      }
      if (pos == p0) break;
      final line = nestedListLineItem();
      if (line == null) {
        pos = p0;
        break;
      }
      lines.add((width, line.$1, line.$2));
    }
    return lines.isEmpty ? null : _groupNested(lines);
  }

  (String, _Node)? nestedListLineItem() {
    final p0 = pos;
    final flag = <bool>[];
    if (lit('- [') && taskFlag(flag) && lit(']') && spacesOrTabs()) {
      final text = inline();
      if (text != null) return ('task', _task(text, flag.single));
    }
    pos = p0;
    final number = digits();
    if (number != null && lit('.') && spacesOrTabs()) {
      final text = inline();
      if (text != null) return ('ordered', _listItem(text, _number(number)));
    }
    pos = p0;
    if (lit('-') && spacesOrTabs()) {
      final text = inline();
      if (text != null) return ('-', _listItem(text));
    }
    pos = p0;
    if (lit('*') && spacesOrTabs()) {
      final text = unorderedListItemContent();
      if (text != null) return ('*', _listItem(text));
    }
    pos = p0;
    return null;
  }

  /// `nestedLists` z utils.ts: punkt bardziej wcięty trafia pod najbliższy mniej wcięty.
  List<Object?> _groupNested(List<(int, String, _Node)> lines) {
    final lists = <Object?>[];
    var i = 0;
    while (i < lines.length) {
      tick();
      final marker = lines[i].$2;
      final width = lines[i].$1;
      final items = <Object?>[];
      while (i < lines.length &&
          lines[i].$2 == marker &&
          lines[i].$1 <= width) {
        final itemWidth = lines[i].$1;
        final item = lines[i++].$3;
        final from = i;
        while (i < lines.length && lines[i].$1 > itemWidth) {
          i++;
        }
        items.add(
          from < i
              ? {...item, 'nested': _groupNested(lines.sublist(from, i))}
              : item,
        );
      }
      lists.add({
        'type': switch (marker) {
          'task' => 'TASKS',
          'ordered' => 'ORDERED_LIST',
          _ => 'UNORDERED_LIST',
        },
        'value': items,
      });
    }
    return lists;
  }

  _Node? katex() {
    tick();
    final p0 = pos;
    if (!katexBlockStart()) return null;
    final from = pos;
    while (true) {
      tick();
      final c = at(pos);
      if (c < 0) break;
      if (c != 0x24 && c != 0x5C) {
        pos++;
        continue;
      }
      if (katexBlockEndAhead()) break;
      pos++;
    }
    final content = s.substring(from, pos);
    if (!katexBlockEndAhead()) {
      pos = p0;
      return null;
    }
    pos += 2;
    return {'type': 'KATEX', 'value': content};
  }

  bool katexBlockStart() {
    if (o.katexParenthesisSyntax && lit(r'\[')) return true;
    if (o.katexDollarSyntax && lit(r'$$')) return true;
    return false;
  }

  /// Obie końcówki bloku mają dwa znaki.
  bool katexBlockEndAhead() =>
      (o.katexParenthesisSyntax && peek(r'\]')) ||
      (o.katexDollarSyntax && peek(r'$$'));

  _Node? lineBreak() {
    tick();
    final p0 = pos;
    while (_isSpace(at(pos))) {
      pos++;
    }
    if (!eol()) {
      pos = p0;
      return null;
    }
    return {'type': 'LINE_BREAK'};
  }

  // --- Akapit ----------------------------------------------------------------------------

  _Node? paragraph() {
    final value = inline();
    return value == null ? null : _paragraph(value);
  }

  List<Object?>? inline() {
    tick();
    final items = <Object?>[];
    while (true) {
      final item = inlineItemPattern() ?? any();
      if (item == null) break;
      items.add(item);
    }
    if (items.isEmpty) return null;
    eol();
    return reducePlainTexts(items);
  }

  _Node? any() {
    final c = at(pos);
    if (c < 0 || _isEolChar(c)) return null;
    pos++;
    return _plain(String.fromCharCode(c));
  }

  Object? inlineItemPattern() {
    tick();
    final c = at(pos);
    if (c < 0) return null;
    Object? r;
    switch (c) {
      case 0x20 || 0x09 || 0xA0:
        return whitespace();
      case 0x5C:
        r = escapedTimestampRules() ?? katexInline() ?? escaped();
      case 0x5B:
        r = maybeReferences();
      case 0x3C:
        r = timestampRules() ?? maybeReferences() ?? inlineEmoticon();
      case 0x21:
        r = image();
      case 0x7C:
        r = spoiler();
      case 0x40:
        r = userMentionDirect();
      case 0x60:
        r = inlineCode();
      case 0x2B:
        r = autolinkedPhone();
      case 0x24:
        r = katexInline();
      case 0x3A:
        r = inlineEmoji() ?? inlineEmoticon();
      case 0x2A:
        r = emphasisWithWhitespace() ?? emphasis() ?? inlineEmoticon();
      case 0x7E:
        r = emphasisWithWhitespace() ?? emphasis();
      case 0x2D:
        r = plainRunBeforeEmoticon() ?? inlineEmoticon();
    }
    return r ?? inlineItemSlowPath(c);
  }

  /// Reguły, które dla tego pierwszego znaku już zawiodły w części rozdzielającej, są
  /// pomijane: ich wynik się nie zmienia (gramatyka przywraca znaczniki po każdej próbie).
  Object? inlineItemSlowPath(int c) {
    final triedEmphasis = c == 0x2A || c == 0x7E;
    final triedEmoticon = c == 0x2A || c == 0x2D || c == 0x3A || c == 0x3C;
    return autolinkedEmail() ??
        plainUnderscoreThenDomain() ??
        autolinkedUrl() ??
        (triedEmphasis ? null : emphasisWithWhitespace() ?? emphasis()) ??
        channelMention() ??
        (c == 0x3A ? null : inlineEmoji()) ??
        (c == 0x2D ? null : plainRunBeforeEmoticon()) ??
        (triedEmoticon ? null : inlineEmoticon()) ??
        color() ??
        plainRun();
  }

  _Node? whitespace() {
    final p0 = pos;
    while (_isSpace(at(pos))) {
      pos++;
      tick();
    }
    return pos > p0 ? _plain(s.substring(p0, pos)) : null;
  }

  _Node? escaped() {
    if (at(pos) != 0x5C) return null;
    final c = at(pos + 1);
    if (c == 0x2A ||
        c == 0x5F ||
        c == 0x7E ||
        c == 0x60 ||
        c == 0x23 ||
        c == 0x2E) {
      pos += 2;
      return _plain(String.fromCharCode(c));
    }
    return null;
  }

  _Node? plainRun() {
    final p0 = pos;
    while (true) {
      final c = at(pos);
      if (c < 0 ||
          c == 0x2A ||
          c == 0x5F ||
          c == 0x7E ||
          c == 0x60 ||
          c == 0x3A ||
          c == 0x0A ||
          c == 0x3C ||
          c == 0x5B ||
          c == 0x5D ||
          c == 0x21 ||
          c == 0x20 ||
          c == 0x09 ||
          c == 0xA0 ||
          c == 0x28 ||
          c == 0x29 ||
          c == 0x5C ||
          c == 0x7C) {
        break;
      }
      pos++;
      tick();
    }
    return pos > p0 ? _plain(s.substring(p0, pos)) : null;
  }

  _Node? plainRunBeforeEmoticon() {
    if (at(pos) == 0x2D && at(pos + 1) == 0x5F && at(pos + 2) == 0x2D) {
      if (pos + 3 < n) {
        pos++;
        return _plain('-');
      }
    }
    return null;
  }

  // --- Czas ------------------------------------------------------------------------------

  /// `(Unixtime / ISO8601Date / ISO8601DateWithoutMilliseconds / Timestamp)`: wartość.
  String? date() {
    tick();
    return unixtime() ?? isoDate(true) ?? isoDate(false) ?? hoursTime();
  }

  String? unixtime() {
    for (var i = 0; i < 10; i++) {
      if (!_isDigit(at(pos + i))) return null;
    }
    pos += 10;
    return s.substring(pos - 10, pos);
  }

  int? twoDigits() {
    if (_isDigit(at(pos)) && _isDigit(at(pos + 1))) {
      pos += 2;
      return int.parse(s.substring(pos - 2, pos));
    }
    return null;
  }

  /// `Timezone = ('+'/'-') dd ':' dd` jako przesunięcie w minutach.
  ({int minutes, int hours, bool negative})? timezone() {
    final p0 = pos;
    final c = at(pos);
    if (c != 0x2B && c != 0x2D) return null;
    pos++;
    final h = twoDigits();
    if (h == null || !lit(':')) {
      pos = p0;
      return null;
    }
    final m = twoDigits();
    if (m == null) {
      pos = p0;
      return null;
    }
    return (hours: h, minutes: m, negative: c == 0x2D);
  }

  String? isoDate(bool withMilliseconds) {
    final p0 = pos;
    String? fail() {
      pos = p0;
      return null;
    }

    if (!(_isDigit(at(pos)) &&
        _isDigit(at(pos + 1)) &&
        _isDigit(at(pos + 2)) &&
        _isDigit(at(pos + 3)))) {
      return null;
    }
    final year = int.parse(s.substring(pos, pos + 4));
    pos += 4;
    if (!lit('-')) return fail();
    final month = twoDigits();
    if (month == null || !lit('-')) return fail();
    final day = twoDigits();
    if (day == null || !lit('T')) return fail();
    final hours = twoDigits();
    if (hours == null || !lit(':')) return fail();
    final minutes = twoDigits();
    if (minutes == null || !lit(':')) return fail();
    final seconds = twoDigits();
    if (seconds == null) return fail();
    var ms = 0;
    if (withMilliseconds) {
      if (!lit('.') ||
          !(_isDigit(at(pos)) &&
              _isDigit(at(pos + 1)) &&
              _isDigit(at(pos + 2)))) {
        return fail();
      }
      ms = int.parse(s.substring(pos, pos + 3));
      pos += 3;
    }
    final tz = timezone();
    return _unixSeconds(year, month, day, hours, minutes, seconds, ms, tz);
  }

  String? hoursTime() {
    final p0 = pos;
    final hours = twoDigits();
    if (hours == null || !lit(':')) {
      pos = p0;
      return null;
    }
    final minutes = twoDigits();
    if (minutes == null) {
      pos = p0;
      return null;
    }
    final beforeSeconds = pos;
    var seconds = 0;
    if (lit(':')) {
      final value = twoDigits();
      if (value == null) {
        pos = beforeSeconds;
      } else {
        seconds = value;
      }
    }
    final tz = timezone();
    // Serwer woła `timestampFromHours(h, m, s, tz)`, a brak strefy peggy podaje jako `null`,
    // nie `undefined`: domyślne `timezone = ''` nie działa, `new Date('…T10:00:00null')` jest
    // nieprawidłowe i wynik to 0. Tak zapisuje to serwer 9.1.2, więc tak samo robi parser.
    if (tz == null) return '0';
    final today = now().toUtc();
    return _unixSeconds(
      today.year,
      today.month,
      today.day,
      hours,
      minutes,
      seconds,
      0,
      tz,
    );
  }

  /// `(new Date('rrrr-mm-ddTgg:mm:ss.mmm[strefa]').getTime() / 1000) | 0` z V8.
  String _unixSeconds(
    int year,
    int month,
    int day,
    int hours,
    int minutes,
    int seconds,
    int ms,
    ({int minutes, int hours, bool negative})? tz,
  ) {
    final endOfDay = hours == 24 && minutes == 0 && seconds == 0 && ms == 0;
    final valid =
        month >= 1 &&
        month <= 12 &&
        day >= 1 &&
        day <= 31 &&
        (hours <= 23 || endOfDay) &&
        minutes <= 59 &&
        seconds <= 59 &&
        (tz == null || (tz.hours <= 23 && tz.minutes <= 59));
    if (!valid) return '0';
    final int millis;
    if (tz == null && !localTimeIsUtc) {
      millis = DateTime(
        year,
        month,
        day,
        hours,
        minutes,
        seconds,
        ms,
      ).millisecondsSinceEpoch;
    } else {
      final utc = DateTime.utc(year, month, day, hours, minutes, seconds, ms);
      final offset = tz == null
          ? 0
          : (tz.hours * 60 + tz.minutes) * (tz.negative ? -1 : 1);
      millis = utc.millisecondsSinceEpoch - offset * 60000;
    }
    return _toInt32(millis / 1000).toString();
  }

  String? timestampFormat() {
    final c = at(pos);
    if (c == 0x74 ||
        c == 0x54 ||
        c == 0x64 ||
        c == 0x44 ||
        c == 0x66 ||
        c == 0x46 ||
        c == 0x52) {
      pos++;
      return String.fromCharCode(c);
    }
    return null;
  }

  _Node? timestampRules() {
    tick();
    final p0 = pos;
    if (!lit('<t:')) return null;
    final value = date();
    if (value == null) {
      pos = p0;
      return null;
    }
    final afterDate = pos;
    if (lit(':')) {
      final format = timestampFormat();
      if (format != null && lit('>')) {
        return _timestamp(value, format, p0);
      }
    }
    pos = afterDate;
    if (lit('>')) return _timestamp(value, 't', p0);
    pos = p0;
    return null;
  }

  _Node _timestamp(String value, String format, int from) => {
    'type': 'TIMESTAMP',
    'value': {'timestamp': value, 'format': format},
    'fallback': [from, pos],
  };

  _Node? escapedTimestampRules() {
    tick();
    final p0 = pos;
    if (!lit(r'\<t:')) return null;
    final dateStart = pos;
    if (date() == null) {
      pos = p0;
      return null;
    }
    final raw = s.substring(dateStart, pos);
    final afterDate = pos;
    if (lit(':')) {
      final format = timestampFormat();
      if (format != null && lit('>')) return _plain('<t:$raw:$format>');
    }
    pos = afterDate;
    if (lit('>')) return _plain('<t:$raw>');
    pos = p0;
    return null;
  }

  // --- KaTeX w linii ---------------------------------------------------------------------

  _Node? katexInline() {
    tick();
    final p0 = pos;
    if (!(o.katexParenthesisSyntax && lit(r'\(')) &&
        !(o.katexDollarSyntax && lit(r'$'))) {
      return null;
    }
    // KatexInlineEnd to dowolna z włączonych końcówek, niezależnie od początku.
    bool endAhead() =>
        (o.katexParenthesisSyntax && peek(r'\)')) ||
        (o.katexDollarSyntax && peek(r'$'));
    final from = pos;
    while (true) {
      tick();
      final c = at(pos);
      if (c < 0) break;
      if (c != 0x24 && c != 0x5C && !_isEolChar(c)) {
        pos++;
        continue;
      }
      if (endAhead()) break;
      pos++;
    }
    final content = s.substring(from, pos);
    if (!endAhead()) {
      pos = p0;
      return null;
    }
    pos += o.katexParenthesisSyntax && peek(r'\)') ? 2 : 1;
    return {'type': 'INLINE_KATEX', 'value': content};
  }

  // --- Linki i obrazy --------------------------------------------------------------------

  Object? maybeReferences() {
    if (skipReferences) return null;
    skipReferences = true;
    try {
      return references();
    } finally {
      skipReferences = false;
    }
  }

  _Node? references() {
    tick();
    final p0 = pos;
    if (at(pos) == 0x5B) {
      pos++;
      final title = <Object?>[];
      while (true) {
        final item = linkTitle();
        if (item == null) break;
        title.add(item);
      }
      if (lit('](')) {
        final href = markdownLinkRef();
        if (href != null && lit(')')) {
          return title.isEmpty
              ? _link(href)
              : _link(href, reducePlainTexts(title));
        }
      }
      pos = p0;
      return null;
    }
    if (at(pos) == 0x3C) {
      pos++;
      final href = linkRef();
      if (href != null && lit('|')) {
        final titleStart = pos;
        while (true) {
          final c = at(pos);
          final ok =
              (c >= 0x20 && c <= 0x3B) ||
              c == 0x3D ||
              (c >= 0x3F && c <= 0x7B) ||
              c >= 0x7D;
          if (!ok) break;
          pos++;
          tick();
        }
        if (pos > titleStart) {
          final title = s.substring(titleStart, pos);
          if (lit('>')) return _link(href, [_plain(title)]);
        }
      }
      pos = p0;
      return null;
    }
    return null;
  }

  Object? linkTitle() {
    tick();
    final c = at(pos);
    if (c < 0) return null;
    final w = whitespace();
    if (w != null) return w;
    final e = emphasis();
    if (e != null) return e;
    final p0 = pos;
    while (true) {
      final d = at(pos);
      if (d < 0 ||
          d == 0x5D ||
          d == 0x28 ||
          d == 0x29 ||
          d == 0x2A ||
          d == 0x5F ||
          d == 0x7E ||
          d == 0x20 ||
          d == 0x09 ||
          d == 0x0D ||
          d == 0x0A) {
        break;
      }
      pos++;
      tick();
    }
    if (pos > p0) return _plain(s.substring(p0, pos));
    // !("](" .) !("] [" [^\]]* "](") .
    if (peek('](') && pos + 2 < n) return null;
    if (peek('] [')) {
      var q = pos + 3;
      while (q < n && s.codeUnitAt(q) != 0x5D) {
        q++;
        tick();
      }
      if (s.startsWith('](', q)) return null;
    }
    pos++;
    return _plain(String.fromCharCode(c));
  }

  String? markdownLinkRef() {
    tick();
    final url = markdownLinkUrl();
    if (url != null) return url;
    final p0 = pos;
    if (urlScheme() && markdownLinkUrlBody(onePlus: true)) {
      return s.substring(p0, pos);
    }
    pos = p0;
    final phone = this.phone();
    return phone == null ? null : 'tel:${phone.number}';
  }

  String? linkRef() {
    tick();
    final url = this.url();
    if (url != null) return url;
    final p0 = pos;
    if (urlScheme() && urlBody()) {
      while (urlBody()) {}
      return s.substring(p0, pos);
    }
    pos = p0;
    final phone = this.phone();
    return phone == null ? null : 'tel:${phone.number}';
  }

  /// `$(URLScheme URLAuthority) / $(URLAuthorityHost)`: początek adresu.
  bool urlHead() {
    final p0 = pos;
    if (urlScheme() && urlAuthority()) return true;
    pos = p0;
    if (urlAuthorityHost()) return true;
    pos = p0;
    return false;
  }

  String? markdownLinkUrl() {
    final p0 = pos;
    if (!urlHead()) return null;
    markdownLinkUrlBody(onePlus: false);
    return s.substring(p0, pos);
  }

  /// `MarkdownLinkURLBody` (jedno albo więcej powtórzeń, z [onePlus] co najmniej jedno).
  bool markdownLinkUrlBody({required bool onePlus}) {
    final p0 = pos;
    while (true) {
      tick();
      final c = at(pos);
      if (c < 0) break;
      // !(MarkdownLinkExtra+ (Whitespace / EndOfLine) / Whitespace)
      var q = pos;
      while (_isMarkdownLinkExtra(at(q))) {
        q++;
        tick();
      }
      if (q > pos && (_isSpace(at(q)) || _isEolChar(at(q)))) break;
      if (_isSpace(c)) break;
      if (c == 0x29) break;
      if (_isAnyText(c) || _isUrlPunct(c)) {
        pos++;
        continue;
      }
      if (c == 0x28) {
        final open = pos;
        pos++;
        while (true) {
          final d = at(pos);
          if (d < 0 || _isSpace(d) || _isEolChar(d) || d == 0x29) break;
          if (_isAnyText(d) || _isUrlPunct(d) || d == 0x28) {
            pos++;
            tick();
            continue;
          }
          break;
        }
        if (at(pos) == 0x29) {
          pos++;
          continue;
        }
        pos = open;
      }
      break;
    }
    return !onePlus || pos > p0;
  }

  static bool _isMarkdownLinkExtra(int c) =>
      c == 0x2E ||
      c == 0x2C ||
      c == 0x21 ||
      c == 0x25 ||
      c == 0x2A ||
      c == 0x22 ||
      c == 0x27 ||
      c == 0x3A ||
      c == 0x3B ||
      c == 0x3D;

  _Node? image() {
    tick();
    final p0 = pos;
    if (!lit('![')) return null;
    final title = line();
    if (lit('](')) {
      final href = markdownLinkRef();
      if (href != null && lit(')')) {
        return {
          'type': 'IMAGE',
          'value': {'src': _plain(href), 'label': title ?? _plain(href)},
        };
      }
    }
    pos = p0;
    return null;
  }

  /// `Line = Space* AnyText+ Space*` jako tekst.
  _Node? line() {
    final p0 = pos;
    while (_isSpace(at(pos))) {
      pos++;
    }
    final text = pos;
    while (_isAnyText(at(pos))) {
      pos++;
      tick();
    }
    if (pos == text) {
      pos = p0;
      return null;
    }
    while (_isSpace(at(pos))) {
      pos++;
    }
    return _plain(s.substring(p0, pos));
  }

  String? url() {
    final p0 = pos;
    if (!urlHead()) return null;
    while (urlBody()) {}
    return s.substring(p0, pos);
  }

  bool urlScheme() {
    final p0 = pos;
    var k = 0;
    while (k < 32) {
      final c = at(pos + k);
      if (_isAlphaDigit(c) || c == 0x2B || c == 0x2D) {
        k++;
      } else {
        break;
      }
    }
    if (k == 0 || at(pos + k) != 0x3A) return false;
    pos = p0 + k + 1;
    return true;
  }

  /// `URLBody`: co najmniej jeden znak adresu.
  bool urlBody() {
    final p0 = pos;
    while (true) {
      tick();
      final c = at(pos);
      if (c < 0) break;
      var q = pos;
      while (_isExtra(at(q))) {
        q++;
        tick();
      }
      if (q > pos && (_isSpace(at(q)) || _isEolChar(at(q)) || q >= n)) break;
      if (_isSpace(c)) break;
      if (_isAnyText(c) || _isUrlPunct(c) || c == 0x28) {
        pos++;
        continue;
      }
      break;
    }
    return pos > p0;
  }

  bool urlAuthority() {
    final p0 = pos;
    if (!lit('//')) return false;
    final beforeUser = pos;
    if (!urlUserInfo()) pos = beforeUser;
    if (urlAuthorityHost()) return true;
    pos = p0;
    return false;
  }

  bool urlUserPart() {
    final p0 = pos;
    while (true) {
      final c = at(pos);
      if (_isAlphaDigit(c) || (c != 0x40 && c != 0x2F && _isSafe(c))) {
        pos++;
        tick();
      } else {
        break;
      }
    }
    return pos > p0;
  }

  bool urlUserInfo() {
    final p0 = pos;
    if (!urlUserPart()) return false;
    final beforePassword = pos;
    if (lit(':')) {
      if (!urlUserPart()) pos = beforePassword;
    }
    if (lit('@')) return true;
    pos = p0;
    return false;
  }

  bool urlAuthorityHost() {
    final p0 = pos;
    if (domainName() == null) {
      if (!ipv4ish()) {
        pos = p0;
        return false;
      }
    }
    final beforePort = pos;
    if (lit(':')) {
      if (digits() == null) pos = beforePort;
    }
    return true;
  }

  /// `$(Digits |4, "."|)`.
  bool ipv4ish() {
    final p0 = pos;
    for (var i = 0; i < 4; i++) {
      if (i > 0 && !lit('.')) {
        pos = p0;
        return false;
      }
      if (digits() == null) {
        pos = p0;
        return false;
      }
    }
    return true;
  }

  String? domainName() {
    tick();
    if (lit('localhost')) return 'localhost';
    final p0 = pos;
    if (at(pos) == 0x5F || !domainNameLabel()) {
      pos = p0;
      return null;
    }
    var groups = 0;
    while (true) {
      final group = pos;
      if (!lit('.') || !domainChar()) {
        pos = group;
        break;
      }
      while (domainNameLabel()) {}
      groups++;
    }
    if (groups == 0) {
      pos = p0;
      return null;
    }
    return s.substring(p0, pos);
  }

  bool domainNameLabel() {
    final p0 = pos;
    if (!domainChar()) return false;
    while (domainChar()) {}
    while (true) {
      final dash = pos;
      if (!lit('-') || !domainChar()) {
        pos = dash;
        break;
      }
      while (domainChar()) {}
    }
    return pos > p0;
  }

  bool domainChar() {
    tick();
    final c = at(pos);
    if (c < 0) return false;
    if (_isAlphaDigit(c)) {
      pos++;
      return true;
    }
    if (_isExtra(c)) return false;
    var p = pos;
    if (c == 0x5F || c == 0x2D) {
      p++;
    } else if (_isSafe(c)) {
      return false;
    }
    final d = at(p);
    if (d < 0 ||
        _isEolChar(d) ||
        _isSpace(d) ||
        d == 0x5C ||
        d == 0x2F ||
        d == 0x7C ||
        d == 0x3E ||
        d == 0x3C ||
        d == 0x25 ||
        d == 0x60 ||
        d == 0x5B ||
        d == 0x5D) {
      return false;
    }
    pos = p + 1;
    return true;
  }

  // --- Telefon, e-mail, autolinki --------------------------------------------------------

  ({String text, String number})? phone() {
    tick();
    final p0 = pos;
    if (!lit('+')) return null;
    final number = phoneNumber();
    if (number == null) {
      pos = p0;
      return null;
    }
    return (text: '+${number.text}', number: number.number);
  }

  ({String text, String number})? phonePrefix() {
    final d = digits();
    if (d != null) return (text: d, number: d);
    final p0 = pos;
    if (lit('(')) {
      final inner = digits();
      if (inner != null && lit(')')) return (text: '($inner)', number: inner);
    }
    pos = p0;
    return null;
  }

  ({String text, String number})? phoneNumber() {
    final p0 = pos;
    var prefix = phonePrefix();
    if (prefix != null && lit('-')) {
      final d = digits();
      if (d != null) {
        return (text: '${prefix.text}-$d', number: prefix.number + d);
      }
    }
    pos = p0;
    prefix = phonePrefix();
    if (prefix != null) {
      final afterPrefix = pos;
      final d1 = digits();
      if (d1 != null && lit('-')) {
        final d2 = digits();
        if (d2 != null) {
          return (
            text: '${prefix.text}$d1-$d2',
            number: prefix.number + d1 + d2,
          );
        }
      }
      pos = afterPrefix;
      final d = digits();
      if (d != null) return (text: prefix.text + d, number: prefix.number + d);
    }
    pos = p0;
    final d = digits();
    if (d != null) return (text: d, number: d);
    pos = p0;
    return null;
  }

  _Node? autolinkedPhone() {
    final p = phone();
    if (p == null) return null;
    if (p.number.length < 5) return _plain(p.text);
    return _link('tel:${p.number}', [_plain(p.text)]);
  }

  _Node? autolinkedEmail() {
    tick();
    var q = pos;
    while (true) {
      final c = at(q);
      if (c < 0 || c == 0x20 || c == 0x09 || _isEolChar(c) || c == 0x40) break;
      q++;
      tick();
    }
    if (at(q) != 0x40) return null;
    final p0 = pos;
    lit('mailto:');
    final from = pos;
    if (!localPart() || !lit('@') || domainName() == null) {
      pos = p0;
      return null;
    }
    final email = s.substring(from, pos);
    final href = 'mailto:$email';
    if (!tldAccepts(href, detectIp: false)) return _plain(email);
    return _link(href, [_plain(email)]);
  }

  bool localPartRun() {
    if (!_isAlphaNumericOrMark(at(pos))) return false;
    while (true) {
      final c = at(pos);
      if (_isAlphaNumericOrMark(c) || _isLocalSpecial(c)) {
        pos++;
        tick();
      } else {
        return true;
      }
    }
  }

  bool localPart() {
    if (!localPartRun()) return false;
    while (true) {
      final dot = pos;
      if (!lit('.') || !localPartRun()) {
        pos = dot;
        return true;
      }
    }
  }

  _Node? plainUnderscoreThenDomain() {
    tick();
    final p0 = pos;
    if (!lit('_')) return null;
    final domain = domainName();
    if (domain == null || at(pos) == 0x5F) {
      pos = p0;
      return null;
    }
    return _plain('_$domain');
  }

  _Node? autolinkedUrl() {
    tick();
    var q = pos;
    while (true) {
      final c = at(q);
      if (c < 0 ||
          c == 0x20 ||
          c == 0x09 ||
          _isEolChar(c) ||
          c == 0x3A ||
          c == 0x2E ||
          c == 0x2F ||
          c == 0x40) {
        break;
      }
      q++;
      tick();
    }
    if (!(s.startsWith('://', q) || at(q) == 0x2E)) return null;
    final p0 = pos;
    if (!urlHead()) return null;
    while (autoLinkUrlBody()) {}
    final src = s.substring(p0, pos);
    if (!tldAccepts(
      src,
      detectIp: true,
      validHosts: ['localhost', ...o.customDomains],
    )) {
      return _plain(src);
    }
    final href =
        _canParseUrl(src) ||
            src.startsWith('//') ||
            _absoluteScheme.hasMatch(src)
        ? src
        : '//$src';
    return _link(href, [_plain(src)]);
  }

  bool autoLinkUrlBody() {
    tick();
    final c = at(pos);
    if (c < 0) return false;
    final excluded =
        c == 0x20 ||
        c == 0x09 ||
        _isEolChar(c) ||
        c == 0x2E ||
        c == 0x2C ||
        c == 0x21 ||
        c == 0x25 ||
        c == 0x7E ||
        c == 0x2A ||
        c == 0x22 ||
        c == 0x27 ||
        c == 0x3A ||
        c == 0x3B ||
        c == 0x28 ||
        c == 0x29 ||
        c == 0x3D;
    if (!excluded) {
      pos++;
      return true;
    }
    var q = pos;
    while (_isExtra(at(q))) {
      q++;
      tick();
    }
    if (_isSpace(at(q)) || _isEolChar(at(q)) || q >= n) return false;
    pos++;
    return true;
  }

  // --- Wyróżnienia -----------------------------------------------------------------------

  _Node? emphasisWithWhitespace() {
    tick();
    for (final mark in const [0x2A, 0x5F, 0x7E]) {
      final p0 = pos;
      while (at(pos) == mark) {
        pos++;
      }
      if (pos == p0) continue;
      final spaces = pos;
      while (_isSpace(at(pos))) {
        pos++;
      }
      final closing = pos;
      while (at(pos) == mark) {
        pos++;
      }
      if (spaces == closing || closing == pos) {
        pos = p0;
        continue;
      }
      return _plain(s.substring(p0, pos));
    }
    return null;
  }

  Object? emphasis() => maybeBold() ?? maybeItalic() ?? maybeStrikethrough();

  Object? maybeBold() {
    if (skipBold) return null;
    skipBold = true;
    try {
      return bold();
    } finally {
      skipBold = false;
    }
  }

  Object? maybeItalic() {
    if (skipItalic) return null;
    skipItalic = true;
    try {
      return italic();
    } finally {
      skipItalic = false;
    }
  }

  Object? maybeStrikethrough() {
    if (skipStrikethrough) return null;
    skipStrikethrough = true;
    try {
      return strikethrough();
    } finally {
      skipStrikethrough = false;
    }
  }

  _Node? bold() {
    tick();
    final p0 = pos;
    if (lit('**')) {
      final content = boldContent();
      if (content != null && lit('**')) return content;
      pos = p0;
    }
    if (lit('*')) {
      final content = boldContent();
      if (content != null && lit('*')) return content;
      pos = p0;
    }
    return null;
  }

  _Node? boldContent() {
    final items = <Object?>[];
    while (true) {
      final item =
          boldContentPreferentialItem() ??
          boldPlainRun() ??
          anyBold() ??
          line();
      if (item == null) break;
      items.add(item);
    }
    if (items.isEmpty) return null;
    return {'type': 'BOLD', 'value': reducePlainTexts(items)};
  }

  Object? boldContentPreferentialItem() {
    tick();
    return whitespace() ??
        inlineCode() ??
        timestampRules() ??
        maybeReferences() ??
        userMention() ??
        channelMention() ??
        maybeItalic() ??
        maybeStrikethrough() ??
        emoji() ??
        boldEmoticon();
  }

  _Node? boldEmoticon() {
    final p0 = pos;
    final e = emoticon();
    if (e == null) return null;
    final after = pos;
    final ok = emoticonNeighbor() || boldContentPreferentialItem() != null;
    pos = after;
    if (!ok) {
      pos = p0;
      return null;
    }
    return e;
  }

  _Node? boldPlainRun() {
    final p0 = pos;
    while (true) {
      final c = at(pos);
      if (c < 0 ||
          c == 0x0A ||
          c == 0x2A ||
          c == 0x20 ||
          c == 0x5F ||
          c == 0x7E ||
          c == 0xA0) {
        break;
      }
      pos++;
      tick();
    }
    return pos > p0 ? _plain(s.substring(p0, pos)) : null;
  }

  _Node? anyBold() {
    final c = at(pos);
    if (c < 0 || c == 0x0A || c == 0x2A || c == 0x20) return null;
    pos++;
    return _plain(String.fromCharCode(c));
  }

  Object? italic() {
    tick();
    final p0 = pos;
    // value:$([a-zA-Z0-9]+ [\x5F] [\x5F]?)
    if (_isAlphaDigit(at(pos))) {
      while (_isAlphaDigit(at(pos))) {
        pos++;
        tick();
      }
      if (at(pos) == 0x5F) {
        pos++;
        if (at(pos) == 0x5F) pos++;
        return _plain(s.substring(p0, pos));
      }
      pos = p0;
      return null;
    }
    if (at(pos) != 0x5F) return null;
    for (final marker in const ['__', '_']) {
      pos = p0;
      if (!lit(marker)) continue;
      final items = italicContentItems();
      if (items != null && lit(marker)) {
        final trailing = pos;
        while (marker == '__'
            ? _isAlphaDigit(at(pos))
            : _isAsciiAlpha(at(pos))) {
          pos++;
          tick();
        }
        if (pos > trailing) {
          return reducePlainTexts([
            _plain(marker),
            ...items,
            _plain(marker),
            _plain(s.substring(trailing, pos)),
          ]);
        }
        return {'type': 'ITALIC', 'value': items};
      }
    }
    pos = p0;
    return null;
  }

  List<Object?>? italicContentItems() {
    final items = <Object?>[];
    while (true) {
      final item =
          italicContentPreferentialItem() ??
          italicPlainRun() ??
          anyItalic() ??
          line();
      if (item == null) break;
      items.add(item);
    }
    return items.isEmpty ? null : reducePlainTexts(items);
  }

  Object? italicContentPreferentialItem() {
    tick();
    return whitespace() ??
        inlineCode() ??
        timestampRules() ??
        maybeReferences() ??
        userMention() ??
        channelMention() ??
        maybeBold() ??
        maybeStrikethrough() ??
        emoji() ??
        italicEmoticon();
  }

  _Node? italicEmoticon() {
    final p0 = pos;
    final e = emoticon();
    if (e == null) return null;
    final after = pos;
    final ok =
        emoticonNeighbor() ||
        italicContentPreferentialItem() != null ||
        at(after) == 0x5F;
    pos = after;
    if (!ok) {
      pos = p0;
      return null;
    }
    return e;
  }

  _Node? italicPlainRun() {
    final p0 = pos;
    while (true) {
      final c = at(pos);
      if (c < 0 ||
          c == 0x0A ||
          c == 0x5F ||
          c == 0x20 ||
          c == 0xA0 ||
          c == 0x2A ||
          c == 0x7E) {
        break;
      }
      pos++;
      tick();
    }
    return pos > p0 ? _plain(s.substring(p0, pos)) : null;
  }

  _Node? anyItalic() {
    final c = at(pos);
    if (c < 0 || c == 0x0A || c == 0x5F || c == 0x20) return null;
    pos++;
    return _plain(String.fromCharCode(c));
  }

  _Node? strikethrough() {
    tick();
    final p0 = pos;
    if (lit('~~')) {
      final content = strikethroughContent();
      if (content != null && lit('~~')) return content;
      pos = p0;
    }
    if (lit('~')) {
      final content = strikethroughContent();
      if (content != null && lit('~')) return content;
      pos = p0;
    }
    return null;
  }

  _Node? strikethroughContent() {
    final items = <Object?>[];
    while (true) {
      tick();
      final item =
          strikePlainRunFull() ??
          escapedTimestampRules() ??
          timestampRules() ??
          whitespace() ??
          inlineCode() ??
          maybeReferences() ??
          userMention() ??
          channelMention() ??
          maybeItalic() ??
          maybeBold() ??
          emoji() ??
          emoticon() ??
          anyStrike() ??
          line();
      if (item == null) break;
      items.add(item);
    }
    if (items.isEmpty) return null;
    return {'type': 'STRIKE', 'value': reducePlainTexts(items)};
  }

  _Node? strikePlainRunFull() {
    final p0 = pos;
    while (true) {
      final c = at(pos);
      if (c < 0 ||
          c == 0x0A ||
          c == 0x7E ||
          c == 0x20 ||
          c == 0x2A ||
          c == 0x5F ||
          c == 0x3A ||
          c == 0x60 ||
          c == 0x40 ||
          c == 0x23 ||
          c == 0x5B ||
          c == 0x5D ||
          c == 0x5C ||
          c == 0x3C ||
          c == 0x21 ||
          c == 0x7C ||
          c == 0xD83C ||
          c == 0xD83D ||
          c == 0xD83E ||
          (c >= 0x2300 && c <= 0x27BF)) {
        break;
      }
      pos++;
      tick();
    }
    return pos > p0 ? _plain(s.substring(p0, pos)) : null;
  }

  _Node? anyStrike() {
    final c = at(pos);
    if (c < 0 || c == 0x0A || c == 0x7E || c == 0x20) return null;
    pos++;
    return _plain(String.fromCharCode(c));
  }

  // --- Wzmianki --------------------------------------------------------------------------

  /// `UTF8NamesValidation = $([-_.] / AlphaNumericChar)+`.
  bool utf8Names() {
    final p0 = pos;
    while (true) {
      final c = at(pos);
      if (c == 0x2D || c == 0x5F || c == 0x2E || _isAlphaNumeric(c)) {
        pos++;
        tick();
      } else {
        break;
      }
    }
    return pos > p0;
  }

  _Node? userMentionDirect() {
    tick();
    final p0 = pos;
    if (at(pos) != 0x40) return null;
    while (at(pos) == 0x40) {
      pos++;
    }
    final from = pos;
    if (!utf8Names()) {
      pos = p0;
      return null;
    }
    final beforeServer = pos;
    final c = at(pos);
    if (c == 0x3A || c == 0x40) {
      pos++;
      if (!utf8Names()) pos = beforeServer;
    }
    final user = s.substring(from, pos);
    if (user.endsWith('__')) {
      pos = p0;
      return null;
    }
    return {'type': 'MENTION_USER', 'value': _plain(user)};
  }

  Object? userMention() {
    tick();
    final p0 = pos;
    final t = at(pos);
    if (_isAnyText(t) && at(pos + 1) == 0x40) {
      var q = pos + 1;
      while (at(q) == 0x40) {
        q++;
      }
      final c = at(q);
      if (_isAlphaNumeric(c)) {
        pos = q + 1;
        return _plain('${String.fromCharCode(t)}@${String.fromCharCode(c)}');
      }
    }
    pos = p0;
    return userMentionDirect();
  }

  Object? channelMention() {
    tick();
    final t = at(pos);
    if (_isAnyText(t) && at(pos + 1) == 0x23 && _isAlphaNumeric(at(pos + 2))) {
      final text = s.substring(pos, pos + 3);
      pos += 3;
      return _plain(text);
    }
    final p0 = pos;
    if (!lit('#')) return null;
    final from = pos;
    if (!utf8Names()) {
      pos = p0;
      return null;
    }
    return {'type': 'MENTION_CHANNEL', 'value': _plain(s.substring(from, pos))};
  }

  // --- Spoiler, kod w linii, kolor -------------------------------------------------------

  _Node? spoiler() {
    tick();
    final p0 = pos;
    if (!lit('||')) return null;
    final items = <Object?>[];
    while (!peek('||')) {
      final item = inlineItemPattern() ?? any();
      if (item == null) break;
      items.add(item);
    }
    if (items.isEmpty || !lit('||')) {
      pos = p0;
      return null;
    }
    return {'type': 'SPOILER', 'value': reducePlainTexts(items)};
  }

  _Node? inlineCode() {
    tick();
    final p0 = pos;
    if (at(pos) != 0x60) return null;
    pos++;
    final from = pos;
    while (true) {
      final c = at(pos);
      if (c < 0 || c == 0x60 || c == 0x0A) break;
      pos++;
      tick();
    }
    if (pos == from || at(pos) != 0x60) {
      pos = p0;
      return null;
    }
    final text = s.substring(from, pos);
    pos++;
    return {'type': 'INLINE_CODE', 'value': _plain(text)};
  }

  _Node? color() {
    if (!o.colors) return null;
    final p0 = pos;
    if (!lit('color:#')) return null;
    final from = pos;
    var values = <int>[];
    var pairs = 0;
    while (pairs < 4 && _isHex(at(pos)) && _isHex(at(pos + 1))) {
      values.add(int.parse(s.substring(pos, pos + 2), radix: 16));
      pos += 2;
      pairs++;
    }
    if (pairs < 3) {
      pos = from;
      values = [];
      while (values.length < 4 && _isHex(at(pos))) {
        final digit = s[pos];
        values.add(int.parse('$digit$digit', radix: 16));
        pos++;
      }
      if (values.length < 3) {
        pos = p0;
        return null;
      }
    }
    if (_isAnyText(at(pos))) {
      pos = p0;
      return null;
    }
    return {
      'type': 'COLOR',
      'value': {
        'r': values[0],
        'g': values[1],
        'b': values[2],
        'a': values.length > 3 ? values[3] : 255,
      },
    };
  }

  // --- Emoji -----------------------------------------------------------------------------

  _Node? inlineEmoji() => emoji();

  _Node? emoji() {
    tick();
    final p0 = pos;
    if (at(pos) == 0x3A) {
      pos++;
      final from = pos;
      while (true) {
        final c = at(pos);
        if (_isAlphaDigit(c) ||
            c == 0x2D ||
            c == 0x5F ||
            c == 0x2B ||
            c == 0x2E) {
          pos++;
          tick();
        } else {
          break;
        }
      }
      if (pos > from && at(pos) == 0x3A) {
        final code = s.substring(from, pos);
        pos++;
        return _emoji(code, code);
      }
      pos = p0;
    }
    final unicode = unicodeEmoji();
    if (unicode == null) return null;
    return {'type': 'EMOJI', 'unicode': unicode};
  }

  _Node? emoticon() {
    if (!o.emoticons) return null;
    final group = _emoticons[at(pos)];
    if (group == null) return null;
    for (final (text, code) in group) {
      if (peek(text)) {
        pos += text.length;
        return _emoji(code, text);
      }
    }
    return null;
  }

  /// `EmoticonNeighbor = EndOfLine / Whitespace / [\x2A] / !.` (bez przesuwania).
  bool emoticonNeighbor() {
    final c = at(pos);
    return c < 0 || _isEolChar(c) || _isSpace(c) || c == 0x2A;
  }

  _Node? inlineEmoticon() {
    final p0 = pos;
    final e = emoticon();
    if (e == null) return null;
    final after = pos;
    final ok = emoticonNeighbor() || inlineItemPattern() != null;
    pos = after;
    if (!ok) {
      pos = p0;
      return null;
    }
    return e;
  }

  String? unicodeEmoji() {
    tick();
    final p0 = pos;
    if (tagSequence() || keycapSequence() || zwjSequence()) {
      return s.substring(p0, pos);
    }
    pos = p0;
    if (singleEmoji()) return s.substring(p0, pos);
    pos = p0;
    return null;
  }

  bool optionalVs() {
    if (_isVs(at(pos))) pos++;
    return true;
  }

  bool tagSequence() {
    final p0 = pos;
    if (at(pos) != 0xD83C || at(pos + 1) != 0xDFF4) return false;
    pos += 2;
    var tags = 0;
    while (at(pos) == 0xDB40 &&
        at(pos + 1) >= 0xDC20 &&
        at(pos + 1) <= 0xDC7E) {
      pos += 2;
      tags++;
      tick();
    }
    if (tags > 0 && at(pos) == 0xDB40 && at(pos + 1) == 0xDC7F) {
      pos += 2;
      return true;
    }
    pos = p0;
    return false;
  }

  bool keycapSequence() {
    final p0 = pos;
    final c = at(pos);
    if (!(_isDigit(c) || c == 0x23 || c == 0x2A)) return false;
    pos++;
    if (at(pos) == 0xFE0F) pos++;
    if (at(pos) == 0x20E3) {
      pos++;
      return true;
    }
    pos = p0;
    return false;
  }

  /// `$((UnicodeEmojiZwjComponent [‍])* UnicodeEmojiZwjComponent)`.
  bool zwjSequence() {
    final p0 = pos;
    var last = -1;
    while (true) {
      tick();
      final before = pos;
      if (!zwjComponent()) {
        pos = before;
        break;
      }
      if (at(pos) == 0x200D) {
        pos++;
        continue;
      }
      // Komponent bez łącznika kończy gwiazdkę i jest ostatnim komponentem.
      last = pos;
      break;
    }
    if (last >= 0) {
      pos = last;
      return true;
    }
    pos = p0;
    return false;
  }

  bool zwjComponent() {
    final c = at(pos);
    final d = at(pos + 1);
    var matched = false;
    if (c == 0xD83E && d >= 0xDD00 && d <= 0xDFFF) {
      pos += 2;
      matched = true;
    } else if ((c == 0xD83C && d >= 0xDF00 && d <= 0xDFFF) ||
        (c == 0xD83D && d >= 0xDC00 && d <= 0xDDFF) ||
        (c == 0xD83D && d >= 0xDE00 && d <= 0xDE4F) ||
        (c == 0xD83D && d >= 0xDE80 && d <= 0xDEFF)) {
      pos += 2;
      optionalVs();
      matched = true;
    } else if ((c >= 0x2700 && c <= 0x27BF) ||
        (c >= 0x2600 && c <= 0x26FF) ||
        (c >= 0x2194 && c <= 0x2195) ||
        (c >= 0x2B1B && c <= 0x2B1C)) {
      pos++;
      optionalVs();
      matched = true;
    } else if (c == 0xD83D && ((d >= 0xDFE0 && d <= 0xDFEB) || d == 0xDFF0)) {
      pos += 2;
      optionalVs();
      matched = true;
    }
    if (!matched) return false;
    if (at(pos) == 0xD83C && at(pos + 1) >= 0xDFFB && at(pos + 1) <= 0xDFFF) {
      pos += 2;
    }
    return true;
  }

  /// Pozostałe alternatywy `UnicodeEmoji` (pojedyncze znaki).
  bool singleEmoji() {
    final c = at(pos);
    final d = at(pos + 1);
    if (c == 0xD83D &&
        ((d >= 0xDE00 && d <= 0xDE4F) || (d >= 0xDE80 && d <= 0xDEFF))) {
      pos += 2;
      return optionalVs();
    }
    if ((c >= 0x2300 && c <= 0x23FF) ||
        (c >= 0x2600 && c <= 0x26FF) ||
        (c >= 0x2700 && c <= 0x27BF) ||
        (c >= 0x2B1B && c <= 0x2B1C)) {
      pos++;
      return optionalVs();
    }
    if (c == 0xD83D && ((d >= 0xDFE0 && d <= 0xDFEB) || d == 0xDFF0)) {
      pos += 2;
      return optionalVs();
    }
    if (c == 0xD83C &&
        (d == 0xDCCF ||
            d == 0xDD8E ||
            (d >= 0xDD91 && d <= 0xDD9A) ||
            d == 0xDE01 ||
            (d >= 0xDE32 && d <= 0xDE3A) ||
            (d >= 0xDE50 && d <= 0xDE51))) {
      pos += 2;
      return optionalVs();
    }
    if (_isTextPresentation(c) && d == 0xFE0F) {
      pos += 2;
      return true;
    }
    if (c == 0xD83C &&
        (d == 0xDC04 ||
            (d >= 0xDD70 && d <= 0xDD71) ||
            (d >= 0xDD7E && d <= 0xDD7F) ||
            d == 0xDE02 ||
            d == 0xDE1A ||
            d == 0xDE2F) &&
        at(pos + 2) == 0xFE0F) {
      pos += 3;
      return true;
    }
    if (c == 0xD83C &&
        d >= 0xDDE6 &&
        d <= 0xDDFF &&
        at(pos + 2) == 0xD83C &&
        at(pos + 3) >= 0xDDE6 &&
        at(pos + 3) <= 0xDDFF) {
      pos += 4;
      return true;
    }
    return false;
  }

  // --- reducePlainTexts ------------------------------------------------------------------

  /// `reducePlainTexts` z utils.ts: spłaszcza zagnieżdżone listy, łączy sąsiednie teksty
  /// i zamienia kod emoji stojący przy tekście albo innym emoji na zwykły tekst.
  List<Object?> reducePlainTexts(List<Object?> values) {
    tick(values.length);
    var slow = false;
    for (final v in values) {
      if (v is List || (v is Map && v['type'] == 'EMOJI')) {
        slow = true;
        break;
      }
    }
    final flat = slow
        ? [
            for (final v in values)
              if (v is List) ...v else v,
          ]
        : values;
    final result = <Object?>[];
    final pending = StringBuffer();
    var pendingPlain = false;
    void flush() {
      if (pendingPlain) {
        result.add(_plain(pending.toString()));
        pending.clear();
        pendingPlain = false;
      }
    }

    for (var i = 0; i < flat.length; i++) {
      var current = flat[i];
      if (slow) {
        current = _joinEmoji(
          current,
          i > 0 ? flat[i - 1] : null,
          i + 1 < flat.length ? flat[i + 1] : null,
        );
      }
      if (_isPlain(current)) {
        pending.write(_text(current));
        pendingPlain = true;
      } else {
        flush();
        result.add(current);
      }
    }
    flush();
    return result;
  }

  Object? _joinEmoji(Object? current, Object? previous, Object? next) {
    if (current is! Map || current['type'] != 'EMOJI') return current;
    final value = current['value'];
    if (value is! Map || (previous == null && next == null)) return current;
    bool isEmoji(Object? node) => node is Map && node['type'] == 'EMOJI';
    bool isText(Object? node) => _isPlain(node) && _hasNonSpace(_text(node));
    if (isEmoji(previous) ||
        isEmoji(next) ||
        isText(previous) ||
        isText(next)) {
      final written = value['value'] as String;
      if (current['shortCode'] != written) return _plain(written);
      return _plain(':$written:');
    }
    return current;
  }
}

bool _isPlain(Object? node) => node is Map && node['type'] == 'PLAIN_TEXT';

String _text(Object? node) => (node! as Map)['value'] as String;

final _absoluteScheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]{0,31}://');
final _scheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]*:');

/// `URL.canParse(src)` dla adresów, które daje `AutoLinkURL`: bez `//` może to być tylko
/// `host:port…`, a host zaczynający się literą wygląda wtedy jak schemat niespecjalny, który
/// WHATWG URL zawsze przyjmuje (np. `localhost:3000`).
bool _canParseUrl(String src) => _scheme.hasMatch(src);
