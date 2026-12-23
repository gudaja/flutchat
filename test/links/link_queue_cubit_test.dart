import 'dart:async';

import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/link_queue_cubit.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSource implements LinkSource {
  final controller = StreamController<Uri>();

  @override
  Stream<Uri> get links => controller.stream;
}

void main() {
  final firma = Uri.parse('https://chat.firma.pl');
  final known = <KnownServer>[KnownServer(firma)];

  LinkQueueCubit queue({Uri? loggedIn}) =>
      LinkQueueCubit(knownServers: () => known, loggedInServer: loggedIn);

  const room = 'rocketchat://room?host=chat.firma.pl&path=channel/ogolny';
  const foreignRoom = 'rocketchat://room?host=obcy.example.com&path=channel/x';
  const auth =
      'rocketchat://auth?host=chat.firma.pl&token=tokentoken123&userId=u1';
  const invite = 'rocketchat://invite?host=obcy.example.com&path=invite/TOK';

  test('zimny start: pokój czeka na zalogowanie, potem jest gotowy', () async {
    final cubit = queue();
    addTearDown(cubit.close);
    cubit.open(room);
    expect(cubit.state.requests.single.step, LinkStep.waitingForLogin);
    expect(cubit.state.ready, isNull);
    cubit.sessionChanged(firma);
    final ready = cubit.state.ready!;
    expect(ready.link, isA<RoomDeepLink>());
    cubit.complete(ready.id);
    expect(cubit.state.requests, isEmpty);
  });

  group('zimny start przed wczytaniem listy serwerów (przegląd f7)', () {
    // `SecureSessionStore.readAll()` jest asynchroniczne, a link z zimnego startu przychodzi
    // od razu: lista znanych serwerów jest jeszcze pusta.
    late List<KnownServer> loaded;
    late LinkQueueCubit cubit;

    setUp(() {
      loaded = [];
      cubit = LinkQueueCubit(knownServers: () => loaded);
      addTearDown(cubit.close);
    });

    test('znany serwer po wczytaniu listy: bez pytania o dodanie, https', () {
      cubit.open(
        'rocketchat://room?host=chat.firma.pl&secure=no&path=channel/ogolny',
      );
      expect(cubit.state.prompt?.step, LinkStep.confirmServer);
      loaded.add(KnownServer(firma));
      cubit.sessionChanged(firma);
      final request = cubit.state.requests.single;
      expect(request.step, LinkStep.ready);
      expect(request.link.isKnownServer, isTrue);
      expect(request.link.target, firma);
    });

    test('lista bez zmiany konta: serversChanged', () {
      cubit.open(room);
      loaded.add(KnownServer(firma));
      cubit.serversChanged();
      expect(cubit.state.requests.single.step, LinkStep.waitingForLogin);
      expect(cubit.state.prompt, isNull);
    });

    test('auth: dalej pyta o zgodę, ale cel to zapisany https', () {
      cubit.open(
        'rocketchat://auth?host=chat.firma.pl&secure=no&token=tokentoken123&userId=u1',
      );
      loaded.add(KnownServer(firma));
      cubit.serversChanged();
      final request = cubit.state.prompt!;
      expect(request.step, LinkStep.confirmLogin);
      expect(request.link.target, firma);
    });

    test('obcy serwer zostaje obcy', () {
      cubit.open(foreignRoom);
      loaded.add(KnownServer(firma));
      cubit.serversChanged();
      expect(cubit.state.prompt?.step, LinkStep.confirmServer);
    });
  });

  test('zalogowany na serwerze z linku: od razu gotowy', () async {
    final cubit = queue(loggedIn: firma);
    addTearDown(cubit.close);
    cubit.open(room);
    expect(cubit.state.ready, isNotNull);
  });

  test('wylogowanie cofa gotowy link do czekania', () async {
    final cubit = queue(loggedIn: firma);
    addTearDown(cubit.close);
    cubit.open(room);
    cubit.sessionChanged(null);
    expect(cubit.state.requests.single.step, LinkStep.waitingForLogin);
  });

  test('obcy serwer: najpierw zgoda, potem czekanie na logowanie', () async {
    final cubit = queue(loggedIn: firma);
    addTearDown(cubit.close);
    cubit.open(foreignRoom);
    final prompt = cubit.state.prompt!;
    expect(prompt.step, LinkStep.confirmServer);
    cubit.confirm(prompt.id);
    expect(cubit.state.requests.single.step, LinkStep.waitingForLogin);
    cubit.sessionChanged(Uri.parse('https://obcy.example.com'));
    expect(cubit.state.ready, isNotNull);
  });

  test('odmowa usuwa link', () async {
    final cubit = queue();
    addTearDown(cubit.close);
    cubit.open(invite);
    cubit.reject(cubit.state.prompt!.id);
    expect(cubit.state.requests, isEmpty);
  });

  test('zaproszenie: po zgodzie gotowe bez logowania', () async {
    final cubit = queue();
    addTearDown(cubit.close);
    cubit.open(invite);
    cubit.confirm(cubit.state.prompt!.id);
    expect(cubit.state.ready!.link, isA<InviteDeepLink>());
  });

  test('auth zawsze wymaga potwierdzenia, także dla znanego serwera', () async {
    final cubit = queue(loggedIn: firma);
    addTearDown(cubit.close);
    cubit.open(auth);
    final prompt = cubit.state.prompt!;
    expect(prompt.step, LinkStep.confirmLogin);
    expect(cubit.state.ready, isNull);
    cubit.confirm(prompt.id);
    expect(cubit.state.ready!.link, isA<AuthDeepLink>());
  });

  test('auth do obcego serwera: jedno pytanie o logowanie', () async {
    final cubit = queue();
    addTearDown(cubit.close);
    cubit.open(
      'rocketchat://auth?host=obcy.example.com&token=tokentoken123&userId=u1',
    );
    final prompt = cubit.state.prompt!;
    expect(prompt.step, LinkStep.confirmLogin);
    cubit.confirm(prompt.id);
    expect(cubit.state.ready, isNotNull);
  });

  test('stan i żądania nie zdradzają tokenu', () async {
    final cubit = queue();
    addTearDown(cubit.close);
    cubit.open(auth);
    expect(cubit.state.toString(), isNot(contains('tokentoken123')));
  });

  test('nieznany link zwiększa licznik, duplikat nie jest dodawany', () async {
    final cubit = queue();
    addTearDown(cubit.close);
    expect(cubit.open('https://example.com/'), isNull);
    expect(cubit.state.invalid, 1);
    cubit.open(room);
    cubit.open(room);
    expect(cubit.state.requests, hasLength(1));
  });

  test('limit kolejki', () async {
    final cubit = queue();
    addTearDown(cubit.close);
    for (var i = 0; i < LinkQueueCubit.maxRequests + 3; i++) {
      cubit.open('rocketchat://room?host=chat.firma.pl&path=channel/pokoj$i');
    }
    expect(cubit.state.requests, hasLength(LinkQueueCubit.maxRequests));
    expect(cubit.state.invalid, 3);
  });

  test('pytania po kolei, w kolejności nadejścia', () async {
    final cubit = queue();
    addTearDown(cubit.close);
    cubit.open(invite);
    cubit.open(auth);
    expect(cubit.state.prompt!.link, isA<InviteDeepLink>());
    cubit.reject(cubit.state.prompt!.id);
    expect(cubit.state.prompt!.link, isA<AuthDeepLink>());
  });

  test('linki ze źródła systemowego trafiają do kolejki', () async {
    final source = _FakeSource();
    final cubit = queue(loggedIn: firma)..attach(source);
    addTearDown(cubit.close);
    source.controller.add(Uri.parse(room));
    await pumpEventQueue();
    expect(cubit.state.ready, isNotNull);
    await cubit.close();
    expect(source.controller.hasListener, isFalse);
  });
}
