import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/composer/rc_composer_format.dart';
import 'package:rc_ui/src/components/rc_button.dart';
import 'package:rc_ui/src/components/rc_icon_button.dart';
import 'package:rc_ui/src/components/rc_menu.dart';
import 'package:rc_ui/src/components/rc_tag.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_component_colors.dart';
import 'package:rc_ui/src/theme/rc_directional_icons.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Teksty kompozytora w języku użytkownika.
@immutable
final class RcComposerLabels {
  const RcComposerLabels({
    required this.send,
    required this.cancelEditing,
    required this.editing,
    required this.editingHint,
    required this.toolbar,
    required this.moreFormatting,
    required this.bold,
    required this.italic,
    required this.strike,
    required this.inlineCode,
    required this.codeBlock,
    required this.bulletedList,
    required this.numberedList,
    required this.link,
    required this.counter,
    this.katex = 'KaTeX',
  });

  final String send;
  final String cancelEditing;

  /// Znacznik nad polem w trakcie edycji, np. „Edytowanie wiadomości”.
  final String editing;

  /// Podpowiedź obok znacznika (tylko z klawiaturą), np. „Esc anuluje”.
  final String editingHint;

  /// Etykieta paska akcji dla czytnika ekranu.
  final String toolbar;

  /// Przycisk ⋯ z resztą formatowania w wąskim pasku.
  final String moreFormatting;

  final String bold;
  final String italic;
  final String strike;
  final String inlineCode;
  final String codeBlock;
  final String bulletedList;
  final String numberedList;
  final String link;

  /// Nazwa własna, w oryginale bez tłumaczenia.
  final String katex;

  /// Licznik po przekroczeniu limitu, np. „5012 / 5000”.
  final String Function(int length, int max) counter;

  String format(RcFormat format) => switch (format) {
    RcFormat.bold => bold,
    RcFormat.italic => italic,
    RcFormat.strike => strike,
    RcFormat.inlineCode => inlineCode,
    RcFormat.codeBlock => codeBlock,
    RcFormat.bulletedList => bulletedList,
    RcFormat.numberedList => numberedList,
    RcFormat.link => link,
    RcFormat.katex => katex,
  };
}

IconData _formatIcon(RcFormat format) => switch (format) {
  RcFormat.bold => RcIcons.bold,
  RcFormat.italic => RcIcons.italic,
  RcFormat.strike => RcIcons.strike,
  RcFormat.inlineCode => RcIcons.code,
  RcFormat.codeBlock => RcIcons.multiline,
  RcFormat.bulletedList => RcIcons.listBullets,
  RcFormat.numberedList => RcIcons.listNumbers,
  RcFormat.link => RcIcons.link,
  RcFormat.katex => RcIcons.katex,
};

