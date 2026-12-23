import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/components/rc_browser_context_menu.dart';
import 'package:rc_ui/src/components/rc_button.dart';
import 'package:rc_ui/src/components/rc_tap_target.dart';
import 'package:rc_ui/src/components/rc_tooltip.dart';
import 'package:rc_ui/src/message/md_render_context.dart';
import 'package:rc_ui/src/message/rc_bidi.dart';
import 'package:rc_ui/src/message/rc_message_hover_toolbar.dart';
import 'package:rc_ui/src/message/rc_role_tag.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';
import 'package:rc_ui/src/theme/rc_component_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Prośba o menu wiadomości.
///
/// [anchor] to prostokąt w układzie ekranu: punkt kliknięcia prawym
/// przyciskiem albo przytrzymania, przycisk ⋮ albo cały kafelek (klawisz
/// menu, Shift+F10, czytnik ekranu). [pointerKind] to rodzaj wskaźnika, jeśli
/// znany. Oba pasują do `showRcMenu(anchorRect:, pointerKind:)`.
typedef RcMessageMenuCallback = void Function(
  Rect anchor,
  PointerDeviceKind? pointerKind,
);

/// Nieudana wysyłka: komunikat z przyciskami ponowienia i usunięcia.
@immutable
final class RcMessageFailure {
  const RcMessageFailure({
    required this.label,
    required this.retryLabel,
    required this.onRetry,
    required this.deleteLabel,
    required this.onDelete,
  });

  /// Np. „Nie wysłano”.
  final String label;
  final String retryLabel;
  final VoidCallback? onRetry;
  final String deleteLabel;
  final VoidCallback? onDelete;
}

/// Wiadomość na osi rozmowy (`fuselage/components/Message`, wzorce
/// `wiadomosc`, `wiadomosc-sekwencyjna`).
///
/// Pełna: awatar 36 w kolumnie 36, odstęp 8, nagłówek (nazwa, login, role,
/// godzina, znaczniki) i treść; jedna linia daje 52. Sekwencyjna (kolejna
/// tego samego autora): bez awatara i nagłówka, 32; znaczniki stoją wtedy
/// w pustej kolumnie. Na dotyku padding 4/12 i tekst 16/22.
///
/// Kafelek nie zna modelu wiadomości: dostaje gotowe teksty, widżety
/// ([body] zwykle `RcMessageBody`) i wywołania zwrotne. Tło: edycja
/// `statusBackgroundWarning2`, podświetlenie `surfaceNeutral`, hover i fokus
/// `surfaceHover`. Pasek akcji ([actions], ⋮) pokazuje się nad wierszem po
/// najechaniu myszą i przy fokusie klawiatury (tylko profil desktop) w
/// najbliższym `Overlay`; aplikacja może owinąć listę własnym `Overlay`,
/// żeby pasek nie wychodził poza nią. Menu otwiera prawy przycisk myszy,
/// długie naciśnięcie na dotyku, klawisz menu i Shift+F10.
///
/// Czytnik ekranu dostaje jedną etykietę [semanticLabel] (nagłówek jest
/// w niej pominięty) i akcje: [actions] oraz menu; elementy klikalne treści
/// zostają osobnymi pozycjami.
class RcMessageTile extends StatefulWidget {
  const RcMessageTile({
    required this.body,
    required this.semanticLabel,
    this.sequential = false,
    this.avatar,
    this.name,
    this.username,
    this.roles = const [],
    this.time,
    this.timeTooltip,
    this.editedLabel,
    this.pinnedLabel,
    this.encryptedLabel,
    this.starredLabel,
    this.archivedLabel,
    this.highlighted = false,
    this.editing = false,
    this.pending = false,
    this.waitingLabel,
    this.failure,
    this.attachments,
    this.linkPreview,
    this.reactions,
    this.thread,
    this.actions = const [],
    this.menuLabel,
    this.onMenu,
    this.menuOpen = false,
    this.focusNode,
    this.onAuthor,
    this.authorLabel,
    super.key,
  }) : assert(sequential || name != null, 'pełna wiadomość wymaga name'),
       assert(onMenu == null || menuLabel != null, 'onMenu wymaga menuLabel'),
       assert(
         onAuthor == null || authorLabel != null,
         'onAuthor wymaga etykiety',
       );

