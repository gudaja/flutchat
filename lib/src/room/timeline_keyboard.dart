import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Kierunek przejścia klawiaturą po wiadomościach osi.
enum TimelineMove { older, newer, oldest, newest }

/// Klawiatura na osi rozmowy (NAP-20, A11Y-03), jak `useMessageListNavigation` oryginału:
/// lista to jeden przystanek Tab, strzałki w górę i w dół przechodzą między wiadomościami
/// (także systemowymi), Home i End na początek i koniec osi, Tab z wiadomości idzie po jej
/// elementach, a Esc z nich wraca na wiadomość.
///
/// Oś trzyma węzły fokusu kafelków, które istnieją, i pamięta ostatnią wiadomość z fokusem:
/// wejście na listę wraca na nią.
final class TimelineKeyboard {
  TimelineKeyboard({required this.onMove});

  /// Strzałka albo Home/End na wiadomości o danym id.
  final void Function(String from, TimelineMove move) onMove;

  /// Ostatnia wiadomość z fokusem.
  String? current;

  /// Wiadomość, która dostanie fokus, gdy jej kafelek powstanie (przewinięcie do niej albo
  /// lista zbudowana od nowa, gdy fokus był na niej).
  String? pending;

  final _nodes = <String, FocusNode>{};

  FocusNode? nodeOf(String id) => _nodes[id];

  FocusNode _attach(String id) {
    final node = FocusNode(debugLabel: 'Wiadomość $id');
    _nodes[id] = node;
    if (pending == id) _focusAfterFrame(id, node);
    return node;
  }

  /// Kafelek bywa zbudowany i zaraz zastąpiony (np. przy przestawieniu kotwicy): czekanie
  /// trwa do kafelka, który przetrwa klatkę.
  void _focusAfterFrame(String id, FocusNode node) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (pending != id || _nodes[id] != node) return;
        pending = null;
        node.requestFocus();
      });

  void _detach(String id, FocusNode node, {required bool focused}) {
    if (focused && pending == null) {
      pending = id;
      // Lista zbudowana od nowa: nowy kafelek tej wiadomości już jest.
      if (_nodes[id] case final replacement? when replacement != node) {
        _focusAfterFrame(id, replacement);
      }
    }
    if (_nodes[id] == node) _nodes.remove(id);
    node.dispose();
  }
}

/// Udostępnia [TimelineKeyboard] kafelkom osi.
class TimelineKeyboardScope extends InheritedWidget {
  const TimelineKeyboardScope({
    required this.keyboard,
    required super.child,
    super.key,
  });

  final TimelineKeyboard keyboard;

  static TimelineKeyboard? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TimelineKeyboardScope>()?.keyboard;

  @override
  bool updateShouldNotify(TimelineKeyboardScope old) =>
      old.keyboard != keyboard;
}

/// Wiadomość osi obsługiwana klawiaturą; [builder] dostaje węzeł fokusu kafelka (null poza
/// osią z [TimelineKeyboardScope], np. w wątku).
///
/// Kafelek i jego elementy są poza kolejnością Tab, dopóki fokus nie jest w nim, a kafelek
/// z fokusem zostaje zbudowany także przewinięty poza ekran.
class TimelineKeyboardTile extends StatefulWidget {
  const TimelineKeyboardTile({
    required this.id,
    required this.builder,
    super.key,
  });

  final String id;
  final Widget Function(BuildContext context, FocusNode? node) builder;

  @override
  State<TimelineKeyboardTile> createState() => _TimelineKeyboardTileState();
}

class _TimelineKeyboardTileState extends State<TimelineKeyboardTile>
    with AutomaticKeepAliveClientMixin {
  TimelineKeyboard? _keyboard;
  FocusNode? _node;
  bool _focused = false;

  @override
  bool get wantKeepAlive => _focused;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final keyboard = TimelineKeyboardScope.maybeOf(context);
    if (keyboard == _keyboard) return;
    _release();
    _keyboard = keyboard;
    _node = keyboard?._attach(widget.id)?..addListener(_onFocus);
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _release() {
    final node = _node;
    if (node == null) return;
    node.removeListener(_onFocus);
    // Węzeł odłączony z fokusem wie o tym dopiero po klatce, więc liczy się ostatni stan.
    _keyboard?._detach(widget.id, node, focused: _focused);
    _node = null;
  }

  void _onFocus() {
    final focused = _node?.hasFocus ?? false;
    if (focused) _keyboard?.current = widget.id;
    if (focused == _focused) return;
    setState(() => _focused = focused);
    updateKeepAlive();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final node = _node;
    final keyboard = _keyboard;
    if (node == null || keyboard == null || event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (!node.hasPrimaryFocus) {
      if (key != LogicalKeyboardKey.escape || event is! KeyDownEvent) {
        return KeyEventResult.ignored;
      }
      node.requestFocus();
      return KeyEventResult.handled;
    }
    final move = switch (key) {
      LogicalKeyboardKey.arrowUp => TimelineMove.older,
      LogicalKeyboardKey.arrowDown => TimelineMove.newer,
      LogicalKeyboardKey.home => TimelineMove.oldest,
      LogicalKeyboardKey.end => TimelineMove.newest,
      _ => null,
    };
    if (move == null) return KeyEventResult.ignored;
    keyboard.onMove(widget.id, move);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final child = widget.builder(context, _node);
    if (_node == null) return child;
    return ExcludeFocusTraversal(
      excluding: !_focused,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: _onKey,
        child: child,
      ),
    );
  }
}
