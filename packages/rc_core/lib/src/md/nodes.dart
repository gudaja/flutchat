import 'package:rc_core/src/md/urls.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/user.dart';

/// Węzeł drzewa treści wiadomości (pole `md` z parsera Rocket.Chat).
///
/// Wszystkie węzły porównują się po wartości.
sealed class MdNode {
  const MdNode();

  /// Bezpośredni potomkowie w kolejności wyświetlania.
  List<MdNode> get childNodes => const [];
}

/// Węzeł blokowy: akapit, nagłówek, lista, tabela itd.
sealed class MdBlock extends MdNode {
  const MdBlock();
}

/// Węzeł wewnątrz akapitu.
sealed class MdInline extends MdNode {
  const MdInline();
}

/// Lista punktowana, numerowana albo lista zadań.
sealed class MdListBlock extends MdBlock {
  const MdListBlock();
}

/// Formatowanie obejmujące inne węzły: pogrubienie, kursywa, przekreślenie, spoiler.
sealed class MdMarkup extends MdInline {
  const MdMarkup(this.children);

  final List<MdInline> children;

  @override
  List<MdNode> get childNodes => children;

  @override
  bool operator ==(Object other) =>
      other is MdMarkup &&
      other.runtimeType == runtimeType &&
      _listEquals(children, other.children);

  @override
  int get hashCode => Object.hash(runtimeType, Object.hashAll(children));
}

// ---------------------------------------------------------------------------
// Bloki

/// `PARAGRAPH`: jedna linia tekstu. Serwer tworzy osobny akapit dla każdej linii.
final class MdParagraph extends MdBlock {
  const MdParagraph(this.children);

  final List<MdInline> children;

  @override
  List<MdNode> get childNodes => children;

  @override
  bool operator ==(Object other) =>
      other is MdParagraph && _listEquals(children, other.children);

  @override
  int get hashCode => Object.hash(MdParagraph, Object.hashAll(children));

  @override
  String toString() => 'MdParagraph($children)';
}

/// `HEADING` z poziomem od 1 do 6.
final class MdHeading extends MdBlock {
  const MdHeading(this.level, this.children);

  final int level;
  final List<MdInline> children;

  @override
  List<MdNode> get childNodes => children;

  @override
  bool operator ==(Object other) =>
      other is MdHeading &&
      level == other.level &&
      _listEquals(children, other.children);

  @override
  int get hashCode => Object.hash(MdHeading, level, Object.hashAll(children));

  @override
  String toString() => 'MdHeading($level, $children)';
}

/// `QUOTE`. Serwer wkłada tu tylko akapity, ale przyjmujemy dowolne bloki.
final class MdQuote extends MdBlock {
  const MdQuote(this.children);

  final List<MdBlock> children;

  @override
  List<MdNode> get childNodes => children;

  @override
  bool operator ==(Object other) =>
      other is MdQuote && _listEquals(children, other.children);

  @override
  int get hashCode => Object.hash(MdQuote, Object.hashAll(children));

  @override
  String toString() => 'MdQuote($children)';
}

/// `SPOILER_BLOCK`: bloki ukryte do kliknięcia.
final class MdSpoilerBlock extends MdBlock {
  const MdSpoilerBlock(this.children);

  final List<MdBlock> children;

  @override
  List<MdNode> get childNodes => children;

  @override
  bool operator ==(Object other) =>
      other is MdSpoilerBlock && _listEquals(children, other.children);

  @override
  int get hashCode => Object.hash(MdSpoilerBlock, Object.hashAll(children));

  @override
  String toString() => 'MdSpoilerBlock($children)';
}

/// `CODE`: blok kodu. [language] jest `null`, gdy autor go nie podał.
final class MdCode extends MdBlock {
  const MdCode(this.lines, {this.language});

  final String? language;
  final List<MdCodeLine> lines;

  @override
  List<MdNode> get childNodes => lines;