/// Pole wiadomości pokoju (`ui-composer/MessageComposer` w oryginale).
///
/// Ramka 90: pole rosnące od 52 (dotyk 48) do `composerMaxHeight`, pod nim
/// pasek akcji na `surfaceNeutral`. Pasek pokazuje całe formatowanie, gdy
/// się mieści, a w wąskiej ramce pogrubienie i ⋯ z resztą. Fokus pola
/// zmienia ramkę na `strokeHighlight` z pierścieniem 2.
///
/// Komponent nie zna logiki pokoju: tekst trzyma [controller], a wysłanie,
/// edycję i blokadę ustala rodzic. Z [blockedReason] zamiast pola jest
/// ramka z tym tekstem.
///
/// Klawiatura w polu: Enter wysyła (z Shift, Ctrl, Alt albo Cmd nowa
/// linia), na dotyku Enter daje nową linię; w trakcie składania znaków
/// (IME) Enter należy do metody wprowadzania. Na Linuksie Enter idzie przez
/// metodę wprowadzania (akcja pola), bo tam zdarzenia klawiszy wyprzedzają
/// tekst wcześniejszych klawiszy. Strzałka w górę w pustym polu
/// woła [onEditLast], Esc w edycji [onCancelEditing], Ctrl+B, Ctrl+I
/// i Ctrl+Shift+X (Cmd na macOS i iOS) formatują zaznaczenie.
///
/// Z [onLink] przycisk linku pyta o tekst i adres (okno rodzica), a bez
/// niego wstawia `[zaznaczenie]()`. Z [onKatex] na końcu formatowania jest
/// KaTeX (pomoc składni). [recorder] zastępuje pole w trakcie nagrywania;
/// wtedy, jak przy [toolbarEnabled] = false, przyciski paska są nieaktywne.
class RcComposer extends StatefulWidget {
  const RcComposer({
    required this.controller,
    required this.focusNode,
    required this.labels,
    required this.placeholder,
    required this.onSend,
    this.canSend = true,
    this.editing = false,
    this.onCancelEditing,
    this.onEditLast,
    this.blockedReason,
    this.maxLength,
    this.quote,
    this.attachments,
    this.leadingActions = const [],
    this.trailingActions = const [],
    this.sendOnEnter,
    this.onLink,
    this.onKatex,
    this.recorder,
    this.toolbarEnabled = true,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final RcComposerLabels labels;

  /// Tekst w pustym polu, także etykieta pola dla czytnika ekranu.
  final String placeholder;

  /// Wysłanie z przycisku i z klawisza Enter; `null`: wysłać nie można
  /// (przycisk nieaktywny, Enter nic nie robi).
  final VoidCallback? onSend;

  /// Czy jest co wysłać (przycisk aktywny). Enter woła [onSend] także przy
  /// fałszu: ta wartość jest z ostatniej budowy, a tekst w polu mógł się od
  /// niej zmienić, więc treść sprawdza rodzic.
  final bool canSend;

  /// Pole zmienia istniejącą wiadomość: tło `statusBackgroundWarning2`,
  /// znacznik nad polem i przycisk anulowania.
  final bool editing;
  final VoidCallback? onCancelEditing;

  /// Strzałka w górę w pustym polu (edycja ostatniej własnej wiadomości).
  final VoidCallback? onEditLast;

  /// Dlaczego nie można pisać; zamiast pola jest ramka z tym tekstem.
  final String? blockedReason;

  /// Limit długości po przycięciu; po przekroczeniu widać licznik.
  final int? maxLength;

  /// Cytowana wiadomość nad ramką.
  final Widget? quote;

  /// Załączniki w ramce między polem a paskiem.
  final Widget? attachments;

  /// Przyciski [RcIconButton] przed formatowaniem (np. emoji).
  final List<Widget> leadingActions;

  /// Przyciski [RcIconButton] za formatowaniem (np. załącznik).
  final List<Widget> trailingActions;

  /// Czy Enter wysyła; domyślnie na desktopie tak, na dotyku nie.
  final bool? sendOnEnter;

  /// Przycisk linku: rodzic pyta o tekst i adres i sam zmienia tekst.
  final VoidCallback? onLink;

  /// Przycisk KaTeX (pomoc składni); null go chowa.
  final VoidCallback? onKatex;

  /// Nagrywanie wiadomości głosowej w miejscu pola (np. czas, odrzuć, wyślij).
  final Widget? recorder;

  /// Czy działa formatowanie (fałsz np. w trakcie nagrywania); akcje rodzica
  /// ([leadingActions], [trailingActions]) wyłącza sam rodzic.
  final bool toolbarEnabled;

  /// Zmiana tekstu pola [focusNode] jak od użytkownika (np. wybrana podpowiedź): pole
  /// przewija się do kursora, a późniejszy stan metody wprowadzania jej nie cofa. Fałsz,
  /// gdy pole nie jest w [RcComposer].
  static bool edit(FocusNode focusNode, TextEditingValue value) {
    final state = focusNode.context
        ?.findAncestorStateOfType<_RcComposerState>();
    state?._edit(value);
    return state != null;
  }

  @override
  State<RcComposer> createState() => _RcComposerState();
}

/// Metoda wprowadzania na Linuksie dowiaduje się o zmianie pola z opóźnieniem i w tym czasie
/// przysyła stan sprzed niej z kolejnymi literami. Wtedy pole wyczyszczone po wysłaniu
/// dostałoby z powrotem wysłany tekst, a nowa linia znikałaby razem z literami wpisanymi
/// zaraz po niej. Taki stan przenosimy na bieżący tekst: zostają tylko dopisane litery.
class _InputLagGuard extends TextInputFormatter {
  _InputLagGuard({required this.onComposed});

  /// Metoda wprowadzania zakończyła składanie znaków (zatwierdziła je).
  final VoidCallback onComposed;

  /// Ostatni stan od metody wprowadzania.
  TextEditingValue? _remote;

  /// Teksty wysłane do metody wprowadzania, których jeszcze nie potwierdziła; jej
  /// następny stan może wyjść od każdego z nich.
  final _sent = <String>[];

  /// Tekst pola po ostatniej zmianie, która przeszła przez formater.
  String? _last;

  /// Zmiana z aplikacji (nie od metody wprowadzania); ta też przechodzi przez formatery.
  bool local = false;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Pole zmienione z pominięciem formatera (np. wyczyszczone po wysłaniu).
    if (_last != null && oldValue.text != _last) _remember(oldValue.text);
    if (!local && _composing(oldValue) && !_composing(newValue)) onComposed();
    final result = _format(oldValue, newValue);
    if (local || result.text != newValue.text) _remember(result.text);
    _last = result.text;
    return result;
  }

  static bool _composing(TextEditingValue value) =>
      value.composing.isValid && !value.composing.isCollapsed;

  void _remember(String text) {
    _sent.add(text);
    if (_sent.length > 16) _sent.removeAt(0);
  }

  TextEditingValue _format(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (local) return newValue;
    final remote = _remote?.text;
    _remote = newValue;
    // Pole i metoda wprowadzania są zgodne albo trwa składanie znaków.
    if (remote == null ||
        remote == oldValue.text ||
        newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue;
    }
    final text = newValue.text;
    if (text == remote) return oldValue;
    var base = remote;
    var at = _insertedAt(remote, text);
    // Stan, który zna już zmianę pola, zawiera bieżący tekst w całości.
    if (at != null &&
        oldValue.text.length >= remote.length &&
        _insertedAt(oldValue.text, text) != null) {
      return newValue;
    }
    if (at == null) {
      // Usunięcie w samym polu.
      if (_insertedAt(text, oldValue.text) != null) return newValue;
      // Stan wyszedł od bieżącego tekstu albo od któregoś z wysłanych: od tego,
      // do którego dopisano najmniej (metoda wprowadzania dopisuje po literze).
      final candidates = [..._sent, oldValue.text];
      var i = -1;
      for (var j = 0; j < candidates.length; j++) {
        if (_insertedAt(candidates[j], text) != null &&
            (i < 0 || candidates[j].length >= candidates[i].length)) {
          i = j;
        }
      }
      if (i < 0 || i == candidates.length - 1) return newValue;
      base = candidates[i];
      _sent.removeRange(0, i);
      at = _insertedAt(base, text)!;
    }
    final inserted = text.substring(at, at + text.length - base.length);
    final current = oldValue.text;
    var prefix = 0;
    while (prefix < base.length &&
        prefix < current.length &&
        base.codeUnitAt(prefix) == current.codeUnitAt(prefix)) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < base.length - prefix &&
        suffix < current.length - prefix &&
        base.codeUnitAt(base.length - 1 - suffix) ==
            current.codeUnitAt(current.length - 1 - suffix)) {
      suffix++;
    }
    // Litery za zmienionym miejscem idą za zmianę (za nową linię, w puste pole).
    final offset = at >= base.length - suffix
        ? at + current.length - base.length
        : at <= prefix
        ? at
        : current.length - suffix;
    return TextEditingValue(
      text: current.replaceRange(offset, offset, inserted),
      selection: TextSelection.collapsed(offset: offset + inserted.length),
    );
  }

