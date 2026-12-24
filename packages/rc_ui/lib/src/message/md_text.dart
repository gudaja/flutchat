import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/src/components/rc_browser_context_menu.dart';
import 'package:rc_ui/src/message/md_render_context.dart';
import 'package:rc_ui/src/message/rc_bidi.dart';
import 'package:rc_ui/src/message/rc_emoji.dart';
import 'package:rc_ui/src/message/rc_inline_code.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Akapit treści: węzły w linii jako jeden [Text.rich].
///
/// Linki, wzmianki i zakryte spoilery są celami klawiatury: każdy ma własny
/// [FocusNode] w kolejności tekstu, Enter albo spacja go aktywuje, a fokus
/// rysuje ramkę wokół jego fragmentu tekstu.
class MdParagraphText extends StatefulWidget {
  const MdParagraphText({
    required this.inlines,
    required this.style,
    required this.context,
    required this.firstSpoilerId,
    this.textAlign,
    super.key,
  });

  final List<MdInline> inlines;
  final TextStyle style;
  final MdRenderContext context;
  final int firstSpoilerId;
  final TextAlign? textAlign;

  @override
  State<MdParagraphText> createState() => _MdTextState();
}

class _MdTextState extends State<MdParagraphText> {
  final _textKey = GlobalKey();
  _Spans? _spans;

  /// Kierunek akapitu z pierwszego silnego znaku (jak `dir="auto"`
  /// w oryginale); null bez silnego znaku.
  late TextDirection? _ownDirection = _detectDirection();

  TextDirection? _detectDirection() =>
      rcFirstStrongDirection(plainText([MdParagraph(widget.inlines)]));
  final _nodes = <FocusNode>[];
  int? _focused;

  @override
  void didUpdateWidget(MdParagraphText oldWidget) {
    super.didUpdateWidget(oldWidget);
    // RcMessageBody buduje nowe widżety tylko przy zmianie danych, motywu
    // albo odsłonięciu spoilera, więc tu nie trzeba porównywać pól.
    if (!identical(oldWidget, widget)) {
      _invalidate();
      _ownDirection = _detectDirection();
    }
  }

  @override
  void dispose() {
    _invalidate();
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _invalidate() {
    for (final r in _spans?.recognizers ?? const <GestureRecognizer>[]) {
      r.dispose();
    }
    _spans = null;
  }

  void _syncNodes(int count) {
    while (_nodes.length > count) {
      _nodes.removeLast().dispose();
    }
    while (_nodes.length < count) {
      _nodes.add(
        FocusNode(debugLabel: 'md-target-${_nodes.length}')
          ..addListener(_onFocusChange),
      );
    }
    if (_focused != null && _focused! >= count) _focused = null;
  }

  void _onFocusChange() {
    final index = _nodes.indexWhere((n) => n.hasPrimaryFocus);
    final focused = index < 0 ? null : index;
    if (focused != _focused) setState(() => _focused = focused);
  }

  void _activate(int index, _Target target) {
    // Odsłonięty spoiler przestaje być celem. Gdy był ostatnim celem akapitu,
    // jego węzeł znika, a fokus wracał do poprzednio fokusowanego elementu.
    final node = _nodes[index];
    if (target.reveals && index == _nodes.length - 1 && node.hasPrimaryFocus) {
      node.nextFocus();
    }
    target.activate();
  }

  @override
  Widget build(BuildContext context) {
    final ambient = Directionality.of(context);
    final direction = _ownDirection ?? ambient;
    if (_spans != null && _spans!.direction != direction) _invalidate();
    final spans = _spans ??= _Spans(
      widget.context,
      widget.firstSpoilerId,
      direction,
    )..inlines(widget.inlines, _InlineStyle(widget.style));
    _syncNodes(spans.targets.length);

    Widget result = Text.rich(
      TextSpan(children: spans.spans),
      key: _textKey,
      style: widget.style,
      textAlign: widget.textAlign,
    );
    if (spans.targets.isEmpty) {
      // W kafelku tekst czyta etykieta wiadomości; czytnik dostaje tylko
      // elementy klikalne.
      return _directional(
        ambient,
        direction,
        MessageTileScope.contains(context)
            ? ExcludeSemantics(child: result)
            : result,
      );
    }

    final focused = _focused;
    result = CustomPaint(
      foregroundPainter: focused == null
          ? null
          : _FocusRingPainter(
              textKey: _textKey,
              target: spans.targets[focused],
              context: widget.context,
            ),
      child: result,
    );
    // Węzły są zagnieżdżone wokół jednego tekstu; kolejność wyznacza
    // FocusTraversalOrder, bo wszystkie mają ten sam prostokąt.
    for (var i = spans.targets.length - 1; i >= 0; i--) {
      final target = spans.targets[i];
      result = FocusTraversalOrder(
        order: NumericFocusOrder(i.toDouble()),
        child: Actions(
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => _activate(i, target),
            ),
            // Enter na web.
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) => _activate(i, target),
            ),
          },
          child: Focus(
            focusNode: _nodes[i],
            includeSemantics: false,
            child: result,
          ),
        ),
      );
    }
    return _directional(
      ambient,
      direction,
      FocusTraversalGroup(policy: OrderedTraversalPolicy(), child: result),
    );
  }

  /// Akapit w kierunku innym niż otoczenie: [Directionality] obejmuje też
  /// wstawki (kod w linii, emoji) i wyrównuje tekst do jego początku.
  static Widget _directional(
    TextDirection ambient,
    TextDirection direction,
    Widget child,
  ) => direction == ambient
      ? child
      : Directionality(textDirection: direction, child: child);
}

