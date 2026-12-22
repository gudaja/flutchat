import 'package:rc_core/src/md/nodes.dart';
import 'package:rc_core/src/md/urls.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/user.dart';

/// Domyślna największa głębokość zagnieżdżenia węzłów w [parseMd].
const mdMaxDepth = 32;

/// Zamienia surowe pole `md` (JSON z parsera Rocket.Chat) na bloki.
///
/// Nie rzuca wyjątków: węzeł nieznany, uszkodzony albo zagnieżdżony głębiej
/// niż [maxDepth] staje się [MdFallback]. Tekst zastępczy pochodzi z pola
/// `fallback` węzła (offsety w jednostkach UTF-16 w [source]), a gdy go brak,
/// z tekstów zebranych z wnętrza węzła.
///
/// [source] to treść, z której powstało drzewo (zwykle [Message.text]).
/// [mentions] i [channels] pozwalają odróżnić istniejących użytkowników i pokoje
/// od dowolnego tekstu po `@` i `#`.
List<MdBlock> parseMd(
  List<Object?>? md, {
  String source = '',
  List<UserRef> mentions = const [],
  List<ChannelRef> channels = const [],
  int maxDepth = mdMaxDepth,
}) {
  if (md == null) return const [];
  return _Parser(source, mentions, channels, maxDepth)._blocks(md, 0);
}

typedef _Json = Map<String, Object?>;

const _inlineTypes = {
  'PLAIN_TEXT',
  'BOLD',
  'ITALIC',
  'STRIKE',
  'SPOILER',
  'INLINE_CODE',
  'INLINE_KATEX',
  'LINK',
  'IMAGE',
  'MENTION_USER',
  'MENTION_CHANNEL',
  'EMOJI',
  'COLOR',
  'TIMESTAMP',
};

const _listTypes = {'UNORDERED_LIST', 'ORDERED_LIST', 'TASKS'};

class _Parser {
  _Parser(
    this.source,
    List<UserRef> mentions,
    List<ChannelRef> channels,
    this.maxDepth,
  ) : users = {
        for (final user in mentions)
          if (user.username != null) user.username!: user,
      },
      rooms = {
        for (final room in channels)
          if (room.name != null) room.name!: room,
      };

  final String source;
  final Map<String, UserRef> users;
  final Map<String, ChannelRef> rooms;
  final int maxDepth;

  // --- Bloki -----------------------------------------------------------------

  /// Bloki z listy węzłów. Węzły wewnątrzakapitowe stojące między blokami
  /// łączy w akapity, żeby nic nie zginęło.
  List<MdBlock> _blocks(List<Object?> nodes, int depth) {
    final blocks = <MdBlock>[];
    var loose = <MdInline>[];
    void flush() {
      if (loose.isEmpty) return;
      blocks.add(MdParagraph(List.unmodifiable(loose)));
      loose = [];
    }

    for (final node in nodes) {
      final type = node is _Json ? node['type'] : null;
      if (type is String && _inlineTypes.contains(type)) {
        final inline = _inlineOrFallback(node, depth);
        if (inline != null) loose.add(inline);
        continue;
      }
      final block = node is _Json && type is String && depth < maxDepth
          ? _block(node, type, depth)
          : null;
      if (block != null) {
        flush();
        blocks.add(block);
      } else {
        final fallback = _fallback(node, separate: loose.isNotEmpty);
        if (fallback != null) loose.add(fallback);
      }
    }
    flush();
    return List.unmodifiable(blocks);
  }

