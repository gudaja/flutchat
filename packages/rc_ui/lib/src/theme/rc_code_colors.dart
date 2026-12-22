import 'package:material_ui/material_ui.dart';

/// Kolory bloku kodu i kolorowania składni (klasy highlight.js).
@immutable
final class RcCodeColors extends ThemeExtension<RcCodeColors> {
  const RcCodeColors({
    required this.background,
    required this.text,
    required this.selection,
    required this.keyword,
    required this.title,
    required this.string,
    required this.number,
    required this.comment,
    required this.builtIn,
    required this.attribute,
    required this.variable,
    required this.addition,
    required this.deletion,
    required this.border,
  });

  /// Jasny: tło i tekst z pomiaru DOM, składnia z `highlight.js/styles/github.css`
  /// (11.x). Wartości składni trzeba potwierdzić z wersją biblioteki
  /// kolorowania przy WYG-14 (§6 specyfikacji).
  const RcCodeColors.github({required this.border})
    : background = const Color(0xFFFFFFFF),
      text = const Color(0xFF24292E),
      selection = const Color(0xFFD1EBFE),
      keyword = const Color(0xFFD73A49),
      title = const Color(0xFF6F42C1),
      string = const Color(0xFF032F62),
      number = const Color(0xFF005CC5),
      comment = const Color(0xFF6A737D),
      builtIn = const Color(0xFFE36209),
      attribute = const Color(0xFF005CC5),
      variable = const Color(0xFF005CC5),
      addition = const Color(0xFF22863A),
      deletion = const Color(0xFFB31D28);

  /// Ciemny: Tomorrow Night z `tokens.json` -> `codeBlockDark`
  /// (`codeBlockStyles.ts`).
  const RcCodeColors.tomorrowNight({
    required this.border,
    this.background = const Color(0xFF1D1F21),
  }) : text = const Color(0xFFC5C8C6),
       selection = const Color(0xFF373B41),
       keyword = const Color(0xFF81A2BE),
       title = const Color(0xFFF0C674),
       string = const Color(0xFFB5BD68),
       number = const Color(0xFFCC6666),
       comment = const Color(0xFF707880),
       builtIn = const Color(0xFFDE935F),
       attribute = const Color(0xFFB294BB),
       variable = const Color(0xFF8ABEB7),
       addition = const Color(0xFFB5BD68),
       deletion = const Color(0xFFCC6666);

  /// Kolory kodu z najbliższego [Theme].
  static RcCodeColors of(BuildContext context) =>
      Theme.of(context).extension<RcCodeColors>() ??
      (throw FlutterError('Brak RcCodeColors w motywie: użyj buildThemeData.'));

  final Color background;
  final Color text;
  final Color selection;

  /// `.hljs-keyword`, `.hljs-tag`
  final Color keyword;

  /// `.hljs-title`, `.hljs-name`
  final Color title;

  /// `.hljs-string`, `.hljs-regexp`
  final Color string;

  /// `.hljs-number`, `.hljs-literal`
  final Color number;

  /// `.hljs-comment`, `.hljs-meta`
  final Color comment;

  /// `.hljs-built_in`, `.hljs-type`
  final Color builtIn;

  /// `.hljs-attribute`, `.hljs-attr`
  final Color attribute;

  /// `.hljs-variable`, `.hljs-template-variable`
  final Color variable;
  final Color addition;
  final Color deletion;

  /// Ramka bloku kodu (`strokeExtraLight` motywu).
  final Color border;

  /// Wszystkie pola z nazwami (testy, kanarek, edytor motywów).
  Map<String, Color> get fields => {
    'background': background,
    'text': text,
    'selection': selection,
    'keyword': keyword,
    'title': title,
    'string': string,
    'number': number,
    'comment': comment,
    'builtIn': builtIn,
    'attribute': attribute,
    'variable': variable,
    'addition': addition,
    'deletion': deletion,
    'border': border,
  };

  @override
  RcCodeColors copyWith({
    Color? background,
    Color? text,
    Color? selection,
    Color? keyword,
    Color? title,
    Color? string,
    Color? number,
    Color? comment,
    Color? builtIn,
    Color? attribute,
    Color? variable,
    Color? addition,
    Color? deletion,
    Color? border,
  }) => RcCodeColors(
    background: background ?? this.background,
    text: text ?? this.text,
    selection: selection ?? this.selection,
    keyword: keyword ?? this.keyword,
    title: title ?? this.title,
    string: string ?? this.string,
    number: number ?? this.number,
    comment: comment ?? this.comment,
    builtIn: builtIn ?? this.builtIn,
    attribute: attribute ?? this.attribute,
    variable: variable ?? this.variable,
    addition: addition ?? this.addition,
    deletion: deletion ?? this.deletion,
    border: border ?? this.border,
  );

  @override
  RcCodeColors lerp(RcCodeColors? other, double t) {
    if (other == null || identical(this, other)) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return RcCodeColors(
      background: l(background, other.background),
      text: l(text, other.text),
      selection: l(selection, other.selection),
      keyword: l(keyword, other.keyword),
      title: l(title, other.title),
      string: l(string, other.string),
      number: l(number, other.number),
      comment: l(comment, other.comment),
      builtIn: l(builtIn, other.builtIn),
      attribute: l(attribute, other.attribute),
      variable: l(variable, other.variable),
      addition: l(addition, other.addition),
      deletion: l(deletion, other.deletion),
      border: l(border, other.border),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RcCodeColors &&
          other.background == background &&
          other.text == text &&
          other.selection == selection &&
          other.keyword == keyword &&
          other.title == title &&
          other.string == string &&
          other.number == number &&
          other.comment == comment &&
          other.builtIn == builtIn &&
          other.attribute == attribute &&
          other.variable == variable &&
          other.addition == addition &&
          other.deletion == deletion &&
          other.border == border;

  @override
  int get hashCode => Object.hashAll(fields.values);
}