  /// Treść, zwykle `RcMessageBody`.
  final Widget body;

  /// Opis całej wiadomości dla czytnika ekranu.
  final String semanticLabel;

  /// Kolejna wiadomość tego samego autora: bez awatara i nagłówka.
  final bool sequential;

  /// Zwykle `RcAvatar` o boku `RcMetrics.messageAvatar`.
  final Widget? avatar;

  /// Autor wyświetlany pogrubiony (nazwisko, alias albo login).
  final String? name;

  /// Login obok nazwy, np. „@anna”; `null`, gdy nazwa już nim jest.
  final String? username;

  /// Role autora (np. „Owner”) jako `RcRoleTag`.
  final List<String> roles;

  /// Sformatowana godzina.
  final String? time;

  /// Pełna data i godzina w podpowiedzi.
  final String? timeTooltip;

  /// Wiadomość edytowana: ikona z tym tekstem w podpowiedzi
  /// (np. „Edytowano wczoraj o 14:05”).
  final String? editedLabel;

  /// Wiadomość przypięta: ikona z podpowiedzią.
  final String? pinnedLabel;

  /// Wiadomość oznaczona gwiazdką: ikona z podpowiedzią.
  final String? starredLabel;

  /// Wiadomość jest tylko na urządzeniu (serwer już jej nie ma): ikona archiwum
  /// z podpowiedzią.
  final String? archivedLabel;

  /// Wiadomość zaszyfrowana end-to-end: klucz z podpowiedzią (pierwszy ze znaczników,
  /// jak w oryginale).
  final String? encryptedLabel;

  /// Wyróżnienie (np. po przejściu do wiadomości z wyszukiwania).
  final bool highlighted;

  /// Wiadomość jest właśnie edytowana w polu wiadomości.
  final bool editing;

  /// Czeka na wysłanie: treść półprzezroczysta.
  final bool pending;

  /// Czeka w kolejce na sieć: ikona zegara z tym tekstem pod treścią (np. „Czeka na
  /// sieć”). Zwykle razem z [pending].
  final String? waitingLabel;

  /// Wysyłka się nie udała.
  final RcMessageFailure? failure;

  /// Miejsca pod treścią, w kolejności oryginału.
  final Widget? attachments;
  final Widget? linkPreview;
  final Widget? reactions;
  final Widget? thread;

  /// Szybkie akcje paska i czytnika ekranu.
  final List<RcMessageAction> actions;

  /// Nazwa menu (przycisk ⋮ i akcja czytnika), np. „Więcej”.
  final String? menuLabel;
  final RcMessageMenuCallback? onMenu;

  /// Menu tej wiadomości jest otwarte: pasek zostaje widoczny.
  final bool menuOpen;

  /// Węzeł fokusu kafelka (np. do przechodzenia strzałkami po liście).
  final FocusNode? focusNode;

  /// Kliknięcie awatara albo nazwy autora (karta użytkownika); czytnik ekranu dostaje
  /// akcję [authorLabel].
  final VoidCallback? onAuthor;
  final String? authorLabel;

  @override
  State<RcMessageTile> createState() => _RcMessageTileState();
}

class _RcMessageTileState extends State<RcMessageTile> {
  final _toolbar = OverlayPortalController(debugLabel: 'RcMessageTile');
  FocusNode? _ownNode;
  bool _hovered = false;
  bool _toolbarHovered = false;
  bool _listeningHighlight = false;

  /// Fokus klawiatury na kafelku albo w jego wnętrzu.
  bool _focusWithin = false;

