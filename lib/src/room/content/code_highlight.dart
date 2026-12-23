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
      engine.highlight(code: code, language: name).render(renderer);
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
  static Map<String, TextStyle> _theme(RcCodeColors c, TextStyle style) {
    TextStyle s(Color color) => style.copyWith(color: color);
    return {
      for (final scope in const [
        'keyword',
        'tag',
        'doctag',
        'meta-keyword',
        'template-tag',
        'selector-tag',
        'variable.language_',
      ])
        scope: s(c.keyword),
      for (final scope in const [
        'title',
        'title.class_',
        'title.class_.inherited__',
        'title.function_',
        'name',
        'section',
      ])
        scope: s(c.title),
      for (final scope in const [
        'string',
        'regexp',
        'meta-string',
        'char.escape_',
      ])
        scope: s(c.string),
      for (final scope in const ['number', 'literal', 'symbol', 'bullet'])
        scope: s(c.number),
      for (final scope in const ['comment', 'meta', 'quote'])
        scope: s(c.comment),
      for (final scope in const ['built_in', 'type', 'params'])
        scope: s(c.builtIn),
      for (final scope in const [
        'attribute',
        'attr',
        'selector-attr',
        'selector-class',
        'selector-id',
        'selector-pseudo',
        'property',
      ])
        scope: s(c.attribute),
      for (final scope in const ['variable', 'template-variable', 'subst'])
        scope: s(c.variable),
      'addition': s(c.addition),
      'deletion': s(c.deletion),
      'emphasis': style.copyWith(color: c.text, fontStyle: FontStyle.italic),
      'strong': style.copyWith(color: c.text, fontWeight: FontWeight.bold),
    };
  }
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
