import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';
// Gramatyki wszystkich języków to duża część kodu na web: ładowane dopiero przy pierwszym
// bloku kodu z językiem.
import 'package:re_highlight/languages/all.dart' deferred as grammars;
import 'package:re_highlight/re_highlight.dart';

/// Najdłuższy kod, który kolorujemy; dłuższy zostaje zwykłym tekstem, żeby nie blokować
/// rysowania listy.
const maxHighlightedCode = 20000;

/// Kolorowanie składni bloków kodu (`re_highlight`, port highlight.js) w kolorach motywu.
///
/// Gramatyki ładują się leniwie ([load]); do tego czasu [highlight] daje zwykły tekst.
abstract final class CodeHighlighting {
  static Future<void>? _loading;
  static Highlight? _engine;
  static Map<String, String>? _aliases;

  /// Wyniki dla ostatnio rysowanych bloków: przewijanie listy nie liczy ich od nowa.
  static final _cache = <(String, String, RcCodeColors, TextStyle), TextSpan>{};
  static const _cacheSize = 64;

  static bool get isReady => _engine != null;

  /// Wczytanie części programu z gramatykami (do zastąpienia w testach).
  @visibleForTesting
  static Future<void> Function() loadLibrary = grammars.loadLibrary;

  /// Ładuje gramatyki; kolejne wywołania czekają na to samo ładowanie. Po błędzie (np. brak
  /// sieci przy pobieraniu części programu na web) następne wywołanie próbuje od nowa.
  static Future<void> load() => _loading ??= loadLibrary().then(
    (_) {
      _engine = Highlight();
      _aliases = {
        for (final MapEntry(:key, :value)
            in grammars.builtinAllLanguages.entries)
          for (final alias in [key, ...?value.aliases])
            alias.toLowerCase(): key,
      };
    },
    onError: (Object error, StackTrace stack) {
      _loading = null;
      Error.throwWithStackTrace(error, stack);
    },
  );

  /// Czy blok w tym języku da się pokolorować (po wczytaniu gramatyk także sprawdza, czy
  /// język jest znany). `none` to blok bez języka.
  static bool wants(String? language) {
    final name = language?.trim().toLowerCase() ?? '';
    if (name.isEmpty || name == 'none' || name == 'plaintext') return false;
    final aliases = _aliases;
    return aliases == null || aliases.containsKey(name);
  }

  /// [RcCodeHighlighter]: kod w kolorach [colors]; zwykły tekst, gdy język jest nieznany,
  /// gramatyki jeszcze się nie wczytały albo kod jest dłuższy niż [maxHighlightedCode].
  static TextSpan highlight(
    String code,
    String? language,
    RcCodeColors colors,
    TextStyle style,
  ) {
    final plain = rcPlainCodeHighlighter(code, language, colors, style);
    final engine = _engine;
    final name = _aliases?[language?.trim().toLowerCase()];
    if (engine == null || name == null || code.length > maxHighlightedCode) {
      return plain;
    }
    final key = (name, code, colors, style);
    final cached = _cache.remove(key);
    if (cached != null) return _cache[key] = cached;
    if (engine.getLanguage(name) == null) {
      engine.registerLanguage(name, grammars.builtinAllLanguages[name]!);
    }
    TextSpan span;
    try {
      final renderer = TextSpanRenderer(
        style.copyWith(color: colors.text),
        _theme(colors, style),
      );
      engine
          .highlight(code: _defused(code), language: name)
          .render(_OriginalText(renderer, code));
      span = renderer.span ?? plain;
    } on Object {
      // Gramatyka, która nie poradzi sobie z tekstem, nie może zepsuć wiadomości.
      span = plain;
    }
    _cache[key] = span;
    if (_cache.length > _cacheSize) _cache.remove(_cache.keys.first);
    return span;
  }

  /// Klasy highlight.js na kolory [RcCodeColors] (opis pól w tej klasie).
  static Map<String, TextStyle> _theme(RcCodeColors c, TextStyle style) => {
    for (final MapEntry(:key, :value) in codeScopeKinds.entries)
      key: codeTokenStyle(value, c, style),
  };

  /// Kolorowanie [code] jako trójki (początek, koniec w jednostkach UTF-16, rodzaj
  /// [CodeTokenKind.index]) bez budowania [TextSpan]: do liczenia w tle i rysowania tylko
  /// widocznych wierszy dużego pliku. Null, gdy język jest nieznany albo gramatyka zawiodła.
  /// Wczytuje gramatyki (w nowym wątku też).
  static Future<Int32List?> runs(String code, String language) async {
    // Po wczytaniu bez czekania na wspólną przyszłość [load] (testy: inna strefa).
    if (_engine == null) await load();
    final engine = _engine!;
    final name = _aliases?[language.trim().toLowerCase()];
    if (name == null) return null;
    if (engine.getLanguage(name) == null) {
      engine.registerLanguage(name, grammars.builtinAllLanguages[name]!);
    }
    try {
      final renderer = _RunRenderer();
      engine.highlight(code: _defused(code), language: name).render(renderer);
      return Int32List.fromList(renderer.out);
    } on Object {
      return null;
    }
  }

  /// Najdłuższy ciąg zwykłych spacji, który dostaje gramatyka.
  static const _maxSpaceRun = 16;