  /// Fokus klawiatury na samym kafelku.
  bool _focusSelf = false;

  /// Fokus na samym kafelku z dowolnego źródła (też czytnik ekranu).
  bool _primaryFocus = false;

  FocusNode get _node =>
      widget.focusNode ?? (_ownNode ??= FocusNode(debugLabel: 'RcMessageTile'));

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(RcMessageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownNode)?.removeListener(_onFocus);
      _node.addListener(_onFocus);
      _onFocus();
    }
    _syncToolbar();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncToolbar();
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    if (_listeningHighlight) {
      FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    }
    _ownNode?.dispose();
    super.dispose();
  }

  void _onHighlightMode(FocusHighlightMode _) => _onFocus();

  void _onFocus() {
    final node = _node;
    // Tryb podświetlenia śledzimy tylko, gdy fokus jest w środku: tanio
    // przy długiej liście.
    if (node.hasFocus != _listeningHighlight) {
      _listeningHighlight = node.hasFocus;
      if (_listeningHighlight) {
        FocusManager.instance.addHighlightModeListener(_onHighlightMode);
      } else {
        FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
      }
    }
    final keyboard =
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final primary = node.hasPrimaryFocus;
    final within = node.hasFocus && keyboard;
    final self = primary && keyboard;
    if (within != _focusWithin ||
        self != _focusSelf ||
        primary != _primaryFocus) {
      setState(() {
        _focusWithin = within;
        _focusSelf = self;
        _primaryFocus = primary;
      });
    }
    _syncToolbar();
  }

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
    _syncToolbar();
  }

  void _setToolbarHovered(bool value) {
    if (_toolbarHovered == value) return;
    setState(() => _toolbarHovered = value);
    _syncToolbar();
  }

  bool get _hasToolbar => widget.actions.isNotEmpty || widget.onMenu != null;

  bool get _active =>
      _hovered || _toolbarHovered || _focusWithin || widget.menuOpen;

  bool _syncScheduled = false;

  void _syncToolbar() {
    if (!mounted) return;
    // Pasek nie może zmienić widoczności w trakcie budowania (zmiana
    // parametrów albo motywu): wtedy po klatce.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (!_syncScheduled) {
        _syncScheduled = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _syncScheduled = false;
          _syncToolbar();
        });
      }
      return;
    }
    final show = _hasToolbar && _active && !RcMetrics.of(context).isTouch;
    if (show == _toolbar.isShowing) return;
    show ? _toolbar.show() : _toolbar.hide();
  }

  Rect _tileRect() {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _menuAt(Offset position, PointerDeviceKind? kind) =>
      widget.onMenu?.call(Rect.fromLTWH(position.dx, position.dy, 0, 0), kind);

  void _menuForTile() => widget.onMenu?.call(_tileRect(), null);

  void _onPointerDown(PointerDownEvent event) {
    if (widget.onMenu != null &&
        event.kind == PointerDeviceKind.mouse &&
        event.buttons & kSecondaryMouseButton != 0) {
      // Na web: link i pole tekstowe zostają z menu przeglądarki, gdzie indziej tylko
      // menu wiadomości (NAP-34).
      if (RcBrowserContextMenu.hasNativeMenuAt(event.position, event.viewId)) {
        return;
      }
      RcBrowserContextMenu.suppressFor(event);
      _menuAt(event.position, event.kind);
    }
  }

  void _onLongPress(LongPressStartDetails details) {
    if (widget.onMenu == null) return;
    Feedback.forLongPress(context);
    _menuAt(details.globalPosition, PointerDeviceKind.touch);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || widget.onMenu == null) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final shiftF10 =
        key == LogicalKeyboardKey.f10 &&
        HardwareKeyboard.instance.isShiftPressed;
    if (key != LogicalKeyboardKey.contextMenu && !shiftF10) {
      return KeyEventResult.ignored;
    }
    _menuForTile();
    return KeyEventResult.handled;
  }

  Widget? _authorTap(Widget? child) {
    final onAuthor = widget.onAuthor;
    if (child == null || onAuthor == null) return child;
    return _AuthorTap(onTap: onAuthor, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = messageTypography(RcTypography.of(context), m);
    final w = widget;
    final surface = w.editing
        ? c.statusBackgroundWarning2
        : w.highlighted
        ? c.surfaceNeutral
        : _active
        ? c.surfaceHover
        : null;
    final indicators = _indicators(c, m);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!w.sequential)
          ExcludeSemantics(
            child: _Header(
              onName: w.onAuthor,
              name: w.name!,
              username: w.username,
              roles: w.roles,
              time: w.time,
              timeTooltip: w.timeTooltip,
              // Godzina na tle wiersza ma fontDefault: fontSecondaryInfo
              // ma na surfaceHover za mały kontrast (§4.3).
              timeColor: surface == null
                  ? c.fontSecondaryInfo
                  : RcComponentColors.of(context).messageTimeHover,
              indicators: indicators,
              typography: t,
            ),
          ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: m.spacing(2)),
          // Opacity 1 nie tworzy warstwy; drzewo zostaje to samo, więc po
          // wysłaniu treść się nie przebudowuje.
          child: Opacity(
            opacity: w.pending ? m.messagePendingOpacity : 1,
            child: w.body,
          ),
        ),
        for (final slot in [
          w.attachments,
          w.linkPreview,
          if (w.waitingLabel case final label?) _WaitingRow(label: label),
          if (w.failure case final f?) _FailureRow(failure: f),
          w.reactions,
          w.thread,
        ])
          if (slot != null)
            Padding(
              padding: EdgeInsets.only(top: m.spacing(4)),
              child: slot,
            ),
      ],
    );

    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle s) => scaler.scale(s.fontSize!) * s.height!;
    final bodyLine = line(t.p2);
    final Widget left;
    if (w.sequential) {
      left = indicators.isEmpty
          ? const SizedBox.shrink()
          : ExcludeSemantics(
              child: Padding(
                padding: EdgeInsets.only(top: m.spacing(2)),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: bodyLine),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    heightFactor: 1,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: m.spacing(4),
                      runSpacing: m.spacing(4),
                      children: indicators,
                    ),
                  ),
                ),
              ),
            );
    } else {
      // Awatar na środku nagłówka i pierwszej linii treści (2 px niżej).
      final header = math.max(m.messageHeaderHeight, line(_nameStyle(t, m)));
      final top = math.max(0.0, (header + bodyLine - m.messageAvatar) / 2);
      left = ExcludeSemantics(
        child: Padding(
          padding: EdgeInsets.only(top: top),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: _authorTap(w.avatar),
          ),
        ),
      );
    }

    Widget tile = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: w.sequential
            ? m.messageSequentialMinHeight
            : m.messageMinHeight,
      ),
      child: Padding(
        padding: m.messagePadding,
        // Styl bazowy zastępuje otoczenie (np. podkreślenie poza Material).
        child: DefaultTextStyle(
          style: t.p2.copyWith(color: c.fontDefault),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: m.messageAvatar, child: left),
              SizedBox(width: m.messageAvatarGap),
              Expanded(child: MessageTileScope(child: content)),
            ],
          ),
        ),
      ),
    );
    final radius = BorderRadius.circular(m.radiusSmall);
    tile = DecoratedBox(
      decoration: BoxDecoration(color: surface, borderRadius: radius),
      child: DecoratedBox(
        // Pierścień w środku wiersza, jak `focus-ring` elementu listy fuselage.
        decoration: _focusSelf
            ? BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: c.strokeHighlight,
                  width: m.focusRingWidth,
                ),
              )
            : const BoxDecoration(),
        position: DecorationPosition.foreground,
        child: tile,
      ),
    );

    final menu = w.onMenu;
    tile = MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: Listener(
        onPointerDown: menu == null ? null : _onPointerDown,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          // Tylko dotyk: przytrzymanie myszy zaczyna zaznaczanie tekstu.
          supportedDevices: const {
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
            PointerDeviceKind.invertedStylus,
          },
          onLongPressStart: menu == null ? null : _onLongPress,
          child: tile,
        ),
      ),
    );

    tile = Semantics(
      container: true,
      explicitChildNodes: true,
      label: w.semanticLabel,
      focusable: true,
      focused: _primaryFocus,
      onFocus: _node.requestFocus,
      onLongPress: menu == null ? null : _menuForTile,
      customSemanticsActions: {
        for (final a in w.actions)
          CustomSemanticsAction(label: a.label): a.onPressed,
        if (menu != null)
          CustomSemanticsAction(label: w.menuLabel!): _menuForTile,
        if ((w.authorLabel, w.onAuthor) case (final label?, final onAuthor?))
          CustomSemanticsAction(label: label): onAuthor,
      },
      child: tile,
    );

    // Pasek pod węzłem fokusu kafelka, żeby fokus w pasku był „w kafelku”.
    // Kolejność Tab jak w drzewie: kafelek, treść, a pasek na końcu.
    return FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: Focus(
        focusNode: _node,
        includeSemantics: false,
        onKeyEvent: _onKey,
        child: OverlayPortal.overlayChildLayoutBuilder(
          controller: _toolbar,
          overlayChildBuilder: _buildToolbar,
          child: tile,
        ),
      ),
    );
  }

  /// Pasek 24 nad górną krawędzią wiersza i 20 od jego końca
  /// (`MessageToolbar.styles.scss`).
  Widget _buildToolbar(BuildContext context, OverlayChildLayoutInfo info) {
    final m = RcMetrics.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final transform = info.childPaintTransform;
    final start = MatrixUtils.transformPoint(transform, Offset.zero);
    final end = MatrixUtils.transformPoint(
      transform,
      Offset(info.childSize.width, 0),
    );
    final inset = m.spacing(20);
    // rc-kierunek-ok: współrzędne nakładki; strona wybrana wprost z kierunku
    return Positioned(
      top: start.dy - m.spacing(24),
      left: rtl ? start.dx + inset : null,
      right: rtl ? null : info.overlaySize.width - end.dx + inset,
      child: MouseRegion(
        onEnter: (_) => _setToolbarHovered(true),
        onExit: (_) => _setToolbarHovered(false),
        child: RcMessageHoverToolbar(
          actions: widget.actions,
          menuLabel: widget.menuLabel,
          onMenu: widget.onMenu == null
              ? null
              : (rect) => widget.onMenu!(rect, null),
          menuOpen: widget.menuOpen,
        ),
      ),
    );
  }

  List<Widget> _indicators(RcColors c, RcMetrics m) => [
    for (final (label, icon) in [
      (widget.encryptedLabel, RcIcons.key),
      (widget.editedLabel, RcIcons.edit),
      (widget.pinnedLabel, RcIcons.pin),
      (widget.starredLabel, RcIcons.starFilled),
      (widget.archivedLabel, RcIcons.archive),
    ])
      if (label != null)
        RcTooltip(
          message: label,
          child: Icon(icon, size: m.iconSizeSmall, color: c.fontSecondaryInfo),
        ),
  ];
}

