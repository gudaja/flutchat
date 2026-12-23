import 'dart:async';

import 'package:flutchat/src/commands/slash_commands.dart';
import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/message_host.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/text/date_texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:material_ui/material_ui.dart';

/// Wszystko, czego oś, kafelki i menu wiadomości potrzebują z ekranu pokoju.
///
/// Ekran tworzy nowy obiekt tylko przy zmianie ustawień serwera albo cubitów, więc
/// nowa wiadomość nie przebudowuje przez niego widocznych kafelków.
@immutable
final class RoomScopeData {
  const RoomScopeData({
    required this.account,
    required this.room,
    required this.composer,
    required this.links,
    required this.formats,
    required this.useRealName,
    required this.clock,
    required this.toLocal,
    required this.partsActions,
    required this.focusComposer,
    required this.quickReactions,
    this.onOpenThread,
    this.host,
    this.onUser,
    this.onOpenNamedRoom,
  });

  final Account account;
  final RoomCubit room;
  final ComposerCubit composer;
  final MessageLinks links;
  final MessageDateFormats formats;

  /// Ustawienie serwera `UI_Use_Real_Name`.
  final bool useRealName;
  final RoomClock clock;
  final LocalTime toLocal;
  final MessagePartsActions partsActions;

  /// Przenosi fokus do pola wiadomości (np. po „Edytuj” albo „Cytuj”).
  final VoidCallback focusComposer;

  /// Szybkie reakcje wiadomości o danym id przy kursorze albo przycisku z fokusem.
  final void Function(String messageId) quickReactions;

  /// Wątek wiadomości o danym id (odpowiedź w wątku); null chowa akcje wątku.
  final void Function(String messageId)? onOpenThread;

  /// Karta użytkownika o danym loginie (awatar, nazwa); null: bez karty.
  final void Function(String username)? onUser;

  /// `/open` i podobne komendy: pokój po nazwie; null: komenda nic nie otwiera.
  final void Function(ClientCommandOpenRoom room)? onOpenNamedRoom;

  /// Gdzie są wiadomości kafelków; null: pokój ([room]).
  final MessageHost? host;

  /// Pokój albo wątek, na którego wiadomościach działają kafelki i menu.
  MessageHost get target => host ?? room;

  /// Ten sam pokój dla wiadomości wątku: operacje idą do [thread], a pole to [composer]
  /// wątku. Bez odpowiedzi w wątku (już w nim jesteśmy).
  RoomScopeData forThread({
    required MessageHost thread,
    required ComposerCubit composer,
    required MessagePartsActions partsActions,
    required VoidCallback focusComposer,
    required void Function(String messageId) quickReactions,
  }) => RoomScopeData(
    account: account,
    room: room,
    composer: composer,
    links: links,
    formats: formats,
    useRealName: useRealName,
    clock: clock,
    toLocal: toLocal,
    partsActions: partsActions,
    focusComposer: focusComposer,
    quickReactions: quickReactions,
    onUser: onUser,
    onOpenNamedRoom: onOpenNamedRoom,
    host: thread,
  );

  String get myId => account.session.userId;
}

/// Udostępnia [RoomScopeData] oraz bieżący czas dla tekstów zależnych od „teraz”
/// („Dzisiaj”, „Wczoraj”, „za 2 minuty”).
///
/// Czas odświeża się co pełną minutę według [RoomClock] i po powrocie aplikacji na
/// pierwszy plan. Odliczanie biegnie w czasie monotonicznym, który stoi w uśpieniu
/// komputera, więc jeden licznik do północy spóźniłby się o czas snu; minutowe liczniki
/// spóźniają się najwyżej o minutę.
class RoomScope extends StatefulWidget {
  const RoomScope({required this.data, required this.child, super.key});

  final RoomScopeData data;
  final Widget child;

  static RoomScopeData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RoomScopeData>()!.data;

  /// Dane bez zależności od zmian, np. konto w `initState`.
  static RoomScopeData read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_RoomScopeData>()!.data;

  /// Teraz; widżet przebudowuje się co minutę (np. czas względny). Poza ekranem pokoju
  /// zegar systemowy, bez odświeżania.
  static DateTime now(BuildContext context) =>
      InheritedModel.inheritFrom<_RoomTime>(
        context,
        aspect: _TimeAspect.minute,
      )?.clock.now() ??
      DateTime.now();

  /// Teraz; widżet przebudowuje się tylko po zmianie dnia („Dzisiaj” i „Wczoraj”).
  static DateTime today(BuildContext context) =>
      InheritedModel.inheritFrom<_RoomTime>(
        context,
        aspect: _TimeAspect.day,
      )?.clock.now() ??
      DateTime.now();

  @override
  State<RoomScope> createState() => _RoomScopeState();
}

class _RoomScopeState extends State<RoomScope> {
  late DateTime _now = widget.data.clock.now();
  Timer? _tick;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _schedule();
  }

  @override
  void didUpdateWidget(RoomScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.data.clock, widget.data.clock)) _refresh();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _schedule() {
    _tick?.cancel();
    final now = widget.data.clock.now();
    final intoMinute = Duration(
      seconds: now.second,
      milliseconds: now.millisecond,
      microseconds: now.microsecond,
    );
    _tick = widget.data.clock.timer(
      const Duration(minutes: 1) - intoMinute,
      _refresh,
    );
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _now = widget.data.clock.now());
    _schedule();
  }

  @override
  Widget build(BuildContext context) => _RoomScopeData(
    data: widget.data,
    child: _RoomTime(
      now: _now,
      clock: widget.data.clock,
      toLocal: widget.data.toLocal,
      child: widget.child,
    ),
  );
}

class _RoomScopeData extends InheritedWidget {
  const _RoomScopeData({required this.data, required super.child});

  final RoomScopeData data;

  @override
  bool updateShouldNotify(_RoomScopeData old) => !identical(old.data, data);
}

enum _TimeAspect { minute, day }

class _RoomTime extends InheritedModel<_TimeAspect> {
  const _RoomTime({
    required this.now,
    required this.clock,
    required this.toLocal,
    required super.child,
  });

  /// Chwila ostatniego odświeżenia.
  final DateTime now;
  final RoomClock clock;
  final LocalTime toLocal;

  DateTime get _minute {
    final wall = toLocal(now);
    return DateTime(wall.year, wall.month, wall.day, wall.hour, wall.minute);
  }

  CalendarDay get _day => CalendarDay.of(toLocal(now));

  @override
  bool updateShouldNotify(_RoomTime old) => old.now != now;

  @override
  bool updateShouldNotifyDependent(_RoomTime old, Set<_TimeAspect> aspects) =>
      (aspects.contains(_TimeAspect.minute) && old._minute != _minute) ||
      (aspects.contains(_TimeAspect.day) && old._day != _day);
}