  /// Miejsce, w którym [to] ma wstawiony tekst względem [from]; null, gdy to inna zmiana.
  static int? _insertedAt(String from, String to) {
    if (to.length <= from.length) return null;
    var at = 0;
    while (at < from.length && from.codeUnitAt(at) == to.codeUnitAt(at)) {
      at++;
    }
    return to.endsWith(from.substring(at)) ? at : null;
  }
}

class _RcComposerState extends State<RcComposer> {
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_rebuild);
    widget.controller.addListener(_rebuild);
  }

  @override
  void didUpdateWidget(RcComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_rebuild);
      widget.focusNode.addListener(_rebuild);
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_rebuild);
      widget.controller.addListener(_rebuild);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_rebuild);
    widget.controller.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() => setState(() {});

  bool get _shortcutModifier {
    final keys = HardwareKeyboard.instance;
    return switch (defaultTargetPlatform) {
      TargetPlatform.macOS || TargetPlatform.iOS => keys.isMetaPressed,
      _ => keys.isControlPressed,
    };
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final value = widget.controller.value;
    // Klawisze w trakcie składania znaków należą do metody wprowadzania.
    if (value.composing.isValid && !value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final modified =
        keys.isShiftPressed ||
        keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isMetaPressed;

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (!_sendOnEnter) return KeyEventResult.ignored;
      if (_enterThroughInput) {
        // Akcja pola przyjdzie po tekście klawiszy wciśniętych przed Enter;
        // wtedy [_onInputAction] wyśle albo wstawi nową linię.
        _dropStaleEnters();
        // IBus i Fcitx bez przechwytywania klawiszy oddają nieobsłużony
        // klawisz drugi raz, z tym samym czasem; akcja przyjdzie jedna.
        final copy = _enters.any(
          (e) => !e.composed && e.stamp == event.timeStamp,
        );
        if (!copy) {
          _enters.add((
            newLine: modified,
            at: DateTime.now(),
            stamp: event.timeStamp,
            composed: false,
          ));
        }
        return KeyEventResult.ignored;
      }
      if (modified) {
        _newLine();
      } else {
        widget.onSend?.call();
      }
      return KeyEventResult.handled;
    }

    if (_shortcutModifier && !keys.isAltPressed && widget.toolbarEnabled) {
      final format = switch (key) {
        LogicalKeyboardKey.keyB when !keys.isShiftPressed => RcFormat.bold,
        LogicalKeyboardKey.keyI when !keys.isShiftPressed => RcFormat.italic,
        LogicalKeyboardKey.keyX when keys.isShiftPressed => RcFormat.strike,
        _ => null,
      };
      if (format != null) {
        _format(format);
        return KeyEventResult.handled;
      }
    }

    if (modified) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowUp &&
        value.text.isEmpty &&
        widget.onEditLast != null) {
      widget.onEditLast!();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape &&
        widget.editing &&
        widget.onCancelEditing != null) {
      widget.onCancelEditing!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool get _sendOnEnter => widget.sendOnEnter ?? !RcMetrics.of(context).isTouch;

  /// Linux (GTK) wysyła zdarzenie klawisza do aplikacji od razu, a tekst
  /// klawisza dopiero po jej odpowiedzi. Enter obsłużony w aplikacji
  /// wyprzedza więc tekst szybko wpisanych liter (wysyłka bez końcówki, która
  /// potem wraca do pola). Enter przepuszczony do metody wprowadzania wraca
  /// jako akcja pola w kolejności z tekstem.
  bool get _enterThroughInput =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux && _sendOnEnter;

  late final _lagGuard = _InputLagGuard(onComposed: _onComposed);

  /// Enter przepuszczone do metody wprowadzania, od najstarszego (z
  /// modyfikatorem: nowa linia). Akcja przychodzi zaraz po klawiszu; Enter
  /// bez akcji (zjedzone przez metodę wprowadzania przy składaniu znaków)
  /// po [_enterAction] nie może przypisać swojego rodzaju kolejnemu.
  /// [composed]: w czasie czekania na akcję metoda wprowadzania zatwierdziła
  /// składanie znaków, może właśnie tym Enter.
  /// [stamp]: czas zdarzenia klawisza.
  final _enters =
      <({bool newLine, DateTime at, Duration stamp, bool composed})>[];

  void _onComposed() {
    for (var i = 0; i < _enters.length; i++) {
      final e = _enters[i];
      _enters[i] = (
        newLine: e.newLine,
        at: e.at,
        stamp: e.stamp,
        composed: true,
      );
    }
  }

  static const _enterAction = Duration(seconds: 1);

  void _dropStaleEnters() {
    final now = DateTime.now();
    _enters.removeWhere((e) => now.difference(e.at) > _enterAction);
  }

  void _onInputAction() {
    _dropStaleEnters();
    // Enter, który zatwierdził składanie, akcji nie dostał: ta jest
    // późniejszego.
    while (_enters.length > 1 && _enters.first.composed) {
      _enters.removeAt(0);
    }
    final newLine = _enters.isNotEmpty && _enters.removeAt(0).newLine;
    if (newLine) {
      _newLine();
    } else {
      widget.onSend?.call();
    }
  }

  /// Nowa linia sami: tak samo na każdej platformie i w przeglądarce.
  void _newLine() {
    final value = widget.controller.value;
    final s = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    _edit(value.replaced(s, '\n'));
  }

  List<RcFormat> get _formats => [
    for (final f in RcFormat.values)
      if (f != RcFormat.katex || widget.onKatex != null) f,
  ];

  void _format(RcFormat format) {
    switch (format) {
      case RcFormat.link when widget.onLink != null:
        widget.onLink!();
      case RcFormat.katex:
        widget.onKatex?.call();
      default:
        _edit(rcApplyFormat(widget.controller.value, format));
        widget.focusNode.requestFocus();
    }
  }

  /// Zmiana tekstu jak od użytkownika: pole przewija się do kursora, czego
  /// samo przypisanie do kontrolera nie robi.
  void _edit(TextEditingValue value) {
    final field = widget.focusNode.context
        ?.findAncestorStateOfType<EditableTextState>();
    if (field == null) {
      widget.controller.value = value;
    } else {
      _lagGuard.local = true;
      try {
        field.userUpdateTextEditingValue(value, SelectionChangedCause.keyboard);
      } finally {
        _lagGuard.local = false;
      }
    }
  }

  /// Menu ⋯ z formatowaniem [formats], które nie zmieściło się na pasku.
  Future<void> _moreFormatting(
    BuildContext buttonContext,
    List<RcFormat> formats,
  ) async {
    final format = await showRcMenu<RcFormat>(
      context: buttonContext,
      semanticLabel: widget.labels.moreFormatting,
      sections: [
        RcMenuSection(
          items: [
            for (final f in formats)
              RcMenuItem(
                value: f,
                label: widget.labels.format(f),
                icon: _formatIcon(f),
              ),
          ],
        ),
      ],
    );
    if (format != null && mounted) _format(format);
  }

  @override
  Widget build(BuildContext context) {
    final reason = widget.blockedReason;
    if (reason != null) return _Blocked(reason: reason);

    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final focused = widget.focusNode.hasFocus;
    final border = focused
        ? c.strokeHighlight
        : _hovered
        ? c.strokeDark
        : RcComponentColors.of(context).inputBorder;

    final frame = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(color: border, width: m.borderDefault),
        boxShadow: focused
            ? RcShadows.of(context)
                  .focusRing(c.shadowHighlight, width: m.focusRingWidth)
            : null,
      ),
      // DecoratedBox nie odsuwa treści od ramki, więc odstęp jej grubości.
      child: Padding(
        padding: EdgeInsets.all(m.borderDefault),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(m.radiusMedium - m.borderDefault),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              widget.recorder ?? _field(context),
              ?widget.attachments,
              _toolbar(context),
            ],
          ),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?widget.quote,
        if (widget.editing) _EditingHint(labels: widget.labels),
        // Klik w pasek nie zabiera fokusu polu (zaznaczenie zostaje).
        TextFieldTapRegion(
          child: MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: frame,
          ),
        ),
      ],
    );
  }

  Widget _field(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final style = t.p2.copyWith(color: c.fontDefault);
    // Pole ma przy skali 1 dokładnie composerMinHeight; większy tekst je
    // powiększa.
    final lineHeight = style.fontSize! * style.height!;
    final paddingV = ((m.composerMinHeight - lineHeight) / 2).clamp(
      0.0,
      double.infinity,
    );
    return ColoredBox(
      color: widget.editing ? c.statusBackgroundWarning2 : c.surfaceLight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: m.composerMaxHeight),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: Semantics(
            label: widget.placeholder,
            // TextField potrzebuje przodka Material; przezroczysty nic nie
            // rysuje.
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: widget.controller,
                focusNode: widget.focusNode,
                minLines: 1,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                // Akcja bez zdjęcia fokusu: „send” restartuje połączenie
                // z metodą wprowadzania, a litery wpisane w tym czasie giną.
                textInputAction: _enterThroughInput
                    ? TextInputAction.unspecified
                    : TextInputAction.newline,
                // Bez domyślnego zakończenia edycji (zdjęcie fokusu).
                onEditingComplete: () {},
                onSubmitted: (_) => _onInputAction(),
                inputFormatters: _enterThroughInput ? [_lagGuard] : null,
                textCapitalization: TextCapitalization.sentences,
                style: style,
                cursorColor: c.strokeHighlight,
                decoration:
                    InputDecoration.collapsed(
                      hintText: null,
                      // Nazwę pola czytnik dostaje raz, z Semantics wyżej.
                      hint: ExcludeSemantics(
                        child: Text(
                          widget.placeholder,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.p2.copyWith(color: c.fontHint),
                        ),
                      ),
                    ).copyWith(
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: m.spacing(12),
                        vertical: paddingV,
                      ),
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final gap = m.spacing(4);

    final max = widget.maxLength;
    final length = widget.controller.text.trim().length;
    final over = max != null && length > max;

    return ColoredBox(
      color: c.surfaceNeutral,
      child: Padding(
        padding: EdgeInsets.all(gap),
        child: Row(
          spacing: gap,
          children: [
            Expanded(
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                label: widget.labels.toolbar,
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: gap,
                      children: _actions(context, constraints.maxWidth),
                    ),
                  ),
                ),
              ),
            ),
            if (over)
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  widget.labels.counter(length, max),
                  style: t.c1.copyWith(color: c.fontDanger),
                ),
              ),
            if (widget.editing && widget.onCancelEditing != null)
              RcButton(
                onPressed: widget.onCancelEditing,
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                child: Text(widget.labels.cancelEditing),
              ),
            _SendButton(
              label: widget.labels.send,
              onPressed: widget.canSend ? widget.onSend : null,
            ),
          ],
        ),
      ),
    );
  }

  /// Akcje paska: całe formatowanie, gdy się mieści w [width], inaczej
  /// pogrubienie i ⋯ (jak wariant `small` oryginału).
  List<Widget> _actions(BuildContext context, double width) {
    final m = RcMetrics.of(context);
    final gap = m.spacing(4);
    final button = m.iconButtonSize > m.minTapTarget
        ? m.iconButtonSize
        : m.minTapTarget;
    final divider = m.borderDefault + 2 * gap;

    final enabled = widget.toolbarEnabled;
    Widget formatButton(RcFormat f) => RcIconButton(
      icon: _formatIcon(f),
      semanticLabel: widget.labels.format(f),
      onPressed: enabled ? () => _format(f) : null,
    );

    final formats = _formats;
    final leading = widget.leadingActions;
    final trailing = widget.trailingActions;
    final dividers = (leading.isEmpty ? 0 : 1) + (trailing.isEmpty ? 0 : 1);
    double needed(int formatButtons) {
      final buttons = leading.length + formatButtons + trailing.length;
      return buttons * button +
          dividers * divider +
          (buttons + dividers - 1) * gap;
    }

    // Najwęższe okno: całe formatowanie w ⋯, żeby akcje (mikrofon, pliki)
    // zostały widoczne.
    final shown = needed(formats.length) <= width
        ? formats
        : needed(2) <= width
        ? const [RcFormat.bold]
        : const <RcFormat>[];
    final hidden = formats.skip(shown.length).toList();

    return [
      ...leading,
      if (leading.isNotEmpty) const _ToolbarDivider(),
      for (final f in shown) formatButton(f),
      if (hidden.isNotEmpty)
        Builder(
          builder: (buttonContext) => RcIconButton(
            icon: RcIcons.meatballs,
            semanticLabel: widget.labels.moreFormatting,
            onPressed: enabled
                ? () => _moreFormatting(buttonContext, hidden)
                : null,
          ),
        ),
      if (trailing.isNotEmpty) const _ToolbarDivider(),
      ...trailing,
    ];
  }
}