  @override
  bool operator ==(Object other) =>
      other is MdCode &&
      language == other.language &&
      _listEquals(lines, other.lines);

  @override
  int get hashCode => Object.hash(MdCode, language, Object.hashAll(lines));

  @override
  String toString() => 'MdCode($language, $lines)';
}

/// `CODE_LINE`: jedna linia bloku kodu, bez formatowania.
final class MdCodeLine extends MdNode {
  const MdCodeLine(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is MdCodeLine && text == other.text;

  @override
  int get hashCode => Object.hash(MdCodeLine, text);

  @override
  String toString() => 'MdCodeLine(${_quote(text)})';
}

/// `UNORDERED_LIST`.
final class MdUnorderedList extends MdListBlock {
  const MdUnorderedList(this.items);

  final List<MdListItem> items;

  @override
  List<MdNode> get childNodes => items;

  @override
  bool operator ==(Object other) =>
      other is MdUnorderedList && _listEquals(items, other.items);

  @override
  int get hashCode => Object.hash(MdUnorderedList, Object.hashAll(items));

  @override
  String toString() => 'MdUnorderedList($items)';
}

/// `ORDERED_LIST`. Numery są w [MdListItem.number].
final class MdOrderedList extends MdListBlock {
  const MdOrderedList(this.items);

  final List<MdListItem> items;

  @override
  List<MdNode> get childNodes => items;

  @override
  bool operator ==(Object other) =>
      other is MdOrderedList && _listEquals(items, other.items);

  @override
  int get hashCode => Object.hash(MdOrderedList, Object.hashAll(items));

  @override
  String toString() => 'MdOrderedList($items)';
}

/// `LIST_ITEM`. [number] zachowuje numer wpisany przez autora (`5.` daje 5).
final class MdListItem extends MdNode {
  const MdListItem(this.children, {this.number, this.nested = const []});

  final List<MdInline> children;
  final int? number;

  /// Listy zagnieżdżone pod tym punktem.
  final List<MdListBlock> nested;

  @override
  List<MdNode> get childNodes => [...children, ...nested];

  @override
  bool operator ==(Object other) =>
      other is MdListItem &&
      number == other.number &&
      _listEquals(children, other.children) &&
      _listEquals(nested, other.nested);

  @override
  int get hashCode => Object.hash(
    MdListItem,
    number,
    Object.hashAll(children),
    Object.hashAll(nested),
  );

  @override
  String toString() => 'MdListItem($number, $children, $nested)';
}

/// `TASKS`: lista zadań z polami wyboru.
final class MdTasks extends MdListBlock {
  const MdTasks(this.tasks);

  final List<MdTask> tasks;

  @override
  List<MdNode> get childNodes => tasks;

  @override
  bool operator ==(Object other) =>
      other is MdTasks && _listEquals(tasks, other.tasks);

  @override
  int get hashCode => Object.hash(MdTasks, Object.hashAll(tasks));

  @override
  String toString() => 'MdTasks($tasks)';
}

/// `TASK`. Stan jest tylko do odczytu: serwer nie ma operacji jego zmiany.
final class MdTask extends MdNode {
  const MdTask(this.children, {required this.done, this.nested = const []});

  final bool done;
  final List<MdInline> children;
  final List<MdListBlock> nested;

  @override
  List<MdNode> get childNodes => [...children, ...nested];

  @override
  bool operator ==(Object other) =>
      other is MdTask &&
      done == other.done &&
      _listEquals(children, other.children) &&
      _listEquals(nested, other.nested);

  @override
  int get hashCode => Object.hash(
    MdTask,
    done,
    Object.hashAll(children),
    Object.hashAll(nested),
  );

  @override
  String toString() => 'MdTask($done, $children, $nested)';
}

/// `TABLE`.
final class MdTable extends MdBlock {
  const MdTable({required this.header, required this.rows});

  final List<MdTableCell> header;
  final List<MdTableRow> rows;

  @override
  List<MdNode> get childNodes => [...header, ...rows];

