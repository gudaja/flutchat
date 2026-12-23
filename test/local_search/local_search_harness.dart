import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/device_history_page.dart';
import 'package:flutchat/src/local_search/local_search_page.dart';
import 'package:flutchat/src/local_search/message_search_cubit.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/local_search_fakes.dart';
import '../room/fakes.dart';

/// Czas testów jak w UTC.
DateTime utc(DateTime time) => time.toUtc();

/// Wiadomości do szukania: dwa pokoje, jedna z archiwum, jedna z plikiem.
List<Message> searchMessages() => [
  message(
    'm1',
    text: 'Zażółć gęślą jaźń: raport kwartalny gotowy',
    after: const Duration(days: 2),
  ),
  message(
    'm2',
    rid: 'r2',
    author: ewa,
    text: 'Raport z wyjazdu do Łodzi, zdjęcia w załączniku',
    after: const Duration(days: 1),
  ).copyWith(
    files: const [MessageFile(id: 'f1', name: 'raport-lodz.pdf')],
  ),
  message(
    'm3',
    text: 'Stary raport, którego serwer już nie ma',
    ts: DateTime.utc(2026, 3, 12, 9, 30),
  ).copyWith(archivedAt: DateTime.utc(2026, 9)),
];

/// Konto z szukaniem lokalnym i archiwum, lista pokoi i cubit szukania.
class LocalSearchDeps {
  LocalSearchDeps({List<Message>? messages, ServerSettings? settings})
    : search = FakeLocalSearch(messages ?? searchMessages()) {
    accounts
      ..rooms.current = [testRoom('r1', 'general'), testRoom('r2', 'wyjazdy')]
      ..settings = settings
      ..localSearch = search
      ..archive = archive;
    search.authorList = [ewa, bob];
  }

  final accounts = FakeAccounts();
  final FakeLocalSearch search;
  final archive = FakeArchive();
  final files = FakeArchiveFiles();
  late final SessionCubit session;
  late final RoomListCubit roomList;
  late final MessageSearchCubit cubit;

  /// Wywoływane w teście (strefa testu widżetów).
  Future<void> start() async {
    session = SessionCubit(
      store: MemorySessionStore([testSession()]),
      accountFactory: accounts.call,
    );
    await session.restore();
    roomList = RoomListCubit(session.state.account!.data);
    cubit = MessageSearchCubit(
      search,
      now: () => t0.add(const Duration(days: 3)),
      delay: Duration.zero,
    );
  }

  /// Szukanie pod `/szukaj`, historia pod `/konto/historia`, a pokój pod `/pokoj/:rid`
  /// pokazuje adres, do którego prowadzi wynik.
  Widget app({
    String location = Routes.messageSearch,
    RcThemeBundle? theme,
    bool web = false,
    void Function(GoRouter router)? onRouter,
  }) {
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: Routes.messageSearch,
          builder: (_, state) => Scaffold(
            body: LocalSearchPage(
              initialText: state.uri.queryParameters[Routes.searchParam],
              toLocal: utc,
            ),
          ),
        ),
        GoRoute(
          path: Routes.deviceHistory,
          builder: (_, _) => Scaffold(
            body: DeviceHistoryPage(web: web, picker: files),
          ),
        ),
        for (final path in [
          Routes.rooms,
          Routes.roomPattern,
          Routes.roomPanelParamPattern,
        ])
          GoRoute(
            path: path,
            builder: (_, state) => Scaffold(body: Text('adres ${state.uri}')),
          ),
      ],
    );
    onRouter?.call(router);
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: session),
        BlocProvider.value(value: roomList),
        BlocProvider.value(value: cubit),
      ],
      child: MaterialApp.router(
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
      ),
    );
  }
}
