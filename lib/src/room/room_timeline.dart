import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app_lock/app_lock_gate.dart';
import 'package:flutchat/src/commands/commands_cubit.dart';
import 'package:flutchat/src/message_lists/jump_cubit.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/message_actions.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/message_texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/room/timeline_keyboard.dart';
import 'package:flutchat/src/room/timeline_tiles.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Odstęp, w którym nowe wiadomości zbierają się w jedno ogłoszenie czytnika ekranu.
const _announceDelay = Duration(seconds: 1);

/// Oś rozmowy: [RoomState.items] od najnowszej, przewijana od dołu.
///
/// Lista ma dwie części wokół kotwicy: starsze (z kotwicą) rosną w górę od środka widoku,
/// a nowe, które przyszły, gdy użytkownik czytał wyżej, rosną w dół pod nią. Dzięki temu
/// ani doczytanie historii, ani nowa wiadomość nie przesuwają tego, co widać. Na dole osi
/// kotwica idzie za najnowszą wiadomością, więc dół zostaje na miejscu.
///
/// Oś zgłasza cubitowi widoczność (trasa na wierzchu, aktywna aplikacja, dół osi), doczytuje
/// starsze przy górze i ogłasza czytnikowi ekranu nowe cudze wiadomości, najwyżej raz na
/// [_announceDelay].
///
/// Przejście do wiadomości ([JumpCubit]) stawia kotwicę na celu i przewija go na środek.
/// Cel spoza pobranej historii pokazuje okno wokół niego zamiast osi: rośnie w obie strony,
/// a „Przejdź do najnowszych” wraca do osi.
class RoomTimeline extends StatefulWidget {
  const RoomTimeline({this.commands, super.key});

  /// Komendy pola pokoju: ich wiadomości widoczne tylko dla mnie stoją na osi.
  final CommandsCubit? commands;

  @override
  State<RoomTimeline> createState() => _RoomTimelineState();
}

class _RoomTimelineState extends State<RoomTimeline> {
  /// Rośnie przy przestawieniu kotwicy w inne miejsce osi (skok do wiadomości, na dół, okno
  /// historii): obie listy powstają wtedy od nowa. Inaczej zachowałyby położenia kafelków
  /// sprzed przestawienia i szybkie przewijanie zatrzymywało się na starych granicach.
  int _generation = 0;

  late final RoomCubit _room = context.read<RoomCubit>();
  late final JumpCubit _jump = context.read<JumpCubit>();

  /// Pokazujemy okno skoku zamiast osi pokoju.
  bool _inWindow = false;

  /// Ostatni obsłużony skok ([JumpState.serial]).
  int _jumpSerial = 0;

  /// Cel skoku, którego oś jeszcze nie ma (np. przed wczytaniem pokoju).
  String? _pendingCenter;

  /// Najnowsza wiadomość osi w chwili skoku: nowsze od celu nie są „nowymi wiadomościami”.
  String? _newestAtJump;
  final _scroll = ScrollController();
  late final AppLifecycleListener _lifecycle;

  List<TimelineItem> _items = const [];

  /// Oś z cubitu pokoju, bez wiadomości widocznych tylko dla mnie.
  List<TimelineItem> _roomItems = const [];
  int _ephemeralCount = 0;
  Map<String, int> _indexes = const {};

  /// Najnowszy element starszej części listy.
  String? _anchor;

  // Te same obiekty widżetów dla niezmienionych elementów: kafelek przebudowuje się tylko
  // po zmianie swojej wiadomości.
  final _entries = <String, (TimelineItem, Widget)>{};

  /// Lista zmieniła się w trakcie doczytywania starszych.
  bool _grewWhileLoading = false;

  /// Okno skoku dostało wiadomości przed końcem doczytywania strony: sprawdzenie krawędzi
  /// trafiło wtedy na trwające doczytywanie, więc po nim trzeba je powtórzyć (kółko przy
  /// krawędzi nie przewija, więc samo by go nie wywołało).
  bool _windowGrew = false;

  bool _atBottom = true;
  bool _onTop = true;
  bool _appActive = true;
  String? _menuId;

  final _toAnnounce = <Message>[];
  Timer? _announceTimer;

  late final _keyboard = TimelineKeyboard(onMove: _move);

  /// Przystanek Tab osi: przekazuje fokus na zapamiętaną albo najnowszą widoczną wiadomość.
  final _entryNode = FocusNode(debugLabel: 'Oś rozmowy');