  MdBlock? _block(_Json node, String type, int depth) {
    final value = node['value'];
    final inner = depth + 1;
    switch (type) {
      case 'PARAGRAPH':
        final children = _inlines(value, inner);
        return children == null ? null : MdParagraph(children);
      case 'HEADING':
        final level = node['level'];
        final children = _inlines(value, inner);
        if (level is! int || children == null) return null;
        return MdHeading(level.clamp(1, 6), children);
      case 'QUOTE':
        return value is List<Object?> ? MdQuote(_blocks(value, inner)) : null;
      case 'SPOILER_BLOCK':
        return value is List<Object?>
            ? MdSpoilerBlock(_blocks(value, inner))
            : null;
      case 'CODE':
        return _code(node);
      case 'UNORDERED_LIST' || 'ORDERED_LIST' || 'TASKS':
        return _list(type, value, inner);
      case 'LIST_ITEM':
        // Punkt bez listy: serwer go tak nie wysyła, ale treść ma zostać.
        final item = _listItem(node, inner);
        return MdUnorderedList([item]);
      case 'TASK':
        return MdTasks([_task(node, inner)]);
      case 'TABLE':
        return _table(value, inner);
      case 'HORIZONTAL_RULE':
        return const MdHorizontalRule();
      case 'LINE_BREAK':
        return const MdLineBreak();
      case 'KATEX':
        return value is String ? MdKatex(value) : null;
      case 'BIG_EMOJI':
        final children = _inlines(value, inner);
        if (children == null || children.isEmpty) return null;
        if (children.every((c) => c is MdEmoji)) {
          return MdBigEmoji(List.unmodifiable(children.cast<MdEmoji>()));
        }
        return MdParagraph(children);
    }
    return null;
  }

  MdCode? _code(_Json node) {
    final value = node['value'];
    if (value is! List<Object?>) return null;
    final language = node['language'];
    final lines = <MdCodeLine>[
      for (final line in value)
        MdCodeLine(
          (line is _Json && line['type'] == 'CODE_LINE'
                  ? _plain(line['value'])
                  : null) ??
              _fallbackText(line),
        ),
    ];
    return MdCode(
      List.unmodifiable(lines),
      // Serwer wpisuje "none", gdy autor nie podał języka.
      language: language is String && language.isNotEmpty && language != 'none'
          ? language
          : null,
    );
  }

  MdListBlock? _list(String type, Object? value, int depth) {
    if (value is! List<Object?>) return null;
    if (type == 'TASKS') {
      return MdTasks(
        List.unmodifiable([for (final t in value) _task(t, depth)]),
      );
    }
    final items = List<MdListItem>.unmodifiable([
      for (final item in value) _listItem(item, depth),
    ]);
    return type == 'ORDERED_LIST'
        ? MdOrderedList(items)
        : MdUnorderedList(items);
  }

  MdListItem _listItem(Object? node, int depth) {
    if (node is _Json && node['type'] == 'LIST_ITEM' && depth < maxDepth) {
      final children = _inlines(node['value'], depth + 1);
      if (children != null) {
        final number = node['number'];
        final (extra, nested) = _nested(
          node['nested'],
          depth + 1,
          separate: children.isNotEmpty,
        );
        return MdListItem(
          List.unmodifiable([...children, ...extra]),
          number: number is int ? number : null,
          nested: nested,
        );
      }
    }
    return MdListItem(_fallbackList(node));
  }

  MdTask _task(Object? node, int depth) {
    if (node is _Json && node['type'] == 'TASK' && depth < maxDepth) {
      final children = _inlines(node['value'], depth + 1);
      if (children != null) {
        final (extra, nested) = _nested(
          node['nested'],
          depth + 1,
          separate: children.isNotEmpty,
        );
        return MdTask(
          List.unmodifiable([...children, ...extra]),
          done: node['status'] == true,
          nested: nested,
        );
      }
    }
    return MdTask(_fallbackList(node), done: false);
  }