  @override
  bool operator ==(Object other) =>
      other is MdTable &&
      _listEquals(header, other.header) &&
      _listEquals(rows, other.rows);

  @override
  int get hashCode =>
      Object.hash(MdTable, Object.hashAll(header), Object.hashAll(rows));

  @override
  String toString() => 'MdTable($header, $rows)';
}

/// `TABLE_ROW`.
final class MdTableRow extends MdNode {
  const MdTableRow(this.cells);

  final List<MdTableCell> cells;

  @override
  List<MdNode> get childNodes => cells;

  @override
  bool operator ==(Object other) =>
      other is MdTableRow && _listEquals(cells, other.cells);

  @override
  int get hashCode => Object.hash(MdTableRow, Object.hashAll(cells));

  @override
  String toString() => 'MdTableRow($cells)';
}

/// Wyrównanie kolumny tabeli.
enum MdTableAlign { left, center, right }

/// `TABLE_CELL`. [align] jest `null`, gdy autor go nie określił.
final class MdTableCell extends MdNode {
  const MdTableCell(this.children, {this.align});

  final MdTableAlign? align;
  final List<MdInline> children;

  @override
  List<MdNode> get childNodes => children;

  @override
  bool operator ==(Object other) =>
      other is MdTableCell &&
      align == other.align &&
      _listEquals(children, other.children);

  @override
  int get hashCode => Object.hash(MdTableCell, align, Object.hashAll(children));

  @override
  String toString() => 'MdTableCell($align, $children)';
}

/// `HORIZONTAL_RULE`.
final class MdHorizontalRule extends MdBlock {
  const MdHorizontalRule();

  @override
  bool operator ==(Object other) => other is MdHorizontalRule;

  @override
  int get hashCode => (MdHorizontalRule).hashCode;

  @override
  String toString() => 'MdHorizontalRule()';
}

/// `LINE_BREAK`: pusta linia między akapitami.
final class MdLineBreak extends MdBlock {
  const MdLineBreak();

  @override
  bool operator ==(Object other) => other is MdLineBreak;

  @override
  int get hashCode => (MdLineBreak).hashCode;

  @override
  String toString() => 'MdLineBreak()';
}

/// `KATEX`: blok wzoru w składni TeX.
final class MdKatex extends MdBlock {
  const MdKatex(this.tex);

  final String tex;

  @override
  bool operator ==(Object other) => other is MdKatex && tex == other.tex;

  @override
  int get hashCode => Object.hash(MdKatex, tex);

  @override
  String toString() => 'MdKatex(${_quote(tex)})';
}

/// `BIG_EMOJI`: cała wiadomość to od 1 do 3 emoji.
final class MdBigEmoji extends MdBlock {
  const MdBigEmoji(this.emoji);

  final List<MdEmoji> emoji;

  @override
  List<MdNode> get childNodes => emoji;

  @override
  bool operator ==(Object other) =>
      other is MdBigEmoji && _listEquals(emoji, other.emoji);

  @override
  int get hashCode => Object.hash(MdBigEmoji, Object.hashAll(emoji));

  @override
  String toString() => 'MdBigEmoji($emoji)';
}

// ---------------------------------------------------------------------------
// Węzły wewnątrz akapitu

/// `PLAIN_TEXT`.
final class MdText extends MdInline {
  const MdText(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is MdText && text == other.text;

  @override
  int get hashCode => Object.hash(MdText, text);

  @override
  String toString() => 'MdText(${_quote(text)})';
}

/// Węzeł nieznany albo uszkodzony, pokazywany jako zwykły tekst.
///
/// [type] to typ z serwera (`null`, gdy go nie było). Inaczej niż [MdText]
/// pozwala odróżnić tekst autora od tekstu zastępczego.
final class MdFallback extends MdInline {
  const MdFallback(this.text, {this.type});

  final String text;
  final String? type;

  @override
  bool operator ==(Object other) =>
      other is MdFallback && text == other.text && type == other.type;