/// Fragment tekstu, który da się aktywować klawiaturą.
final class _Target {
  _Target(
    this.start,
    this.end,
    this.activate, {
    required this.mention,
    this.reveals = false,
  });

  final int start;
  final int end;
  final VoidCallback activate;

  /// Wzmianka ma szerszy cień fokusu niż link (§3.3).
  final bool mention;

  /// Zakryty spoiler: po aktywacji przestaje być celem.
  final bool reveals;
}

@immutable
final class _InlineStyle {
  const _InlineStyle(this.text, {this.recognizer});

  final TextStyle text;

  /// Recognizer linku obejmującego ten fragment.
  final GestureRecognizer? recognizer;

  _InlineStyle withText(TextStyle text) =>
      _InlineStyle(text, recognizer: recognizer);
}

/// Buduje płaską listę spanów i zapamiętuje przesunięcia celów.
///
/// Przesunięcia liczymy jak [RenderParagraph]: [WidgetSpan] to jeden znak.
final class _Spans {
  _Spans(this.ctx, this.spoilerId, this.direction);

  final MdRenderContext ctx;
  int spoilerId;

  /// Kierunek akapitu; w akapicie od prawej adresy są wstawką od lewej.
  final TextDirection direction;
  final spans = <InlineSpan>[];
  final targets = <_Target>[];
  final recognizers = <GestureRecognizer>[];
  int _length = 0;

  void _text(
    String text,
    TextStyle style, {
    GestureRecognizer? recognizer,
    String? semanticsLabel,
  }) {
    if (text.isEmpty) return;
    spans.add(
      TextSpan(
        text: text,
        style: style,
        recognizer: recognizer,
        semanticsLabel: semanticsLabel,
      ),
    );
    _length += text.length;
  }

  void _widget(
    Widget child,
    TextStyle style, {
    PlaceholderAlignment alignment = PlaceholderAlignment.baseline,
  }) {
    spans.add(
      WidgetSpan(
        child: child,
        alignment: alignment,
        baseline: TextBaseline.alphabetic,
        style: style,
      ),
    );
    _length += 1;
  }

  TapGestureRecognizer _tap(VoidCallback onTap, {required bool link}) {
    // Link ma własny typ: na web prawy przycisk zostawia na nim menu przeglądarki.
    final r = (link ? RcLinkTapRecognizer() : TapGestureRecognizer())
      ..onTap = onTap;
    recognizers.add(r);
    return r;
  }