  /// Listy zagnieżdżone; to, co nie jest listą, wraca jako tekst do punktu.
  (List<MdInline>, List<MdListBlock>) _nested(
    Object? value,
    int depth, {
    required bool separate,
  }) {
    if (value is! List<Object?>) return (const [], const []);
    final extra = <MdInline>[];
    final nested = <MdListBlock>[];
    for (final node in value) {
      final type = node is _Json ? node['type'] : null;
      final list =
          type is String && _listTypes.contains(type) && depth < maxDepth
          ? _list(type, (node! as _Json)['value'], depth + 1)
          : null;
      if (list != null) {
        nested.add(list);
      } else {
        extra.addAll(
          _fallbackList(node, separate: separate || extra.isNotEmpty),
        );
      }
    }
    return (List.unmodifiable(extra), List.unmodifiable(nested));
  }

  MdTable? _table(Object? value, int depth) {
    if (value is! _Json) return null;
    final header = value['header'];
    final rows = value['rows'];
    if (header is! List<Object?> || rows is! List<Object?>) return null;
    return MdTable(
      header: List.unmodifiable([for (final c in header) _cell(c, depth)]),
      rows: List.unmodifiable([
        for (final row in rows)
          MdTableRow(
            List.unmodifiable(
              row is _Json &&
                      row['type'] == 'TABLE_ROW' &&
                      row['value'] is List<Object?> &&
                      depth < maxDepth
                  ? [
                      for (final c in row['value']! as List<Object?>)
                        _cell(c, depth + 1),
                    ]
                  : [MdTableCell(_fallbackList(row))],
            ),
          ),
      ]),
    );
  }

  MdTableCell _cell(Object? node, int depth) {
    if (node is _Json && node['type'] == 'TABLE_CELL' && depth < maxDepth) {
      final children = _inlines(node['value'], depth + 1);
      if (children != null) {
        return MdTableCell(
          children,
          align: switch (node['align']) {
            'left' => MdTableAlign.left,
            'center' => MdTableAlign.center,
            'right' => MdTableAlign.right,
            _ => null,
          },
        );
      }
    }
    return MdTableCell(_fallbackList(node));
  }

  // --- Węzły wewnątrz akapitu -----------------------------------------------

  /// Lista węzłów wewnątrzakapitowych albo `null`, gdy [value] nie jest listą.
  List<MdInline>? _inlines(Object? value, int depth) {
    if (value is! List<Object?>) return null;
    final inlines = <MdInline>[];
    for (final node in value) {
      final inline = _inlineOrFallback(
        node,
        depth,
        separate: inlines.isNotEmpty,
      );
      if (inline != null) inlines.add(inline);
    }
    return List.unmodifiable(inlines);
  }

  MdInline? _inlineOrFallback(
    Object? node,
    int depth, {
    bool separate = false,
  }) {
    if (node is _Json && depth < maxDepth) {
      final type = node['type'];
      if (type is String) {
        final inline = _inline(node, type, depth);
        if (inline != null) return inline;
      }
    }
    return _fallback(node, separate: separate);
  }

  MdInline? _inline(_Json node, String type, int depth) {
    final value = node['value'];
    final inner = depth + 1;
    switch (type) {
      case 'PLAIN_TEXT':
        return value is String ? MdText(value) : null;
      case 'BOLD':
        final children = _inlines(value, inner);
        return children == null ? null : MdBold(children);
      case 'ITALIC':
        final children = _inlines(value, inner);
        return children == null ? null : MdItalic(children);
      case 'STRIKE':
        final children = _inlines(value, inner);
        return children == null ? null : MdStrike(children);
      case 'SPOILER':
        final children = _inlines(value, inner);
        return children == null ? null : MdSpoiler(children);
      case 'INLINE_CODE':
        final text = _plain(value);
        return text == null ? null : MdInlineCode(text);
      case 'INLINE_KATEX':
        return value is String ? MdInlineKatex(value) : null;
      case 'LINK':
        return _link(value, inner);
      case 'IMAGE':
        if (value is! _Json) return null;
        final src = _plain(value['src']);
        if (src == null || src.trim().isEmpty) return null;
        return MdImage(normalizeMdUrl(src), alt: _extractText(value['label']));
      case 'MENTION_USER':
        final name = _plain(value);
        if (name == null || name.isEmpty) return null;
        return MdUserMention(name, user: users[name]);
      case 'MENTION_CHANNEL':
        final name = _plain(value);
        if (name == null || name.isEmpty) return null;
        return MdChannelMention(name, channel: rooms[name]);
      case 'EMOJI':
        return _emoji(node);
      case 'COLOR':
        return _color(value);
      case 'TIMESTAMP':
        return _timestamp(node);
    }
    return null;
  }

