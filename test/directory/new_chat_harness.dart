import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/directory/new_chat_dialog.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';

typedef Spotlight = ({List<UserRef> users, List<Room> rooms});

const bob = UserRef(id: 'uBob', username: 'bob', name: 'Bob Kowal');
const ewa = UserRef(id: 'uEwa', username: 'ewa', name: 'Ewa Lis');
const ola = UserRef(id: 'uOla', username: 'ola', name: 'Ola Nowak');
const otherChannel = Room(
  id: 'rOgloszenia',
  type: RoomType.channel,
  name: 'ogloszenia',
);

final general = testRoom('rGen', 'general');
final devTeam = testRoom('rDev', 'dev-team', type: RoomType.privateGroup);
final dmEwa = testRoom(
  'rEwa',
  'ewa',
  friendlyName: 'Ewa Lis',
  type: RoomType.direct,
);

/// Pokoje, które zapisują zakładane rozmowy; [openError] symuluje błąd serwera.
class RecordingRooms extends FakeRoomRepository {
  final opened = <List<String>>[];
  RcException? openError;

  @override
  Future<String> openDirectMessage(List<String> usernames) async {
    opened.add(usernames);
    if (openError case final error?) throw error;
    return 'dm-${usernames.join('-')}';
  }
}

/// Konto z atrapą REST: `spotlight` odpowiada według [answer].
final class NewChatDeps {
  NewChatDeps({Map<String, Object?> settings = const {}}) {
    accounts
      ..rooms = rooms
      ..settings = ServerSettings(settings);
    rooms.current = [general, devTeam, dmEwa];
  }

  final accounts = FakeAccounts();
  final rooms = RecordingRooms();
  late final SessionCubit session;

  /// Zapytania do serwera w kolejności.
  final queries = <String>[];

  /// Odpowiedź serwera na zapytanie (z `@` dla wyszukiwania osób).
  FutureOr<Spotlight> Function(String query) answer = (query) =>
      query.startsWith('@')
      ? (users: [bob, ewa, ola], rooms: const <Room>[])
      : (users: [bob], rooms: [otherChannel]);

  Account get account => session.state.account!;

  /// Przywraca sesję i podpina atrapę `spotlight`. Wywoływane w teście: cubit sesji
  /// utworzony poza strefą testu widżetów czekałby na zdarzenia, których ona nie obsłuży.
  Future<void> start() async {
    session = SessionCubit(
      store: MemorySessionStore([testSession(username: 'ja')]),
      accountFactory: accounts.call,
    );
    await session.restore();
    when(() => account.api.spotlight(any())).thenAnswer((invocation) async {
      final query = invocation.positionalArguments.single as String;
      queries.add(query);
      return answer(query);
    });
  }
}

/// Aplikacja z przyciskiem otwierającym okno i trasą pokoju.
Widget newChatApp(NewChatDeps deps, {RcThemeBundle? theme}) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: Center(
            child: RcButton(
              onPressed: () => showNewChat(context),
              child: const Text('Otwórz'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/pokoj/:rid',
        builder: (_, state) =>
            Scaffold(body: Text('pokój ${state.pathParameters['rid']}')),
      ),
    ],
  );
  return BlocProvider.value(
    value: deps.session,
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