TextStyle _nameStyle(RcTypography t, RcMetrics m) =>
    m.isTouch ? t.messageNameTouch : t.p2b;

TextStyle _timeStyle(RcTypography t, RcMetrics m) =>
    m.isTouch ? t.messageTimeTouch : t.c1;

/// Nagłówek: nazwa, login, role, godzina i znaczniki; przy braku miejsca
/// elementy przechodzą do kolejnej linii zamiast wychodzić poza wiersz.
class _Header extends StatelessWidget {
  const _Header({
    required this.onName,
    required this.name,
    required this.username,
    required this.roles,
    required this.time,
    required this.timeTooltip,
    required this.timeColor,
    required this.indicators,
    required this.typography,
  });

  final VoidCallback? onName;
  final String name;
  final String? username;
  final List<String> roles;
  final String? time;
  final String? timeTooltip;
  final Color timeColor;
  final List<Widget> indicators;
  final RcTypography typography;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = typography;
    Widget text(String s, TextStyle style) =>
        Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    final timeText = time;
    // Nazwa i login jako wstawki (jak `<bdi>`): „@anna” nie staje się „anna@”
    // w układzie od prawej do lewej.
    final direction = Directionality.of(context);
    final shownName = rcBidiIsolate(name, direction);
    final tooltip = timeTooltip;
    return Container(
      constraints: BoxConstraints(minHeight: m.messageHeaderHeight),
      alignment: AlignmentDirectional.centerStart,
      child: Wrap(
        spacing: m.spacing(4),
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          switch (onName) {
            // Nazwa jest przyciskiem także dla klawiatury, jak w oryginale
            // (`useButtonPattern`); czytnik ekranu ma akcję kafelka.
            final onName? => RcTapTarget(
              onTap: onName,
              expandHitArea: false,
              builder: (context, state) => DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(m.radiusSmall),
                  border: state.focused
                      ? Border.all(
                          color: c.strokeHighlight,
                          width: m.borderDefault,
                        )
                      : null,
                ),
                child: text(
                  shownName,
                  _nameStyle(t, m).copyWith(
                    color: c.fontTitlesLabels,
                    decoration: state.hovered ? TextDecoration.underline : null,
                  ),
                ),
              ),
            ),
            null => text(
              shownName,
              _nameStyle(t, m).copyWith(color: c.fontTitlesLabels),
            ),
          },
          if (username case final u?)
            text(
              rcBidiIsolate(u, direction),
              t.p2.copyWith(color: c.fontDefault),
            ),
          for (final r in roles) RcRoleTag(label: r),
          if (timeText != null)
            if (tooltip != null)
              RcTooltip(
                message: tooltip,
                child: text(
                  timeText,
                  _timeStyle(t, m).copyWith(color: timeColor),
                ),
              )
            else
              text(timeText, _timeStyle(t, m).copyWith(color: timeColor)),
          ...indicators,
        ],
      ),
    );
  }
}