  MdLink? _link(Object? value, int depth) {
    if (value is! _Json) return null;
    final src = _plain(value['src']);
    if (src == null || src.trim().isEmpty) return null;
    final label = value['label'];
    // Etykieta bywa pojedynczym węzłem albo listą (9.1.2 wysyła listę).
    final children = switch (label) {
      final List<Object?> list => _inlines(list, depth),
      final _Json single => _inlines([single], depth),
      _ => const <MdInline>[],
    };
    return MdLink(normalizeMdUrl(src), children ?? const []);
  }

  MdEmoji? _emoji(_Json node) {
    final unicode = node['unicode'];
    final shortCode = node['shortCode'];
    final hasUnicode = unicode is String && unicode.isNotEmpty;
    final hasCode = shortCode is String && shortCode.isNotEmpty;
    if (!hasUnicode && !hasCode) return null;
    final written = _plain(node['value']);
    return MdEmoji(
      unicode: hasUnicode ? unicode : null,
      shortCode: hasCode ? shortCode : null,
      // Dla kodu `value` to sam kod, dla emotikonu wpisany tekst, np. ":)".
      source: !hasCode || written == null || written.isEmpty
          ? null
          : written == shortCode
          ? ':$shortCode:'
          : written,
    );
  }

  MdColor? _color(Object? value) {
    if (value is! _Json) return null;
    int? channel(String key, [int? missing]) {
      final v = value[key] ?? missing;
      return v is int && v >= 0 && v <= 255 ? v : null;
    }

    final r = channel('r');
    final g = channel('g');
    final b = channel('b');
    final a = channel('a', 255);
    if (r == null || g == null || b == null || a == null) return null;
    return MdColor(r, g, b, a);
  }

  MdTimestamp? _timestamp(_Json node) {
    final value = node['value'];
    if (value is! _Json) return null;
    final raw = value['timestamp'];
    final seconds = switch (raw) {
      final int s => s,
      final String s => int.tryParse(s.trim()),
      _ => null,
    };
    // Granica zakresu DateTime; dalej konstruktor rzuciłby wyjątek. Bez abs(),
    // bo na VM abs() najmniejszej liczby int przepełnia się i zostaje ujemne.
    const limit = 8640000000000;
    if (seconds == null || seconds < -limit || seconds > limit) return null;
    final code = value['format'] ?? 't';
    final format = code is String ? MdTimestampFormat.fromCode(code) : null;
    if (format == null) return null;
    return MdTimestamp(
      DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
      format,
      source: _sourceRange(node['fallback']) ?? _plain(node['fallback']),
    );
  }

  // --- Tekst zastępczy -------------------------------------------------------

  /// [separate]: tekst bloku stojący za innym tekstem dostaje spację,
  /// żeby nie skleił się z poprzednim słowem.
  MdFallback? _fallback(Object? node, {bool separate = false}) {
    final text = _fallbackText(node);
    if (text.isEmpty) return null;
    final type = node is Map ? node['type'] : null;
    return MdFallback(
      separate && _blockTypes.contains(type) ? ' $text' : text,
      type: type is String ? type : null,
    );
  }

  List<MdInline> _fallbackList(Object? node, {bool separate = false}) {
    final fallback = _fallback(node, separate: separate);
    return fallback == null ? const [] : [fallback];
  }