  /// Fragment klikalny: recognizer dla myszy i dotyku oraz cel klawiatury.
  void _interactive(
    VoidCallback? onTap,
    _InlineStyle s, {
    required bool mention,
    required void Function(_InlineStyle s) body,
  }) {
    // Wewnątrz linku obowiązuje link; drugi cel w tym samym miejscu
    // pomyliłby i dotyk, i klawiaturę.
    if (onTap == null || s.recognizer != null || ctx.hidden) {
      body(s);
      return;
    }
    final start = _length;
    body(_InlineStyle(s.text, recognizer: _tap(onTap, link: !mention)));
    if (_length > start) {
      targets.add(_Target(start, _length, onTap, mention: mention));
    }
  }

  void inlines(List<MdInline> nodes, _InlineStyle s) {
    for (final node in nodes) {
      inline(node, s);
    }
  }

  void _plain(String text, _InlineStyle s) {
    if (ctx.hidden) {
      _text(maskSpoiler(text), ctx.hiddenStyle(s.text));
      return;
    }
    final pattern = _highlight;
    if (pattern == null) {
      _text(text, s.text, recognizer: s.recognizer);
      return;
    }
    // Tło ostrzeżenia jest jasne we wszystkich motywach, więc tekst zawsze ciemny.
    final marked = s.text.copyWith(
      backgroundColor: ctx.colors.statusBackgroundWarning,
      color: ctx.colors.fontPureBlack,
    );
    var start = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.end == match.start) continue;
      _text(
        text.substring(start, match.start),
        s.text,
        recognizer: s.recognizer,
      );
      _text(match[0]!, marked, recognizer: s.recognizer);
      start = match.end;
    }
    _text(text.substring(start), s.text, recognizer: s.recognizer);
  }

  late final RegExp? _highlight = switch (ctx.options.highlight?.trim()) {
    final text? when text.isNotEmpty => RegExp(
      RegExp.escape(text),
      caseSensitive: false,
      unicode: true,
    ),
    _ => null,
  };

  void inline(MdInline node, _InlineStyle s) {
    final c = ctx.colors;
    final options = ctx.options;
    switch (node) {
      case MdText(:final text) || MdFallback(:final text):
        _plain(text, s);
      case MdBold(:final children):
        inlines(
          children,
          s.withText(s.text.copyWith(fontWeight: FontWeight.w700)),
        );
      case MdItalic(:final children):
        inlines(
          children,
          s.withText(s.text.copyWith(fontStyle: FontStyle.italic)),
        );
      case MdStrike(:final children):
        inlines(
          children,
          s.withText(
            s.text.copyWith(
              decoration: TextDecoration.combine([
                ?s.text.decoration,
                TextDecoration.lineThrough,
              ]),
            ),
          ),
        );
      case MdSpoiler(:final children):
        _spoiler(children, s);
      case MdInlineCode(:final text):
        if (ctx.hidden) {
          _plain(text, s);
        } else {
          _widget(
            RcInlineCode(
              text,
              style: ctx.typography.mono.copyWith(
                color: ctx.colors.fontDefault,
              ),
            ),
            s.text,
          );
        }
      case MdInlineKatex(:final tex):
        _plain(
          tex,
          s.withText(
            ctx.typography.monoBlock.copyWith(
              color: s.text.color,
              decoration: s.text.decoration,
            ),
          ),
        );
      case MdLink(:final url, :final label):
        final content = label.isEmpty ? [MdText(url)] : label;
        // Sam adres w akapicie od prawej: wstawka od lewej (tylko w widoku,
        // nie w etykiecie przekazywanej dalej).
        final shown = label.isEmpty
            ? [MdText(rcLtrIsolate(url, direction))]
            : label;
        if (!node.clickable) {
          inlines(shown, s);
        } else {
          final linkStyle = s.text.copyWith(
            color: c.fontInfo,
            decoration: TextDecoration.combine([
              ?s.text.decoration,
              TextDecoration.underline,
            ]),
            decorationColor: c.fontInfo,
          );
          final onTap = options.onLinkTap;
          _interactive(
            onTap == null
                ? null
                : () => onTap(
                    url,
                    plainText([MdParagraph(content)], showSpoilers: true),
                  ),
            s.withText(linkStyle),
            mention: false,
            body: (s) => inlines(shown, s),
          );
        }
      case MdImage(:final url, :final alt):
        final image = ctx.options.imageBuilder;
        if (image != null && !ctx.hidden) {
          _widget(
            image(url, alt),
            s.text,
            alignment: PlaceholderAlignment.middle,
          );
        } else {
          // Obraz z obcego adresu pokazujemy jako link: nie pobieramy go sami.
          inline(MdLink(url, [MdText(alt.isEmpty ? url : alt)]), s);
        }
      case MdUserMention():
        _userMention(node, s);
      case MdChannelMention(:final name, :final channel):
        if (channel == null) {
          _plain('#$name', s);
        } else {
          final onTap = options.onChannelMentionTap;
          _interactive(
            onTap == null ? null : () => onTap(node),
            s.withText(
              s.text.copyWith(
                color: c.statusFontOnInfo,
                fontWeight: FontWeight.w700,
              ),
            ),
            mention: true,
            body: (s) => _plain(channel.name ?? name, s),
          );
        }
      case MdEmoji():
        _emoji(node, s);
      case MdColor():
        _color(node, s);
      case MdTimestamp():
        _plain(ctx.formatTimestamp(node), s);
    }
  }

  void _spoiler(List<MdInline> children, _InlineStyle s) {
    final id = spoilerId++;
    if (!ctx.hidden && ctx.isRevealed(id)) {
      inlines(children, s);
      return;
    }
    // Zagnieżdżone spoilery dostają numery, choć ich nie rysujemy.
    spoilerId += countSpoilers(children);
    final masked = maskSpoiler(
      plainText(
        [MdParagraph(children)],
        showSpoilers: true,
        formatTimestamp: ctx.formatTimestamp,
      ),
    );
    final style = ctx.hiddenStyle(s.text);
    if (ctx.hidden || s.recognizer != null) {
      _text(masked, style, semanticsLabel: ctx.options.labels.spoiler);
      return;
    }
    void reveal() => ctx.onReveal(id);
    final start = _length;
    _text(
      masked,
      style,
      recognizer: _tap(reveal, link: false),
      semanticsLabel: ctx.options.labels.spoiler,
    );
    targets.add(_Target(start, _length, reveal, mention: false, reveals: true));
  }

  void _userMention(MdUserMention node, _InlineStyle s) {
    final c = ctx.colors;
    final options = ctx.options;
    final user = node.user;
    if (!node.isResolved) {
      _plain('@${node.username}', s);
      return;
    }
    final isMe =
        !node.isGroup &&
        user != null &&
        ((options.myUserId != null && user.id == options.myUserId) ||
            (options.myUsername != null &&
                (user.username ?? node.username) == options.myUsername));
    final color = node.isGroup
        ? c.statusFontOnService1
        : isMe
        ? c.statusFontOnDanger
        : c.statusFontOnWarning;
    final label = node.isGroup || user == null
        ? node.username
        : user.displayName(useRealName: options.useRealName);
    final onTap = options.onUserMentionTap;
    _interactive(
      onTap == null ? null : () => onTap(node),
      s.withText(s.text.copyWith(color: color, fontWeight: FontWeight.w700)),
      mention: true,
      body: (s) => _plain(label, s),
    );
  }

  void _emoji(MdEmoji node, _InlineStyle s) {
    if (ctx.hidden) {
      _plain(node.text, s);
      return;
    }
    if (node.unicode case final unicode?) {
      _text(unicode, rcEmojiStyle(s.text), recognizer: s.recognizer);
      return;
    }
    final code = node.shortCode;
    switch (code == null ? null : ctx.options.emojiResolver?.resolve(code)) {
      case RcUnicodeEmoji(:final char):
        _text(char, rcEmojiStyle(s.text), recognizer: s.recognizer);
      case RcImageEmoji(:final image):
        final style = s.text;
        _widget(
          _InlineEmojiImage(
            image: image,
            label: node.text,
            // Obraz zajmuje wysokość linii, jak emoji w oryginale.
            size: (style.fontSize ?? 0) * (style.height ?? 1),
          ),
          style,
          alignment: PlaceholderAlignment.middle,
        );
      case null:
        _plain(node.text, s);
    }
  }

  void _color(MdColor node, _InlineStyle s) {
    if (!ctx.hidden) {
      _widget(
        _ColorSwatch(
          color: _contentColor(node),
          border: ctx.colors.strokeLight,
          size: s.text.fontSize ?? 0,
        ),
        s.text,
        alignment: PlaceholderAlignment.middle,
      );
      _text('\u00a0', s.text);
    }
    _plain(node.hex, s);
  }
}

