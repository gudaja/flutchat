import 'package:flutchat/l10n/generated/app_localizations.g.dart';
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
  }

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
          ),
    );
    await session.restore();
    roomList = RoomListCubit(data);
  }

  /// Ekran pokoju [rid] z cubitami sesji i listy (bez nawigacji).
  Widget page({String rid = 'r1', bool threads = false}) => MultiBlocProvider(
    providers: [
      BlocProvider.value(value: session),
      BlocProvider.value(value: roomList),
    ],
    child: Scaffold(
      body: RoomPage(
        rid: rid,
        clock: clock,
        toLocal: utc,
        onOpenThread: threads ? this.threads.add : null,
      ),
    ),
  );
}

/// Aplikacja z listą pod `/pokoje` i pokojem pod `/pokoj/:rid`.
Widget roomApp(
  RoomPageDeps deps, {
  String rid = 'r1',
  RcThemeBundle? theme,
  bool threads = false,
}) {
  final router = GoRouter(
    initialLocation: '/pokoj/$rid',
    routes: [
      GoRoute(
        path: '/pokoje',
        builder: (_, _) => const Scaffold(body: Text('lista pokoi')),
      ),
      GoRoute(
        path: '/pokoj/:rid',
        builder: (_, state) =>
            deps.page(rid: state.pathParameters['rid']!, threads: threads),
      ),
    ],
  );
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
    routerConfig: router,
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