  /// Przodek węzłów kafelków: czy fokus był na wiadomości.
  final _area = FocusNode(
    debugLabel: 'Wiadomości osi',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// Ostatni fokus poza przystankiem osi: Shift+Tab z wiadomości przechodzi przez przystanek
  /// dalej wstecz, a nie z powrotem na wiadomość.
  FocusNode? _lastFocus;
  final _listKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appActive = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _appActive = state == AppLifecycleState.resumed;
        _reportVisibility();
      },
    );
    FocusManager.instance.addListener(_onPrimaryFocus);
    _roomItems = _room.state.items;
    _ephemeralCount = widget.commands?.state.ephemeral.length ?? 0;
    _setItems(_merged());
    _anchor = _items.firstOrNull?.key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reportVisibility();
      // Skok mógł dojść, zanim oś powstała (pokój jeszcze się wczytywał).
      _onJump(_jump.state);
      _checkPosition();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (onTop != _onTop) {
      _onTop = onTop;
      _reportVisibility();
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onPrimaryFocus);
    _entryNode.dispose();
    _area.dispose();
    _announceTimer?.cancel();
    _lifecycle.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onPrimaryFocus() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus != _entryNode) _lastFocus = focus;
  }

  void _onEntryFocus(bool focused) {
    if (!focused) return;
    final last = _lastFocus;
    if (last != null && last.ancestors.contains(_area)) {
      _entryNode.previousFocus();
      return;
    }
    final target = _entryTarget();
    if (target != null) _focusItem(target);
  }

  /// Ostatnia wiadomość z fokusem, gdy jest na ekranie, inaczej najnowsza widoczna.
  String? _entryTarget() {
    final current = _keyboard.current;
    if (current != null && _onScreen(current)) return current;
    for (final item in _items) {
      if (_isMessage(item) && _onScreen(item.key)) return item.key;
    }
    return _items.where(_isMessage).firstOrNull?.key;
  }

  static bool _isMessage(TimelineItem item) =>
      item is MessageItem || item is SystemMessageItem || item is EphemeralItem;

  bool _onScreen(String id) {
    final box = _keyboard.nodeOf(id)?.context?.findRenderObject();
    final view = _listKey.currentContext?.findRenderObject();
    if (box is! RenderBox || view is! RenderBox || !box.attached) return false;
    Rect global(RenderBox b) =>
        MatrixUtils.transformRect(b.getTransformTo(null), Offset.zero & b.size);
    return global(box).overlaps(global(view));
  }

  void _move(String from, TimelineMove move) {
    final ids = [
      for (final item in _items)
        if (_isMessage(item)) item.key,
    ];
    final i = ids.indexOf(from);
    if (i < 0) return;
    final target = switch (move) {
      TimelineMove.older => i + 1 < ids.length ? ids[i + 1] : null,
      TimelineMove.newer => i > 0 ? ids[i - 1] : null,
      TimelineMove.oldest => ids.last,
      TimelineMove.newest => ids.first,
    };
    if (target != null && target != from) _focusItem(target);
  }

  /// Fokus na wiadomości [id], przewiniętej do widoku; kafelek spoza listy powstaje po
  /// przestawieniu kotwicy i dostaje fokus, gdy się zbuduje.
  void _focusItem(String id) {
    _keyboard.current = id;
    final context = _keyboard.nodeOf(id)?.context;
    if (context != null) {
      _keyboard.nodeOf(id)!.requestFocus();
      // Cała wiadomość w widoku, a za wysoka od góry.
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
      return;
    }
    _keyboard.pending = id;
    if (id == _items.firstOrNull?.key && !_inWindow) {
      _jumpToRecent();
    } else {
      _centerOn(id);
    }
  }

  List<TimelineItem> _merged() =>
      withEphemeral(_roomItems, widget.commands?.state.ephemeral ?? const []);

  void _reportVisibility() => _room.setVisibility(
    onTop: _onTop,
    appActive: _appActive,
    atBottom: _atBottom,
  );

  void _setItems(List<TimelineItem> items) {
    _items = items;
    _indexes = {for (final (i, item) in items.indexed) item.key: i};
    _entries.removeWhere((key, _) => !_indexes.containsKey(key));
  }

  String get _myId => _room.state.rules.me.id;

  void _onRoom(RoomState state) {
    if (state.items != _roomItems) {
      final previous = _roomItems;
      _roomItems = state.items;
      if (_inWindow) {
        // Własna wiadomość wysłana z okna skoku: wraca na dół osi, inaczej nie byłoby jej widać.
        if (_sentByMe(previous, state.items)) unawaited(_jump.leave());
        return;
      }
      if (state.history == HistoryStatus.loading) _grewWhileLoading = true;
      _onItems(_merged());
    }
    // Strona mogła dodać mało widocznych wiadomości: góra osi nadal widoczna, a
    // sprawdzenie po zmianie listy trafiło jeszcze na trwające doczytywanie.
    if (state.history == HistoryStatus.idle && _grewWhileLoading) {
      _grewWhileLoading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkPosition());
    }
  }

  /// Na dole osi przybyła moja wiadomość w drodze na serwer.
  bool _sentByMe(List<TimelineItem> previous, List<TimelineItem> items) {
    final known = {for (final item in previous) item.key};
    return items
        .takeWhile((item) => !known.contains(item.key))
        .whereType<MessageItem>()
        .any((item) => _isOwnUnsent(item.message));
  }

  bool _isOwnUnsent(Message m) =>
      m.author.id == _myId &&
      (m.delivery == DeliveryStatus.pending ||
          m.delivery == DeliveryStatus.waiting);

  void _onEphemeral(CommandsState state) {
    final added = state.ephemeral.length > _ephemeralCount;
    _ephemeralCount = state.ephemeral.length;
    if (!_inWindow) {
      _onItems(_merged());
    } else if (added) {
      // Odpowiedź komendy uruchomionej z okna skoku: jak własna wiadomość.
      unawaited(_jump.leave());
    }
  }

  void _onItems(List<TimelineItem> items) {
    if (_inWindow) {
      // Okno nie ma „dołu” z nowymi wiadomościami: kotwica zostaje, nic się nie ogłasza.
      final previous = _items;
      final oldAnchor = _anchor;
      setState(() {
        _setItems(items);
        if (!_indexes.containsKey(oldAnchor)) {
          _anchor = _nextKnown(previous, oldAnchor) ?? items.firstOrNull?.key;
          _generation++;
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkPosition());
      return;
    }
    final previous = _items;
    final newestBefore = previous.firstOrNull?.key;
    final fresh = <Message>[];
    var known = false;
    for (final item in items) {
      if (item.key == newestBefore) {
        known = true;
        break;
      }
      // Odpowiedź komendy (widoczna tylko dla mnie) też: często to jedyny ślad, że się nie udała.
      if (item
          case MessageItem(:final message) || EphemeralItem(:final message)) {
        fresh.add(message);
      }
    }
    // Bez znanego punktu odniesienia (pierwsze dane, usunięta najnowsza) nic nie jest nowe.
    if (!known) fresh.clear();
    final ownSent = fresh.any(_isOwnUnsent);
    final follow = _atBottom || ownSent || _anchor == null;
    final oldAnchor = _anchor;
    setState(() {
      _setItems(items);
      if (follow) {
        _anchor = items.firstOrNull?.key;
        _newestAtJump = null;
      } else if (!_indexes.containsKey(oldAnchor)) {
        _anchor = _nextKnown(previous, oldAnchor) ?? items.firstOrNull?.key;
        _generation++;
      }
    });
    if (follow) _jumpToEnd();
    _queueAnnouncement(fresh);
    if (_pendingCenter case final key? when _indexes.containsKey(key)) {
      _centerOn(key);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPosition());
  }

  /// Pierwszy starszy od [key] element poprzedniej listy, który nadal jest na osi.
  String? _nextKnown(List<TimelineItem> previous, String? key) {
    final start = previous.indexWhere((item) => item.key == key);
    if (start < 0) return null;
    for (final item in previous.skip(start + 1)) {
      if (_indexes.containsKey(item.key)) return item.key;
    }
    return null;
  }

  void _jumpToEnd() {
    if (_scroll.hasClients && _scroll.position.pixels != 0) _scroll.jumpTo(0);
  }

  void _jumpToRecent() {
    if (_jump.state.status != JumpStatus.idle) {
      // Koniec skoku: listener wróci do osi od najnowszej.
      unawaited(_jump.leave());
      return;
    }
    setState(() {
      _anchor = _items.firstOrNull?.key;
      _generation++;
    });
    _jumpToEnd();
    // Granice przewijania zmieniają się dopiero w układzie po skoku.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPosition());
  }

  void _onJump(JumpState jump) {
    final window = jump.status == JumpStatus.inWindow;
    final fresh = jump.serial != _jumpSerial;
    final arrived =
        jump.status == JumpStatus.inRoom ||
        window ||
        jump.status == JumpStatus.idle;
    if (fresh && arrived) _jumpSerial = jump.serial;
    if (window != _inWindow) {
      _inWindow = window;
      _generation++;
      // Okno połączone z osią: nowe są dopiero wiadomości nowsze od dzisiejszej osi.
      if (!window) _newestAtJump = _roomItems.firstOrNull?.key;
      _onItems(window ? jump.items : _merged());
    } else if (window && jump.items != _items) {
      if (jump.loadingOlder || jump.loadingNewer) _windowGrew = true;
      _onItems(jump.items);
    } else if (window &&
        _windowGrew &&
        !jump.loadingOlder &&
        !jump.loadingNewer) {
      _windowGrew = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkPosition());
    }
    if (!fresh || !arrived) return;
    _pendingCenter = null;
    if (jump.status == JumpStatus.idle) {
      setState(() {
        _anchor = _items.firstOrNull?.key;
        _generation++;
      });
      _jumpToEnd();
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkPosition());
    } else if (jump.target case final target?) {
      _centerOn(target);
    }
  }

  /// Cel na środku widoku: kotwica na nim, potem przesunięcie o pół ekranu w stronę
  /// nowszych (w granicach listy).
  void _centerOn(String key) {
    if (!_indexes.containsKey(key)) {
      _pendingCenter = key;
      return;
    }
    _pendingCenter = null;
    setState(() {
      _anchor = key;
      _generation++;
      // Bez wiadomości widocznych tylko dla mnie: zamknięta zniknęłaby razem z tą granicą.
      _newestAtJump = (_inWindow ? _items : _roomItems).firstOrNull?.key;
    });
    void center({required bool again}) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      if (!position.hasContentDimensions) return;
      _scroll.jumpTo(
        (-position.viewportDimension / 2).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      // Zasięg nowszych jest szacowany, dopóki ich kafelki nie są ułożone.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => again ? center(again: false) : _checkPosition(),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => center(again: true));
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth == 0) _checkPositionSoon();
    return false;
  }

  /// Zasięg dołożony w układzie (szacunek nieułożonych kafelków okazał się za duży, doszły
  /// nowsze) zmienia granice bez przewinięcia: bez tego przycisk „Przejdź do najnowszych”
  /// zostaje na samym dole (NAP-35).
  bool _onMetrics(ScrollMetricsNotification notification) {
    if (notification.depth == 0) _checkPositionSoon();
    return false;
  }

  /// Powiadomienie w trakcie układu (powrót w granice po zmianie zasięgu): `setState`
  /// dopiero po klatce.
  void _checkPositionSoon() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkPosition());
    } else {
      _checkPosition();
    }
  }

  /// Dół osi i doczytanie starszych, gdy do góry zostało mniej niż jeden ekran.
  void _checkPosition() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (!position.hasContentDimensions) return;
    final slack = RcMetrics.of(context).messageSequentialMinHeight;
    final atBottom =
        !_inWindow && position.pixels <= position.minScrollExtent + slack;
    if (atBottom != _atBottom) {
      setState(() => _atBottom = atBottom);
      _reportVisibility();
    }
    final nearTop =
        position.maxScrollExtent - position.pixels <=
        position.viewportDimension;
    if (_inWindow) {
      if (nearTop) unawaited(_jump.loadOlder());
      if (position.pixels - position.minScrollExtent <=
          position.viewportDimension) {
        unawaited(_jump.loadNewer());
      }
    } else if (nearTop && _room.state.history == HistoryStatus.idle) {
      unawaited(_room.loadOlder());
    }
  }

  void _queueAnnouncement(List<Message> fresh) {
    final others = fresh.where((m) => m.author.id != _myId && !m.isSystem);
    if (others.isEmpty) return;
    _toAnnounce.addAll(others);
    _announceTimer ??= Timer(_announceDelay, _announce);
  }

  void _announce() {
    _announceTimer = null;
    if (!mounted || _toAnnounce.isEmpty) return;
    // Pod blokadą aplikacji (PRF-08) czytnik nie może przeczytać treści wiadomości.
    if (AppLockScope.hidesContent(context)) {
      _toAnnounce.clear();
      return;
    }
    final l10n = context.l10n;
    final scope = RoomScope.read(context);
    final text = _toAnnounce.length == 1
        ? messageSemanticsLabel(
            l10n,
            _toAnnounce.single,
            useRealName: scope.useRealName,
            toLocal: scope.toLocal,
            formats: scope.formats,
          )
        : l10n.roomNewMessagesCount(_toAnnounce.length);
    _toAnnounce.clear();
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        text,
        Directionality.of(context),
      ),
    );
  }

  Future<void> _openMenu(
    BuildContext tileContext,
    Message message,
    Rect anchor,
    PointerDeviceKind? pointerKind,
  ) async {
    setState(() => _menuId = message.id);
    try {
      await showMessageMenu(
        tileContext,
        RoomScope.of(tileContext),
        message,
        anchor: anchor,
        pointerKind: pointerKind,
      );
    } finally {
      if (mounted) setState(() => _menuId = null);
    }
  }

  Widget _entry(TimelineItem item) {
    final cached = _entries[item.key];
    if (cached != null && cached.$1 == item) return cached.$2;
    final entry = TimelineEntry(
      key: ValueKey(item.key),
      item: item,
      onMenu: _openMenu,
      onDismiss: widget.commands?.dismissEphemeral,
    );
    _entries[item.key] = (item, entry);
    return entry;
  }

  int? _indexOf(Key key) =>
      key is ValueKey<String> ? _indexes[key.value] : null;

  @override
  Widget build(BuildContext context) {
    final busy = context.select<RoomCubit, Set<String>>((c) => c.state.busy);
    final editingId = context.select<ComposerCubit, String?>(
      (c) => c.state.editing?.id,
    );
    final (highlighted, loadingNewer) = context
        .select<JumpCubit, (String?, bool)>(
          (c) => (c.state.highlighted, _inWindow && c.state.hasNewer),
        );
    final items = _items;
    final anchor = _indexes[_anchor] ?? 0;
    final unseen = _inWindow
        ? 0
        : items
              .take(math.min(anchor, _indexes[_newestAtJump] ?? anchor))
              .whereType<MessageItem>()
              .where((item) => item.message.author.id != _myId)
              .length;
    final centerKey = ValueKey(('oś-kotwica', _generation));
    final list = NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetrics,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: CustomScrollView(
          key: _listKey,
          controller: _scroll,
          reverse: true,
          center: centerKey,
          slivers: [
            // Przed kotwicą listy są ułożone od niej w dół: pierwszy jest na samym dole.
            if (loadingNewer) const SliverToBoxAdapter(child: _WindowEdge()),
            SliverList(
              key: ValueKey(('oś-nowsze', _generation)),
              delegate: SliverChildBuilderDelegate(
                (_, i) => _entry(items[anchor - 1 - i]),
                childCount: anchor,
                findChildIndexCallback: (key) => switch (_indexOf(key)) {
                  final i? when i < anchor => anchor - 1 - i,
                  _ => null,
                },
              ),
            ),
            SliverList(
              key: centerKey,
              delegate: SliverChildBuilderDelegate(
                (_, i) => _entry(items[anchor + i]),
                childCount: items.length - anchor,
                findChildIndexCallback: (key) => switch (_indexOf(key)) {
                  final i? when i >= anchor => i - anchor,
                  _ => null,
                },
              ),
            ),
            SliverToBoxAdapter(
              child: _inWindow
                  ? const _WindowHeader()
                  : _HistoryHeader(empty: items.isEmpty),
            ),
          ],
        ),
      ),
    );
    final timeline = MultiBlocListener(
      listeners: [
        BlocListener<JumpCubit, JumpState>(
          listener: (_, jump) => _onJump(jump),
        ),
        BlocListener<RoomCubit, RoomState>(
          listenWhen: (previous, current) =>
              previous.items != current.items ||
              previous.history != current.history,
          listener: (_, state) => _onRoom(state),
        ),
      ],
      child: TileStates(
        busy: busy,
        editingId: editingId,
        menuId: _menuId,
        highlightedId: highlighted,
        child: FocusTraversalGroup(
          // Kolejność Tab: przystanek osi, wiadomość z fokusem (pozostałe są poza
          // kolejnością) i „Przejdź do najnowszych”.
          policy: WidgetOrderTraversalPolicy(),
          child: Stack(
            children: [
              Focus(
                focusNode: _entryNode,
                skipTraversal: !items.any(_isMessage),
                includeSemantics: false,
                onFocusChange: _onEntryFocus,
                child: const SizedBox.shrink(),
              ),
              // Pasek akcji kafelka (i podpowiedzi) w nakładce osi: przycięty do
              // niej jak w oryginale, nie wchodzi na nagłówek ani pole.
              Positioned.fill(
                child: TimelineKeyboardScope(
                  keyboard: _keyboard,
                  child: Focus(
                    focusNode: _area,
                    includeSemantics: false,
                    child: Overlay.wrap(child: list),
                  ),
                ),
              ),
              if (!_atBottom || _inWindow)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: RcMetrics.of(context).spacing(8),
                  child: Center(
                    child: RcButton(
                      size: RcButtonSize.small,
                      onPressed: _jumpToRecent,
                      child: Text(
                        unseen > 0
                            ? context.l10n.roomNewMessagesCount(unseen)
                            : context.l10n.roomJumpToRecent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final commands = widget.commands;
    if (commands == null) return timeline;
    return BlocListener<CommandsCubit, CommandsState>(
      bloc: commands,
      listenWhen: (previous, current) =>
          previous.ephemeral != current.ephemeral,
      listener: (_, state) => _onEphemeral(state),
      child: timeline,
    );
  }
}

/// Góra osi: doczytywanie, błąd z ponowieniem albo początek rozmowy.
class _HistoryHeader extends StatelessWidget {
  const _HistoryHeader({required this.empty});

  /// Na osi nie ma żadnej wiadomości.
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final (history, failure) = context
        .select<RoomCubit, (HistoryStatus, Failure?)>(
          (cubit) => (cubit.state.history, cubit.state.historyFailure),
        );
    final note = t.p2.copyWith(color: c.fontSecondaryInfo);
    final Widget child = switch (history) {
      // Wskaźnik tylko w trakcie: kręcący się poza ekranem zajmowałby klatki.
      HistoryStatus.idle => SizedBox.square(dimension: m.iconSize),
      HistoryStatus.loading => SizedBox.square(
        dimension: m.iconSize,
        child: RcLoadingIndicator(label: context.l10n.loading),
      ),
      HistoryStatus.failed => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: m.spacing(8),
        runSpacing: m.spacing(4),
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              [
                l10n.roomHistoryFailed,
                if (failure != null) failureMessage(l10n, failure),
              ].join(' '),
              textAlign: TextAlign.center,
              style: t.p2.copyWith(color: c.fontDanger),
            ),
          ),
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.small,
            onPressed: context.read<RoomCubit>().loadOlder,
            child: Text(l10n.retry),
          ),
        ],
      ),
      HistoryStatus.complete => Text(
        empty ? l10n.roomEmpty : l10n.roomHistoryStart,
        textAlign: TextAlign.center,
        style: note,
      ),
    };
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: m.messagePadding.left,
        vertical: m.spacing(20),
      ),
      child: Center(child: child),
    );
  }
}