class _InlineEmojiImage extends StatelessWidget {
  const _InlineEmojiImage({
    required this.image,
    required this.label,
    required this.size,
  });

  final ImageProvider image;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scaled = MediaQuery.textScalerOf(context).scale(size);
    return Semantics(
      label: label,
      image: true,
      child: Image(
        image: image,
        width: scaled,
        height: scaled,
        excludeFromSemantics: true,
      ),
    );
  }
}

// Kolor pochodzi z treści wiadomości, nie z motywu.
Color _contentColor(MdColor n) =>
    Color.fromARGB(n.a, n.r, n.g, n.b); // rc-token-ok: kolor z treści

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.color,
    required this.border,
    required this.size,
  });

  final Color color;
  final Color border;

  /// Rozmiar czcionki: kwadrat ma 1em, jak w oryginale.
  final double size;

  @override
  Widget build(BuildContext context) {
    final side = MediaQuery.textScalerOf(context).scale(size);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: border),
        ),
        child: SizedBox.square(dimension: side),
      ),
    );
  }
}

/// Ramka fokusu wokół fragmentu tekstu (§3: ramka 1 `strokeHighlight` i cień;
/// wzmianka: cień 3 `strokeExtraLightHighlight`).
class _FocusRingPainter extends CustomPainter {
  _FocusRingPainter({
    required this.textKey,
    required this.target,
    required this.context,
  });