  /// [code] z dalszymi spacjami długich ciągów zamienionymi na twardą spację (ta sama
  /// długość, więc te same położenia). Wzorzec zwrotów w komentarzach highlight.js
  /// (`[ ]+(słowo ){3}`) na długim ciągu spacji wraca do każdej z nich: komentarz
  /// z 20 000 spacji to ponad minuta, a 512 KB to godziny. `\s` w gramatykach nadal
  /// pasuje do twardej spacji. Tekst do pokazania bierze się z oryginału ([_OriginalText]).
  static String _defused(String code) {
    if (!code.contains(' ' * (_maxSpaceRun + 1))) return code;
    return code.replaceAllMapped(
      RegExp(' {${_maxSpaceRun + 1},}'),
      (m) => ' ' * _maxSpaceRun + '\u00a0' * (m[0]!.length - _maxSpaceRun),
    );
  }
}

/// Przekazuje kolorowanie dalej z tekstem oryginału zamiast tekstu po [CodeHighlighting._defused]
/// (te same długości i kolejność).
final class _OriginalText implements HighlightRenderer {
  _OriginalText(this._inner, this._code);

  final HighlightRenderer _inner;
  final String _code;
  int _pos = 0;

  @override
  void addText(String text) {
    final end = _pos + text.length;
    _inner.addText(_code.substring(_pos, end));
    _pos = end;
  }

  @override
  void openNode(DataNode node) => _inner.openNode(node);

  @override
  void closeNode(DataNode node) => _inner.closeNode(node);
}

/// Rodzaj fragmentu kodu, czyli pole [RcCodeColors], którym go kolorujemy.
enum CodeTokenKind {
  keyword,
  title,
  string,
  number,
  comment,
  builtIn,
  attribute,
  variable,
  addition,
  deletion,
  emphasis,
  strong,
}

/// Klasy highlight.js i ich rodzaje.
final Map<String, CodeTokenKind> codeScopeKinds = {
  for (final scope in const [
    'keyword',
    'tag',
    'doctag',
    'meta-keyword',
    'template-tag',
    'selector-tag',
    'variable.language_',
  ])
    scope: CodeTokenKind.keyword,
  for (final scope in const [
    'title',
    'title.class_',
    'title.class_.inherited__',
    'title.function_',
    'name',
    'section',
  ])
    scope: CodeTokenKind.title,
  for (final scope in const ['string', 'regexp', 'meta-string', 'char.escape_'])
    scope: CodeTokenKind.string,
  for (final scope in const ['number', 'literal', 'symbol', 'bullet'])
    scope: CodeTokenKind.number,
  for (final scope in const ['comment', 'meta', 'quote'])
    scope: CodeTokenKind.comment,
  for (final scope in const ['built_in', 'type', 'params'])
    scope: CodeTokenKind.builtIn,
  for (final scope in const [
    'attribute',
    'attr',
    'selector-attr',
    'selector-class',
    'selector-id',
    'selector-pseudo',
    'property',
  ])
    scope: CodeTokenKind.attribute,
  for (final scope in const ['variable', 'template-variable', 'subst'])
    scope: CodeTokenKind.variable,
  'addition': CodeTokenKind.addition,
  'deletion': CodeTokenKind.deletion,
  'emphasis': CodeTokenKind.emphasis,
  'strong': CodeTokenKind.strong,
};

/// Styl fragmentu rodzaju [kind] na bazie [style].
TextStyle codeTokenStyle(CodeTokenKind kind, RcCodeColors c, TextStyle style) =>
    switch (kind) {
      CodeTokenKind.keyword => style.copyWith(color: c.keyword),
      CodeTokenKind.title => style.copyWith(color: c.title),
      CodeTokenKind.string => style.copyWith(color: c.string),
      CodeTokenKind.number => style.copyWith(color: c.number),
      CodeTokenKind.comment => style.copyWith(color: c.comment),
      CodeTokenKind.builtIn => style.copyWith(color: c.builtIn),
      CodeTokenKind.attribute => style.copyWith(color: c.attribute),
      CodeTokenKind.variable => style.copyWith(color: c.variable),
      CodeTokenKind.addition => style.copyWith(color: c.addition),
      CodeTokenKind.deletion => style.copyWith(color: c.deletion),
      CodeTokenKind.emphasis => style.copyWith(
        color: c.text,
        fontStyle: FontStyle.italic,
      ),
      CodeTokenKind.strong => style.copyWith(
        color: c.text,
        fontWeight: FontWeight.bold,
      ),
    };

/// Zbiera przedziały kolorowania jak `TextSpanRenderer`: tekst dostaje rodzaj klasy
/// najbliższego otwartego węzła (bez dziedziczenia po dalszych).
final class _RunRenderer implements HighlightRenderer {
  final _stack = <String?>[];
  final out = <int>[];
  int _pos = 0;

  @override
  void addText(String text) {
    final kind = _stack.isEmpty ? null : codeScopeKinds[_stack.last];
    final end = _pos + text.length;
    if (kind != null && text.isNotEmpty) {
      final n = out.length;
      if (n >= 3 && out[n - 2] == _pos && out[n - 1] == kind.index) {
        out[n - 2] = end;
      } else {
        out.addAll([_pos, end, kind.index]);
      }
    }
    _pos = end;
  }

  @override
  void openNode(DataNode node) => _stack.add(node.scope);

  @override
  void closeNode(DataNode node) => _stack.removeLast();
}

/// Czy w blokach jest kod, który warto pokolorować (także w cytatach i spoilerach).
bool hasHighlightableCode(Iterable<MdNode> nodes) {
  final stack = [...nodes];
  while (stack.isNotEmpty) {
    final node = stack.removeLast();
    if (node is MdCode && CodeHighlighting.wants(node.language)) return true;
    stack.addAll(node.childNodes);
  }
  return false;
}