  @override
  int get hashCode => Object.hash(MdFallback, text, type);

  @override
  String toString() => 'MdFallback(${_quote(text)}, $type)';
}

/// `BOLD`.
final class MdBold extends MdMarkup {
  const MdBold(super.children);

  @override
  String toString() => 'MdBold($children)';
}

/// `ITALIC`.
final class MdItalic extends MdMarkup {
  const MdItalic(super.children);

  @override
  String toString() => 'MdItalic($children)';
}

/// `STRIKE`.
final class MdStrike extends MdMarkup {
  const MdStrike(super.children);

  @override
  String toString() => 'MdStrike($children)';
}

/// `SPOILER`: tekst ukryty do kliknięcia.
final class MdSpoiler extends MdMarkup {
  const MdSpoiler(super.children);

  @override
  String toString() => 'MdSpoiler($children)';
}

/// `INLINE_CODE`.
final class MdInlineCode extends MdInline {
  const MdInlineCode(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is MdInlineCode && text == other.text;

  @override
  int get hashCode => Object.hash(MdInlineCode, text);

  @override
  String toString() => 'MdInlineCode(${_quote(text)})';
}

/// `INLINE_KATEX`: wzór w linii.
final class MdInlineKatex extends MdInline {
  const MdInlineKatex(this.tex);

  final String tex;

  @override
  bool operator ==(Object other) => other is MdInlineKatex && tex == other.tex;

  @override
  int get hashCode => Object.hash(MdInlineKatex, tex);

  @override
  String toString() => 'MdInlineKatex(${_quote(tex)})';
}

/// `LINK`. [url] jest już uzupełniony (`//host` daje `https://host`).
///
/// Pusta etykieta oznacza, że trzeba pokazać sam adres.
final class MdLink extends MdInline {
  const MdLink(this.url, this.label);

  final String url;
  final List<MdInline> label;

  /// Czy wolno otworzyć adres. Zob. [isClickableUrl].
  bool get clickable => isClickableUrl(url);

  @override
  List<MdNode> get childNodes => label;

  @override
  bool operator ==(Object other) =>
      other is MdLink && url == other.url && _listEquals(label, other.label);

  @override
  int get hashCode => Object.hash(MdLink, url, Object.hashAll(label));

  @override
  String toString() => 'MdLink(${_quote(url)}, $label)';
}

/// `IMAGE`: obraz z zewnętrznego adresu z tekstem alternatywnym [alt].
final class MdImage extends MdInline {
  const MdImage(this.url, {this.alt = ''});

  final String url;
  final String alt;

  /// Czy wolno otworzyć i pobrać adres. Zob. [isClickableUrl].
  bool get clickable => isClickableUrl(url);

  @override
  bool operator ==(Object other) =>
      other is MdImage && url == other.url && alt == other.alt;

  @override
  int get hashCode => Object.hash(MdImage, url, alt);

  @override
  String toString() => 'MdImage(${_quote(url)}, ${_quote(alt)})';
}

/// `MENTION_USER`. [username] jest bez `@`.
///
/// Serwer tworzy ten węzeł także dla nieistniejących nazw. [user] pochodzi
/// z listy [Message.mentions] i jest `null`, gdy serwer nikogo nie rozpoznał.
final class MdUserMention extends MdInline {
  const MdUserMention(this.username, {this.user});

  final String username;
  final UserRef? user;

  /// `@all` albo `@here`.
  bool get isGroup => username == 'all' || username == 'here';

  /// Czy pokazać jako wzmiankę; w przeciwnym razie jako zwykły tekst `@nazwa`.
  bool get isResolved => user != null || isGroup;

  @override
  bool operator ==(Object other) =>
      other is MdUserMention &&
      username == other.username &&
      user == other.user;

  @override
  int get hashCode => Object.hash(MdUserMention, username, user);