  final GlobalKey textKey;
  final _Target target;
  final MdRenderContext context;

  @override
  void paint(Canvas canvas, Size size) {
    final paragraph = _paragraphIn(textKey.currentContext?.findRenderObject());
    if (paragraph == null) return;
    final c = context.colors;
    final m = context.metrics;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: target.start, extentOffset: target.end),
    );
    final ringWidth = target.mention
        ? m.focusRingWidth + m.borderDefault
        : m.focusRingWidth;
    final ringColor = target.mention
        ? c.strokeExtraLightHighlight
        : c.shadowHighlight;
    final radius = Radius.circular(m.radiusMedium);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth
      ..color = ringColor;
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = m.borderDefault
      ..color = c.strokeHighlight;
    for (final box in boxes) {
      final rect = box.toRect();
      final inner = rect.inflate(m.borderDefault / 2);
      final outer = rect.inflate(m.borderDefault + ringWidth / 2);
      canvas
        ..drawRRect(RRect.fromRectAndRadius(outer, radius), ring)
        ..drawRRect(RRect.fromRectAndRadius(inner, radius), border);
    }
  }

  /// [Text] w obszarze zaznaczania owija akapit np. w [MouseRegion].
  static RenderParagraph? _paragraphIn(RenderObject? node) {
    if (node == null || node is RenderParagraph) {
      return node as RenderParagraph?;
    }
    RenderParagraph? found;
    node.visitChildren((child) => found ??= _paragraphIn(child));
    return found;
  }

  @override
  bool shouldRepaint(_FocusRingPainter old) =>
      old.target != target || old.context != context;
}