/// Góra okna skoku: doczytywanie albo początek rozmowy.
class _WindowHeader extends StatelessWidget {
  const _WindowHeader();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final (loading, more) = context.select<JumpCubit, (bool, bool)>(
      (cubit) => (cubit.state.loadingOlder, cubit.state.hasOlder),
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: m.messagePadding.left,
        vertical: m.spacing(20),
      ),
      child: Center(
        child: loading || more
            ? SizedBox.square(
                dimension: m.iconSize,
                child: loading
                    ? RcLoadingIndicator(label: context.l10n.loading)
                    : null,
              )
            : Text(
                context.l10n.roomHistoryStart,
                textAlign: TextAlign.center,
                style: RcTypography.of(context).p2
                    .copyWith(color: RcColors.of(context).fontSecondaryInfo),
              ),
      ),
    );
  }
}

/// Dół okna skoku, gdy są nowsze wiadomości: wskaźnik doczytywania.
class _WindowEdge extends StatelessWidget {
  const _WindowEdge();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final loading = context.select<JumpCubit, bool>(
      (cubit) => cubit.state.loadingNewer,
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: m.spacing(20)),
      child: Center(
        child: SizedBox.square(
          dimension: m.iconSize,
          child: loading
              ? RcLoadingIndicator(label: context.l10n.loading)
              : null,
        ),
      ),
    );
  }
}