  @override
  String toString() => 'MdUserMention(${_quote(username)}, $user)';
}

/// `MENTION_CHANNEL`. [name] jest bez `#`; [channel] pochodzi z [Message.channels].
final class MdChannelMention extends MdInline {
  const MdChannelMention(this.name, {this.channel});

  final String name;
  final ChannelRef? channel;

  /// Czy pokazać jako odnośnik do pokoju; w przeciwnym razie jako tekst `#nazwa`.
  bool get isResolved => channel != null;

  @override
  bool operator ==(Object other) =>
      other is MdChannelMention &&
      name == other.name &&
      channel == other.channel;

  @override
  int get hashCode => Object.hash(MdChannelMention, name, channel);

  @override
  String toString() => 'MdChannelMention(${_quote(name)}, $channel)';
}

/// `EMOJI`: znak Unicode albo kod (`smile`, także własne emoji serwera).
///
/// [source] to tekst wpisany przez autora: `:smile:` albo emotikon `:)`.
/// Nieznany kod też jest węzłem, więc renderer pokazuje wtedy [source].
final class MdEmoji extends MdInline {
  const MdEmoji({this.unicode, this.shortCode, this.source});

  final String? unicode;
  final String? shortCode;
  final String? source;

  /// Tekst zastępczy: znak, tekst autora albo kod w dwukropkach.
  String get text => unicode ?? source ?? ':$shortCode:';

  @override
  bool operator ==(Object other) =>
      other is MdEmoji &&
      unicode == other.unicode &&
      shortCode == other.shortCode &&
      source == other.source;

  @override
  int get hashCode => Object.hash(MdEmoji, unicode, shortCode, source);

  @override
  String toString() => 'MdEmoji($unicode, $shortCode, $source)';
}

/// `COLOR`: podgląd koloru. Składowe od 0 do 255, także [a].
final class MdColor extends MdInline {
  const MdColor(this.r, this.g, this.b, [this.a = 255]);

  final int r;
  final int g;
  final int b;
  final int a;

  /// Zapis szesnastkowy: `#rrggbb`, a przy przezroczystości `#rrggbbaa`.
  String get hex {
    String two(int v) => v.toRadixString(16).padLeft(2, '0');
    return '#${two(r)}${two(g)}${two(b)}${a == 255 ? '' : two(a)}';
  }

  @override
  bool operator ==(Object other) =>
      other is MdColor &&
      r == other.r &&
      g == other.g &&
      b == other.b &&
      a == other.a;

  @override
  int get hashCode => Object.hash(MdColor, r, g, b, a);

  @override
  String toString() => 'MdColor($hex)';
}

/// Sposób pokazania [MdTimestamp], jak w składni `<t:czas:format>`.
enum MdTimestampFormat {
  shortTime('t'),
  longTime('T'),
  shortDate('d'),
  longDate('D'),
  shortDateTime('f'),
  longDateTime('F'),
  relative('R');

  const MdTimestampFormat(this.code);

  final String code;

  static MdTimestampFormat? fromCode(String code) {
    for (final format in values) {
      if (format.code == code) return format;
    }
    return null;
  }
}

/// `TIMESTAMP`. Czas pokazuje się w strefie i języku czytelnika.
///
/// [source] to zapis z treści wiadomości (`<t:1700000000:R>`), gdy dało się go odczytać.
final class MdTimestamp extends MdInline {
  const MdTimestamp(this.time, this.format, {this.source});

  /// Czas w UTC.
  final DateTime time;
  final MdTimestampFormat format;
  final String? source;

  @override
  bool operator ==(Object other) =>
      other is MdTimestamp &&
      time == other.time &&
      format == other.format &&
      source == other.source;

  @override
  int get hashCode => Object.hash(MdTimestamp, time, format, source);

  @override
  String toString() =>
      'MdTimestamp(${time.toIso8601String()}, ${format.code}, $source)';
}

bool _listEquals(List<Object?> a, List<Object?> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _quote(String text) => '"${text.replaceAll('\n', r'\n')}"';