/// Awatar autora, który otwiera kartę użytkownika myszą i dotykiem (klawiatura ma
/// nazwę, czytnik ekranu akcję kafelka).
class _AuthorTap extends StatelessWidget {
  const _AuthorTap({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(onTap: onTap, child: child),
  );
}

/// Wiadomość czekająca w kolejce na sieć.
class _WaitingRow extends StatelessWidget {
  const _WaitingRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(RcIcons.clock, size: m.iconSizeSmall, color: c.fontSecondaryInfo),
        SizedBox(width: m.spacing(4)),
        Flexible(
          child: Text(label, style: t.c1.copyWith(color: c.fontSecondaryInfo)),
        ),
      ],
    );
  }
}

/// Komunikat nieudanej wysyłki z przyciskami ponowienia i usunięcia.
class _FailureRow extends StatelessWidget {
  const _FailureRow({required this.failure});

  final RcMessageFailure failure;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Wrap(
      spacing: m.spacing(8),
      runSpacing: m.spacing(4),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(RcIcons.warning, size: m.iconSizeSmall, color: c.fontDanger),
            SizedBox(width: m.spacing(4)),
            Flexible(
              child: Text(
                failure.label,
                style: t.c1.copyWith(color: c.fontDanger),
              ),
            ),
          ],
        ),
        RcButton(
          onPressed: failure.onRetry,
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.small,
          child: Text(failure.retryLabel),
        ),
        RcButton(
          onPressed: failure.onDelete,
          variant: RcButtonVariant.secondaryDanger,
          size: RcButtonSize.small,
          child: Text(failure.deleteLabel),
        ),
      ],
    );
  }
}