  String _fallbackText(Object? node) {
    if (node is Map) {
      final fallback = node['fallback'];
      final text = _sourceRange(fallback) ?? _plain(fallback);
      if (text != null) return text;
    }
    return _extractText(node);
  }

  /// Fragment [source] wskazany przez `[start, end]` w jednostkach UTF-16.
  String? _sourceRange(Object? range) {
    if (range is! List<Object?> || range.length != 2) return null;
    final [start, end] = range;
    if (start is! int || end is! int) return null;
    if (start < 0 || start > end || end > source.length) return null;
    // Offsety w środku pary surogatów oznaczają, że [source] nie pasuje do drzewa.
    if (_splitsPair(start) || _splitsPair(end)) return null;
    return source.substring(start, end);
  }

  /// Zbiera teksty z dowolnego JSON-a. Bez rekurencji i z limitem kroków,
  /// żeby skrajnie głębokie albo ogromne drzewo nie przepełniło stosu.
  String _extractText(Object? root) {
    final out = StringBuffer();
    var separate = false;
    void write(String text) {
      if (text.isEmpty) return;
      if (separate && out.isNotEmpty) out.write(' ');
      separate = false;
      out.write(text);
    }

    final stack = <Object?>[root];
    var budget = _extractBudget;
    while (stack.isNotEmpty && budget-- > 0) {
      final item = stack.removeLast();
      switch (item) {
        case final String text:
          write(text);
        case _Separator():
          separate = true;
        case final List<Object?> list:
          stack.addAll(list.reversed);
        case final Map<Object?, Object?> map:
          final type = map['type'];
          final value = map['value'];
          final shortCode = map['shortCode'];
          final isBlock = _blockTypes.contains(type);
          if (isBlock) stack.add(const _Separator());
          if (map['nested'] case final List<Object?> nested) stack.add(nested);
          if (_sourceRange(map['fallback']) case final String text) {
            stack.add(text);
          } else if (map['unicode'] case final String unicode) {
            stack.add(unicode);
          } else if (shortCode is String && _plain(value) == shortCode) {
            stack.add(':$shortCode:');
          } else if (value != null) {
            stack.add(value);
          } else if (map.containsKey('label')) {
            // Wartość LINK lub IMAGE: liczy się etykieta, nie adres.
            stack.add(map['label']);
          } else if (type == null && !map.containsKey('timestamp')) {
            // Obiekt bez typu, np. wartość tabeli {header, rows}. Surowy
            // czas uniksowy jako tekst nic czytelnikowi nie mówi.
            stack.addAll(map.values.toList().reversed);
          }
          if (type == 'MENTION_USER') stack.add('@');
          if (type == 'MENTION_CHANNEL') stack.add('#');
          if (isBlock) stack.add(const _Separator());
      }
    }
    return out.toString();
  }

  bool _splitsPair(int index) =>
      index > 0 &&
      index < source.length &&
      _isLowSurrogate(source.codeUnitAt(index)) &&
      _isHighSurrogate(source.codeUnitAt(index - 1));
}

bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;
bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

/// Tekst węzła `PLAIN_TEXT` albo samego napisu.
String? _plain(Object? value) => switch (value) {
  final String text => text,
  {'type': 'PLAIN_TEXT', 'value': final String text} => text,
  _ => null,
};

const _blockTypes = {
  'PARAGRAPH',
  'HEADING',
  'QUOTE',
  'CODE',
  'CODE_LINE',
  'UNORDERED_LIST',
  'ORDERED_LIST',
  'LIST_ITEM',
  'TASKS',
  'TASK',
  'TABLE',
  'TABLE_ROW',
  'TABLE_CELL',
  'SPOILER_BLOCK',
  'KATEX',
  'BIG_EMOJI',
};

/// Najwięcej elementów odwiedzanych przy zbieraniu tekstu jednego węzła.
const _extractBudget = 1 << 20;

/// Znacznik na stosie: granica bloku, w tekście najwyżej jedna spacja.
final class _Separator {
  const _Separator();
}
