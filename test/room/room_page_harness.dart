import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/media/media_cache.dart';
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
import '../helpers/jump_fakes.dart';
import '../helpers/media_fakes.dart';
import '../helpers/moderation_fakes.dart';
import '../helpers/room_admin_fakes.dart' show FakeRoomOperations;
import '../helpers/team_fakes.dart';
import '../helpers/thread_fakes.dart';
import 'fakes.dart';

/// Strefa testów: czas jak w UTC, niezależnie od maszyny.
DateTime utc(DateTime time) => time.toUtc();

/// Operacje na wiadomościach, które mogą rzucić ustawiony błąd.
class FailingMessageOperations extends FakeMessageOperations {
  RcException? error;

  /// Wiadomości do odnalezienia (skok do wiadomości) i okno historii do otwarcia.
  final found = <String, Message>{};
  FakeMessageWindow? window;

  /// Szukane wiadomości; z dopiskiem `local`, gdy tylko w bazie.
  final finds = <String>[];

  @override
  Future<Message?> findMessage(String messageId, {bool local = false}) async {
    finds.add(local ? 'local $messageId' : messageId);
    return found[messageId];
  }

  @override
  Future<MessageWindow> openWindow(String rid, String messageId) async {
    calls.add('window $rid $messageId');
    return window ??
        FakeMessageWindow(
          rid: rid,
          targetId: messageId,
          snapshot: joinedWindow,
        );
  }

  @override
  Future<void> setPinned(String messageId, {required bool pinned}) async {
    await super.setPinned(messageId, pinned: pinned);
    if (error case final error?) throw error;
  }

  @override
  Future<String> createDiscussion({
    required String parentRid,
    required String name,
    String? parentMessageId,
    String? reply,
    List<String> users = const [],
  }) async {
    calls.add(
      'discussion $parentRid $name ${parentMessageId ?? '-'} '
      '${reply ?? ''} ${users.join(',')}',
    );
    if (error case final error?) throw error;
    return 'dyskusja';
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
    FakeMessageRepository? repository,
    Session? session,
    MockRestApi? restApi,
  }) : api = restApi ?? MockRestApi(),
       sessionData = session ?? testSession(),
       data = RoomTestAccount(
         rooms: RecordingRoomRepository(),
         messages: repository,
         settings: settings,
       ) {
    data.rooms.current = rooms ?? [roomEntry()];
    data.messages.timeline = messages;
    when(() => api.session).thenReturn(sessionData);
    when(() => api.presence(any())).thenAnswer((_) async => presence);
    when(api.permissions).thenAnswer((_) async => permissions);
    // Listy paneli: domyślnie puste.
    registerFallbackValue(ThreadFilter.all);
    const empty = (messages: <Message>[], total: 0);
    when(
      () => api.threads(
        any(),
        filter: any(named: 'filter'),
        text: any(named: 'text'),
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => empty);
    for (final list in [
      api.pinnedMessages,
      api.starredMessages,
      api.mentionedMessages,
    ]) {
      when(
        () => list(
          any(),
          count: any(named: 'count'),
          offset: any(named: 'offset'),
        ),
      ).thenAnswer((_) async => empty);
    }
    when(
      () => api.searchMessages(
        any(),
        any(),
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => empty);
    when(
      () => api.discussions(
        any(),
        count: any(named: 'count'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer((_) async => (discussions: <Room>[], total: 0));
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

  /// Klucze E2EE konta; null: konto bez E2EE.
  E2eeCubit? e2ee;

  /// Szukanie lokalne i archiwum konta; null: konto bez nich (szukanie tylko na serwerze).
  LocalMessageSearch? localSearch;
  MessageArchive? archive;

  /// Obrazy pokoju na serwerze (galeria podglądu); domyślnie brak.
  Future<FilePage> Function(Invocation invocation) roomImages = (_) async =>
      (files: const <RoomFile>[], total: 0);

  final RoomTestAccount data;

  /// Sesja konta (domyślnie [testSession], bez ról globalnych).
  final Session sessionData;
  final realtime = FakeRoomRealtime();

  /// Klient REST; podklasa może dodać kontrakty aplikacji i rozmów wideo.
  final MockRestApi api;
  final operations = FailingMessageOperations();
  final roomOperations = FakeRoomOperations();
  final moderation = FakeModerationApi();
  final teams = FakeTeamsApi();
  Map<String, UserPresence> presence = const {};
  Map<String, Set<String>> permissions = const {};
  late final SessionCubit session;
  late final RoomListCubit roomList;
  final clock = FakeClock(t0.add(const Duration(hours: 2)));

  /// Otwarte rozmowy wątków.
  final threads = <String>[];

  /// Wątki konta (panel wątku).
  final threadData = FakeThreadRepository();

  /// Własne i ostatnio używane emoji konta i pliki (obrazy emoji).
  final emoji = FakeEmojiRepository();
  final media = FakeMediaClient();

  /// Pamięć plików konta (np. z kopiami archiwum); null: w RAM bez kopii.
  MediaCache? mediaCache;

  RecordingRoomRepository get rooms => data.rooms as RecordingRoomRepository;
  Account get account => session.state.account!;

  /// Przywraca sesję. Wywoływane w teście: cubit utworzony poza strefą testu widżetów
  /// czekałby na zdarzenia, których ona nie obsłuży.
  Future<void> start() async {
    session = SessionCubit(
      store: MemorySessionStore([sessionData]),
      accountFactory: (session, {required onTokenRejected}) async =>
          testAccount(
            api: api,
            realtime: realtime,
            data: data,
            operations: operations,
            threads: threadData,
            emoji: emoji,
            mediaClient: media,
            mediaCache: mediaCache,
            roomOperations: roomOperations,
            commands: commands,
            uiKit: uiKit,
            moderation: moderation,
            teams: teams,
            invites: teams,
            openE2ee: switch (e2ee) {
              final e2ee? => () => e2ee,
              null => null,
            },
            localSearch: localSearch,
            archive: archive,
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
    String? jumpTo,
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
        jumpTo: jumpTo,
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
        jumpTo: state.uri.queryParameters[Routes.messageParam],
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
      takesFocus: panel.takesFocus,
      builder: (context, args) => RcContextualBar(
        title: panel.label(context.l10n),
        icon: panel.icon,
        onClose: args.close,
        closeLabel: context.l10n.close,
        child: body(context, panel, args),
      ),
    ),
];
