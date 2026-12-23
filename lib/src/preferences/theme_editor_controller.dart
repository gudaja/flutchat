import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Para kolorów poniżej progu WCAG po zmianach w motywie własnym.
typedef ThemeContrastIssue = ({RcContrastPair pair, double ratio});

/// Wszystkie pary kontrastu sprawdzane w motywach (`contrast.dart`).
List<RcContrastPair> get themeContrastPairs => [
  ...kRequiredTextPairs,
  ...kRequiredLargeTextPairs,
  ...kRequiredUiPairs,
  ...kRequiredFocusPairs,
];

/// Nowy identyfikator motywu własnego.
String newCustomThemeId([Random? random]) {
  final r = random ?? Random();
  return 'w${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${r.nextInt(1 << 30).toRadixString(36)}';
}

/// Stan edytora motywu własnego (THM-03): zmiany kolorów z cofaniem i ponawianiem,
/// przywracanie wartości z motywu bazowego, nazwa i ostrzeżenia o kontraście. Każda zmiana
/// trafia do [onSave] po [saveDelay] (przeciąganie suwaka nie zapisuje co klatkę).
class ThemeEditorController extends ChangeNotifier {
  ThemeEditorController(
    RcCustomTheme theme, {
    required this.onSave,
    this.saveDelay = const Duration(milliseconds: 300),
  }) : _theme = theme;

  final Future<void> Function(RcCustomTheme theme) onSave;
  final Duration saveDelay;

  RcCustomTheme _theme;
  final _undo = <RcCustomTheme>[];
  final _redo = <RcCustomTheme>[];
  Timer? _save;
  bool _dirty = false;
  RcThemeBundle? _bundle;
  RcThemeBundle? _base;
  List<ThemeContrastIssue>? _issues;

  /// Najwięcej kroków cofania.
  static const historyLimit = 100;

  RcCustomTheme get theme => _theme;

  /// Motyw do podglądu.
  RcThemeBundle get bundle => _bundle ??= RcThemes.custom(_theme);

  /// Motyw bazowy (wartości do przywrócenia).
  RcThemeBundle get base => _base ??= RcThemes.byId(_theme.base)!;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Czy token ma wartość inną niż w motywie bazowym.
  bool isChanged(String token) => _theme.colors.containsKey(token);

  /// Bieżąca wartość tokenu.
  Color color(RcThemeToken token) => token.read(bundle);

  /// Pary poniżej progu, których motyw bazowy nie miał albo miał lepsze (odstępstwa
  /// oryginału z motywu bazowego nie są nowym problemem).
  List<ThemeContrastIssue> get issues => _issues ??= [
    for (final pair in themeContrastPairs)
      if (pair.ratio(bundle) case final ratio
          when ratio < pair.kind.threshold &&
              (pair.passes(base) || ratio < pair.ratio(base) - .005))
        (pair: pair, ratio: ratio),
  ];

  void _change(RcCustomTheme next, {bool history = true}) {
    if (next == _theme) return;
    if (history) {
      _undo.add(_theme);
      if (_undo.length > historyLimit) _undo.removeAt(0);
      _redo.clear();
    }
    _set(next);
  }

  void _set(RcCustomTheme next) {
    _theme = next;
    _bundle = null;
    _issues = null;
    notifyListeners();
    _dirty = true;
    _save?.cancel();
    _save = Timer(saveDelay, () => unawaited(flush()));
  }

  /// Nowy kolor tokenu; wartość z motywu bazowego usuwa zmianę.
  void setColor(RcThemeToken token, Color color) {
    final colors = {..._theme.colors};
    if (token.read(base) == color) {
      colors.remove(token.name);
    } else {
      colors[token.name] = color;
    }
    _change(_theme.copyWith(colors: Map.unmodifiable(colors)));
  }

  /// Przywraca wartość tokenu z motywu bazowego.
  void reset(RcThemeToken token) {
    if (!isChanged(token.name)) return;
    _change(
      _theme.copyWith(
        colors: Map.unmodifiable({..._theme.colors}..remove(token.name)),
      ),
    );
  }

  /// Nowa nazwa (bez historii: pole tekstowe ma własne cofanie). Pusta zostaje
  /// niezapisana, dopóki użytkownik jej nie poprawi.
  void rename(String name) {
    final clean = rcCleanThemeName(name);
    if (clean.isEmpty || clean.length > rcThemeNameMaxLength) return;
    _change(_theme.copyWith(name: clean), history: false);
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_theme);
    _set(_undo.removeLast().copyWith(name: _theme.name));
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_theme);
    _set(_redo.removeLast().copyWith(name: _theme.name));
  }

  /// Zapisuje od razu zmiany czekające na [saveDelay].
  Future<void> flush() async {
    _save?.cancel();
    _save = null;
    if (!_dirty) return;
    _dirty = false;
    await onSave(_theme);
  }

  @override
  void dispose() {
    unawaited(flush());
    super.dispose();
  }
}
