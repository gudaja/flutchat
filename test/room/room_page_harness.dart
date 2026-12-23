import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/room/room_page.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import 'fakes.dart';

/// Strefa testów: czas jak w UTC, niezależnie od maszyny.
DateTime utc(DateTime time) => time.toUtc();

/// Operacje na wiadomościach, które mogą rzucić ustawiony błąd.
class FailingMessageOperations extends FakeMessageOperations {
  RcException? error;

  @override
  Future<void> setPinned(String messageId, {required bool pinned}) async {
    await super.setPinned(messageId, pinned: pinned);
    if (error case final error?) throw error;
  }

  @override
  Future<void> report(String messageId, String description) async {
    calls.add('report $messageId $description');
    if (error case final error?) throw error;
  }
}

/// Pokoje, które zapisują zmiany ulubionych i otwierane rozmowy.
class RecordingRoomRepository extends CountingRoomRepository {
  final favorites = <String>[];
  final directs = <List<String>>[];

  @override
  Future<void> setFavorite(String rid, {required bool favorite}) async =>
      favorites.add('$rid $favorite');

  @override
  Future<String> openDirectMessage(List<String> usernames) async {
    directs.add(usernames);
    return 'dm-${usernames.join('-')}';
  }
}

/// Zależności ekranu pokoju: konto z atrapami z test/room, sesja i lista pokoi.
final class RoomPageDeps {
  RoomPageDeps({
    List<RoomEntry>? rooms,
    List<Message> messages = const [],
    ServerSettings settings = const ServerSettings({}),
  }) : data = RoomTestAccount(
         rooms: RecordingRoomRepository(),
         settings: settings,
       ) {
    data.rooms.current = rooms ?? [roomEntry()];
    data.messages.timeline = messages;
    when(() => api.session).thenReturn(testSession());
    when(() => api.presence(any())).thenAnswer((_) async => presence);
    when(api.permissions).thenAnswer((_) async => permissions);
    registerFallbackValue(RoomType.channel);
    when(
      () => api.roomFiles(
        any(),
        any(),
        typeGroup: any(named: 'typeGroup'),
        offset: any(named: 'offset'),
        count: any(named: 'count'),
      ),
    ).thenAnswer((invocation) async => roomImages(invocation));
  }

  /// Komendy slash serwera; null: konto bez komend.
  RcCommandsApi? commands;

  /// Akcje UiKit aplikacji; null: bloki bez akcji.
  RcUiKitApi? uiKit;

  /// Obrazy pokoju na serwerze (galeria podglądu); domyślnie brak.
  Future<FilePage> Function(Invocation invocation) roomImages = (_) async =>
      (files: const <RoomFile>[], total: 0);

  final RoomTestAccount data;
  final realtime = FakeRoomRealtime();
  final api = MockRestApi();
  final operations = FailingMessageOperations();
  Map<String, UserPresence> presence = const {};
  Map<String, Set<String>> permissions = const {};
  late final SessionCubit session;
  late final RoomListCubit roomList;
  final clock = FakeClock(t0.add(const Duration(hours: 2)));

  /// Otwarte rozmowy wątków.
  final threads = <String>[];

  RecordingRoomRepository get rooms => data.rooms as RecordingRoomRepository;
  Account get account => session.state.account!;

  /// Przywraca sesję. Wywoływane w teście: cubit utworzony poza strefą testu widżetów
  /// czekałby na zdarzenia, których ona nie obsłuży.
  Future<void> start() async {
    session = SessionCubit(
      store: MemorySessionStore([testSession()]),
      accountFactory: (session, {required onTokenRejected}) async =>
          testAccount(
            api: api,
            realtime: realtime,
            data: data,
            operations: operations,
            commands: commands,
            uiKit: uiKit,
          ),
    );
    await session.restore();
    roomList = RoomListCubit(data);
  }

  /// Ekran pokoju [rid] z cubitami sesji i listy (bez nawigacji).
  Widget page({
    String rid = 'r1',
    bool threads = false,
    String? panel,
    String? panelParam,
    List<RoomPanel>? panels,
  }) => MultiBlocProvider(
    providers: [
      BlocProvider.value(value: session),
      BlocProvider.value(value: roomList),
    ],
    child: Scaffold(
      body: RoomPage(
        // Jak w aplikacji: inny pokój to nowy ekran.
        key: ValueKey(rid),
        rid: rid,
        panel: panel,
        panelParam: panelParam,
        panels: panels,
        clock: clock,
        toLocal: utc,
        onOpenThread: threads ? this.threads.add : null,
      ),
    ),
  );
}

/// Aplikacja z listą pod `/pokoje` i pokojem pod `/pokoj/:rid` (także z panelem
/// `/pokoj/:rid/:panel/:param`, jak w aplikacji: ta sama strona). Router w [router].
Widget roomApp(
  RoomPageDeps deps, {
  String rid = 'r1',
  String? location,
  RcThemeBundle? theme,
  bool threads = false,
  List<RoomPanel>? panels,
  void Function(GoRouter router)? router,
}) {
  Page<void> room(BuildContext context, GoRouterState state) {
    final rid = state.pathParameters['rid']!;
    return NoTransitionPage(
      key: ValueKey('pokoj/$rid'),
      child: deps.page(
        rid: rid,
        threads: threads,
        panel: state.pathParameters['panel'],
        panelParam: state.pathParameters['param'],
        panels: panels,
      ),
    );
  }

  final goRouter = GoRouter(
    initialLocation: location ?? Routes.room(rid),
    routes: [
      GoRoute(
        path: '/pokoje',
        builder: (_, _) => const Scaffold(body: Text('lista pokoi')),
      ),
      for (final path in [
        Routes.roomPattern,
        Routes.roomPanelPattern,
        Routes.roomPanelParamPattern,
      ])
        GoRoute(path: path, pageBuilder: room),
    ],
  );
  router?.call(goRouter);
  return MaterialApp.router(
    debugShowCheckedModeBanner: false,
    theme: buildThemeData(theme ?? RcThemes.light()),
    themeAnimationDuration: Duration.zero,
    locale: const Locale('pl'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    routerConfig: goRouter,
  );
}

/// Wiadomości [count] na zmianę od boba i ode mnie, od najnowszej, co minutę.
List<Message> conversation(int count, {String prefix = 'm'}) => [
  for (var i = count - 1; i >= 0; i--)
    message(
      '$prefix$i',
      author: i.isEven ? bob : me,
      after: Duration(minutes: i),
      text: 'Wiadomość $i',
    ),
];

/// Panele [panels] z treścią w `RcContextualBar` (w aplikacji jeszcze jej nie mają):
/// tytuł i ikona z rejestru, zamknięcie i [body].
List<RoomPanel> panelsWithContent(
  List<RoomPanel> panels, {
  required Widget Function(
    BuildContext context,
    RoomPanel panel,
    RoomPanelArgs args,
  )
  body,
}) => [
  for (final panel in panels)
    RoomPanel(
      id: panel.id,
      icon: panel.icon,
      label: panel.label,
      order: panel.order,
      section: panel.section,
      visible: panel.visible,
      badge: panel.badge,
      builder: (context, args) => RcContextualBar(
        title: panel.label(context.l10n),
        icon: panel.icon,
        onClose: args.close,
        closeLabel: context.l10n.close,
        child: body(context, panel, args),
      ),
    ),
];