/// Pionowa linia `strokeLight` między grupami akcji (fuselage `Divider`
/// `vertical small variation='light'`, wzorzec kompozytor).
class _ToolbarDivider extends StatelessWidget {
  const _ToolbarDivider();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return ExcludeSemantics(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: m.spacing(4)),
        child: ColoredBox(
          color: RcColors.of(context).strokeLight,
          child: SizedBox(width: m.borderDefault, height: m.iconSize),
        ),
      ),
    );
  }
}

/// Wysyłanie: nieaktywne szara ikona, aktywne wypełnione `primary`.
class _SendButton extends StatelessWidget {
  const _SendButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => RcTapTarget(
    onTap: onPressed,
    semanticLabel: label,
    builder: (context, state) {
      final c = RcColors.of(context);
      final m = RcMetrics.of(context);
      final v = c.primary;
      final background = !state.enabled
          ? Colors.transparent
          : state.pressed
          ? v.backgroundPress
          : state.hovered
          ? v.backgroundHover
          : v.background;
      return Container(
        width: m.iconButtonSize,
        height: m.iconButtonSize,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(m.radiusMedium),
        ),
        foregroundDecoration: state.focused
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(m.radiusMedium),
                border: Border.all(
                  color: c.shadowHighlight,
                  width: m.focusRingWidth,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
              )
            : null,
        child: Icon(
          RcDirectionalIcons.send,
          size: m.iconSize,
          color: state.enabled ? v.font : c.secondary.fontDisabled,
        ),
      );
    },
  );
}

/// Znacznik edycji nad ramką i podpowiedź klawiszy (tylko na desktopie).
class _EditingHint extends StatelessWidget {
  const _EditingHint({required this.labels});

  final RcComposerLabels labels;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: m.spacing(4)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: m.spacing(8),
        children: [
          Flexible(child: RcTag(label: labels.editing)),
          if (!m.isTouch)
            Flexible(
              child: Text(
                labels.editingHint,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: t.c1.copyWith(color: c.fontHint),
              ),
            ),
        ],
      ),
    );
  }
}

/// Zamiast pola, gdy nie można pisać (`MessageFooterCallout`).
class _Blocked extends StatelessWidget {
  const _Blocked({required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Container(
      constraints: BoxConstraints(minHeight: m.spacing(48)),
      padding: EdgeInsets.all(m.spacing(8)),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.surfaceTint,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(
          color: RcComponentColors.of(context).inputBorder,
          width: m.borderMedium,
        ),
      ),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Text(
          reason,
          textAlign: TextAlign.center,
          style: t.p2.copyWith(color: c.fontDefault),
        ),
      ),
    );
  }
}