/// Wiadomość systemowa (`MessageSystem`): awatar 18, zdanie i godzina.
///
/// [text] to gotowe zdanie z autorem (np. „anna dołącza do kanału”).
/// Bez tła hover i bez menu, jak w oryginale.
class RcSystemMessageTile extends StatelessWidget {
  const RcSystemMessageTile({
    required this.text,
    this.semanticLabel,
    this.avatar,
    this.time,
    this.timeTooltip,
    this.archivedLabel,
    this.highlighted = false,
    this.focusNode,
    super.key,
  });

  final String text;

  /// Opis dla czytnika ekranu; domyślnie [text] z godziną.
  final String? semanticLabel;

  /// Zwykle `RcAvatar` o boku `RcMetrics.systemMessageAvatar`.
  final Widget? avatar;
  final String? time;
  final String? timeTooltip;

  /// Znak wiadomości zachowanej tylko na urządzeniu (jak [RcMessageTile.archivedLabel]):
  /// ikona z podpowiedzią po godzinie.
  final String? archivedLabel;

  /// Wyróżnienie, np. po przejściu do wiadomości.
  final bool highlighted;

  /// Węzeł fokusu (np. do przechodzenia strzałkami po liście); bez niego wiersz nie
  /// przyjmuje fokusu.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final node = focusNode;
    if (node == null) return _build(context, focused: false);
    return Focus(
      focusNode: node,
      includeSemantics: false,
      child: Builder(
        builder: (context) => _build(
          context,
          // Pierścień tylko przy klawiaturze, jak w kafelku wiadomości.
          focused:
              Focus.of(context).hasPrimaryFocus &&
              FocusManager.instance.highlightMode ==
                  FocusHighlightMode.traditional,
          node: node,
        ),
      ),
    );
  }

  Widget _build(
    BuildContext context, {
    required bool focused,
    FocusNode? node,
  }) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = messageTypography(RcTypography.of(context), m);
    final body = t.p2.copyWith(color: c.fontDefault);
    final timeText = time;
    final tooltip = timeTooltip;
    Widget? timeWidget;
    if (timeText != null) {
      timeWidget = Text(
        timeText,
        style: _timeStyle(t, m).copyWith(color: c.fontSecondaryInfo),
      );
      if (tooltip != null) {
        timeWidget = RcTooltip(message: tooltip, child: timeWidget);
      }
    }
    final radius = BorderRadius.circular(m.radiusSmall);
    return Semantics(
      container: true,
      label: semanticLabel ?? [text, ?timeText, ?archivedLabel].join(', '),
      excludeSemantics: true,
      focusable: node != null,
      focused: node?.hasPrimaryFocus,
      onFocus: node?.requestFocus,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: focused
            ? BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: c.strokeHighlight,
                  width: m.focusRingWidth,
                ),
              )
            : const BoxDecoration(),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: highlighted ? c.surfaceNeutral : null,
            borderRadius: radius,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: m.spacing(8),
              horizontal: m.messagePadding.left,
            ),
            child: DefaultTextStyle(
              style: body,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Awatar na wysokości pierwszej linii, także przy długim
                  // tekście.
                  SizedBox(
                    width: m.messageAvatar,
                    height:
                        MediaQuery.textScalerOf(context).scale(body.fontSize!) *
                        body.height!,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: avatar,
                    ),
                  ),
                  SizedBox(width: m.messageAvatarGap),
                  Expanded(
                    child: Wrap(
                      spacing: m.spacing(4),
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(text, style: body),
                        // Godzina i znak archiwum przechodzą do nowej linii razem.
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: m.spacing(4),
                          children: [
                            ?timeWidget,
                            if (archivedLabel case final label?)
                              RcTooltip(
                                message: label,
                                child: Icon(
                                  RcIcons.archive,
                                  size: m.iconSizeSmall,
                                  color: c.fontSecondaryInfo,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
