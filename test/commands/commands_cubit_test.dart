import 'dart:async';

import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/commands/commands_cubit.dart';
import 'package:flutchat/src/commands/slash_commands.dart';
import 'package:flutchat/src/uikit/uikit_triggers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/command_fakes.dart';
import '../room/fakes.dart';

const _giphy = SlashCommand(
  command: 'giphy',
  params: 'query',
  description: 'Giphy',
  providesPreview: true,
  appId: 'giphy-app',
);

const _poll = SlashCommand(command: 'poll', appId: 'poll-app');

void main() {
  late FakeCommandsApi api;
  late FakeClock clock;
  late StreamController<RealtimeEvent> events;
  var ids = 0;

  setUp(() {
    api = FakeCommandsApi(serverCommands: const [_giphy, _poll]);
    clock = FakeClock();
    events = StreamController<RealtimeEvent>.broadcast();
    ids = 0;
  });

  tearDown(() => events.close());

  CommandsCubit cubit({
    String? threadId,
    CommandPermissionCheck? hasPermission,
    bool allowUnrecognized = false,
    UiKitTriggers? triggers,
  }) {
    final cubit = CommandsCubit(
      api: api,
      roomId: 'r1',
      texts: const CommandTexts('en'),
      threadId: threadId,
      hasPermission: hasPermission,
      allowUnrecognized: allowUnrecognized,
      events: events.stream,
      triggers: triggers,
      clock: clock,
      newId: () => 'id${ids++}',
    );
    addTearDown(cubit.close);
    return cubit;
  }

  group('lista i podpowiedzi', () {
    test('komendy serwera dołączają do wbudowanych, stronami', () async {
      api = FakeCommandsApi(
        serverCommands: [
          for (var i = 0; i < 5; i++) SlashCommand(command: 'app$i'),
        ],
        pageSize: 2,
      );
      final c = cubit();
      expect(c.state.commands.map((e) => e.command), contains('shrug'));
      await c.load();
      expect(api.listCalls, [0, 2, 4]);
      expect(c.state.status, CommandsListStatus.ready);
      final names = c.state.commands.map((e) => e.command).toList();
      expect(names, containsAll(['app0', 'app4', 'shrug', 'topic']));
      expect(names, orderedEquals([...names]..sort()));
    });

    test('appsLoaded: false ponawia z rosnącym odstępem', () async {
      api.appsLoaded.addAll([false, false]);
      final c = cubit();
      await c.load();
      expect(c.state.status, CommandsListStatus.loading);
      expect(api.listCalls, [0]);
      clock.advance(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(api.listCalls, [0, 0]);
      clock.advance(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(api.listCalls, [0, 0], reason: 'drugie czekanie trwa 2 s');
      clock.advance(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(c.state.status, CommandsListStatus.ready);
      expect(c.state.commands.map((e) => e.command), contains('giphy'));
    });

    test('błąd listy: stan failed, komendy wbudowane działają', () async {
      api.listError = const RcNetworkException('brak sieci');
      final c = cubit();
      await c.load();
      expect(c.state.status, CommandsListStatus.failed);
      expect(c.state.commands.map((e) => e.command), contains('shrug'));
      expect(clock.pendingTimers, 1);
    });

    test('podpowiedzi: tylko na początku, filtr i uprawnienia', () async {
      final c = cubit(hasPermission: (p) => !p.contains('edit-room'));
      await c.load();
      c.textChanged('/');
      expect(c.state.filter, '');
      expect(c.state.suggestions, hasLength(CommandsCubit.maxSuggestions));
      c.textChanged('/op');
      expect(c.state.suggestions.map((e) => e.command), ['open']);
      c.textChanged('/topic');
      expect(c.state.suggestions, isEmpty, reason: 'brak edit-room');
      c.textChanged('/topic ');
      expect(c.state.filter, isNull);
      c.textChanged('tekst /sh');
      expect(c.state.filter, isNull);
      expect(c.complete(_giphy), '/giphy ');
    });
  });

  group('podgląd', () {
    test('po debounce, odpowiedzi na stary tekst są odrzucane', () async {
      final c = cubit();
      await c.load();
      c.textChanged('/giphy k');
      c.textChanged('/giphy ko');
      expect(c.state.preview?.status, CommandPreviewStatus.loading);
      clock.advance(const Duration(milliseconds: 299));
      expect(api.previewCalls, isEmpty);
      clock.advance(const Duration(milliseconds: 1));
      expect(api.previewCalls, [('giphy', 'ko', 'r1')]);

      c.textChanged('/giphy kot');
      clock.advance(const Duration(milliseconds: 300));
      expect(api.previewCalls, hasLength(2));
      const late = CommandPreview(i18nTitle: 'stary', items: []);
      const fresh = CommandPreview(
        i18nTitle: 'Giphy',
        items: [
          CommandPreviewItem(
            id: 'g1',
            type: CommandPreviewType.image,
            value: 'https://g/1.gif',
          ),
        ],
      );
      api.previewReplies[1].complete(fresh);
      await pumpEventQueue();
      api.previewReplies[0].complete(late);
      await pumpEventQueue();
      expect(c.state.preview!.status, CommandPreviewStatus.ready);
      expect(c.state.preview!.params, 'kot');
      expect(c.state.preview!.preview, fresh);

      final outcome = await c.selectPreviewItem(fresh.items.single);
      expect(outcome, const CommandHandled());
      final (call, item) = api.previewRuns.single;
      expect(call.command, 'giphy');
      expect(call.params, 'kot');
      expect(item.id, 'g1');
      expect(c.state.preview, isNull);
    });

    test('błąd sieci przy wyborze z podglądu: wynik niepewny', () async {
      api.previewRunError = const RcNetworkException('zerwane połączenie');
      final c = cubit();
      await c.load();
      c.textChanged('/giphy kot');
      clock.advance(const Duration(milliseconds: 300));
      const item = CommandPreviewItem(
        id: 'g1',
        type: CommandPreviewType.image,
        value: 'https://chat.example.com/1.gif',
      );
      api.previewReplies.single.complete(
        const CommandPreview(i18nTitle: 'Giphy', items: [item]),
      );
      await pumpEventQueue();
      expect(await c.selectPreviewItem(item), const CommandHandled());
      expect(
        c.state.ephemeral.single.text,
        const CommandTexts('en')
            .translate(CommandTextKeys.commandUncertain, {'command': 'giphy'}),
      );
    });

    test('komenda bez podglądu nie pyta serwera', () async {
      final c = cubit();
      await c.load();
      c.textChanged('/poll pytanie');
      clock.advance(const Duration(seconds: 1));
      expect(api.previewCalls, isEmpty);
      expect(c.state.preview, isNull);
    });
  });

  group('wykonanie', () {
    test('zwykły tekst nie jest komendą', () async {
      final c = cubit();
      expect(await c.submit('hej /shrug'), const CommandNotHandled());
      expect(await c.submit(' '), const CommandNotHandled());
    });

    test('nieznana komenda: komunikat efemeryczny bez wysyłki', () async {
      final c = cubit();
      await c.load();
      // Tekst wraca do pola: literówka w nazwie nie kasuje wpisanej wiadomości.
      expect(
        await c.submit('/nie-ma x'),
        const CommandHandled(restoreText: '/nie-ma x'),
      );
      expect(api.runs, isEmpty);
      final notice = c.state.ephemeral.single;
      expect(notice.text, contains('nie-ma'));
      expect(notice.author.username, 'rocket.cat');
      expect(notice.rid, 'r1');
      c.dismissEphemeral(notice.id);
      expect(c.state.ephemeral, isEmpty);
    });

    test(
      'Message_AllowUnrecognizedSlashCommand: nieznana idzie jako tekst',
      () async {
        final c = cubit(allowUnrecognized: true);
        await c.load();
        expect(await c.submit('/nie-ma'), const CommandNotHandled());
        expect(c.state.ephemeral, isEmpty);
      },
    );

    test('lista jeszcze niewczytana: nieznana komenda idzie do serwera, nie jako tekst', () async {
      // Komendy aplikacji klient zna dopiero z commands.list. Zanim lista przyjdzie (albo
      // gdy się nie udała), `/poll …` nie może trafić do pokoju jako zwykła wiadomość ani
      // dostać fałszywego „Brak komendy”: rozstrzyga serwer.
      api.listError = const RcNetworkException('offline');
      final c = cubit(allowUnrecognized: true);
      await c.load();
      expect(c.state.status, CommandsListStatus.failed);
      expect(await c.submit('/poll czy tak?'), const CommandHandled());
      expect(api.runs.single.command, 'poll');
      expect(c.state.ephemeral, isEmpty);
    });

    test(
      'lista niewczytana, serwer nie zna komendy: tekst albo „Brak komendy”',
      () async {
        api.runError = const RcApiException(
          'commands.run: HTTP 400: ${CommandErrorMessages.notFound}',
          statusCode: 400,
        );
        final asText = cubit(allowUnrecognized: true);
        expect(await asText.submit('/nie-ma x'), const CommandNotHandled());
        expect(asText.state.ephemeral, isEmpty);
        final notice = cubit();
        expect(
          await notice.submit('/nie-ma x'),
          const CommandHandled(restoreText: '/nie-ma x'),
        );
        expect(
          notice.state.ephemeral.single.text,
          const CommandTexts('en')
              .translate(CommandTextKeys.noSuchCommand, {'command': 'nie-ma'}),
        );
      },
    );

    test('brak uprawnienia: komunikat, bez wysyłki', () async {
      final c = cubit(hasPermission: (_) => false);
      expect(
        await c.submit('/topic x'),
        const CommandHandled(restoreText: '/topic x'),
      );
      expect(api.runs, isEmpty);
      expect(
        c.state.ephemeral.single.text,
        const CommandTexts('en')
            .translate(CommandTextKeys.noPermission, {'command': 'topic'}),
      );
    });

    test('komenda klienta wraca jako akcja', () async {
      final c = cubit();
      expect(
        await c.submit('/shrug  no cóż '),
        const CommandClientAction(ClientCommandSend(r'no cóż ¯\\_(ツ)_/¯')),
      );
      expect(
        await c.submit('/open #ogólny'),
        const CommandClientAction(
          ClientCommandOpenRoom('ogólny', {
            RoomType.channel,
            RoomType.privateGroup,
          }),
        ),
      );
      expect(api.runs, isEmpty);
    });

    test('komenda serwera w wątku: commands.run z tmid i triggerId', () async {
      final triggers = UiKitTriggers(clock: clock, newId: () => 'trig');
      addTearDown(triggers.close);
      final c = cubit(threadId: 't1', triggers: triggers);
      await c.load();
      expect(
        await c.submit('/poll czy tak?\ndruga linia'),
        const CommandHandled(),
      );
      final call = api.runs.single;
      expect(call.command, 'poll');
      expect(call.params, ' czy tak?');
      expect(call.threadId, 't1');
      expect(call.triggerId, 'trig');
      expect(triggers.isPending('trig'), isTrue);
      expect(c.state.running, isFalse);
    });

    test('błąd serwera: komunikat efemeryczny', () async {
      api.runError = const RcApiException('HTTP 400', statusCode: 400);
      final c = cubit();
      // Serwer odmówił, więc komenda się nie wykonała: tekst wraca do pola.
      expect(
        await c.submit('/topic x'),
        const CommandHandled(restoreText: '/topic x'),
      );
      expect(c.state.ephemeral.single.text, contains('topic'));
    });

    test(
      'błąd sieci: komunikat, że wynik jest niepewny, a nie że się nie udało',
      () async {
        // Serwer mógł wykonać komendę przed zerwaniem połączenia; ponowienie wykonałoby ją
        // drugi raz (komendy nie są idempotentne).
        api.runError = const RcNetworkException('zerwane połączenie');
        final c = cubit();
        // Tekstu nie przywracamy: kolejny Enter wykonałby komendę jeszcze raz.
        expect(await c.submit('/topic x'), const CommandHandled());
        expect(
          c.state.ephemeral.single.text,
          const CommandTexts(
            'en',
          ).translate(CommandTextKeys.commandUncertain, {'command': 'topic'}),
        );
        expect(
          const CommandTexts(
            'pl',
          ).translate(CommandTextKeys.commandUncertain, {'command': 'topic'}),
          allOf(contains('/topic'), contains('Nie wiadomo')),
        );
      },
    );

    test(
      'ta sama komenda wysłana ponownie w trakcie wykonania idzie raz',
      () async {
        // Pole pisania czyści się dopiero po zakończeniu submit, więc drugi Enter w trakcie
        // wysłałby tę samą komendę jeszcze raz.
        api.holdRuns = true;
        final c = cubit();
        await c.load();
        final first = c.submit('/poll czy tak?');
        final second = c.submit('/poll czy tak?');
        await pumpEventQueue();
        expect(api.runs, hasLength(1));
        expect(await second, const CommandHandled());
        api.runHolds.single.complete();
        expect(await first, const CommandHandled());
        final other = c.submit('/poll inna');
        await pumpEventQueue();
        expect(api.runs.map((r) => r.params), [' czy tak?', ' inna']);
        api.runHolds.last.complete();
        await other;
        // Po zakończeniu tę samą komendę znów można wykonać.
        final again = c.submit('/poll czy tak?');
        await pumpEventQueue();
        expect(api.runs, hasLength(3));
        api.runHolds.last.complete();
        await again;
      },
    );

    test('/join do pokoju, w którym jestem, otwiera go', () async {
      api.runError = const RcApiException(
        'już w pokoju',
        code: 'error-user-already-in-room',
      );
      final c = cubit();
      expect(
        await c.submit('/join #ogólny'),
        const CommandClientAction(
          ClientCommandOpenRoom('ogólny', {
            RoomType.channel,
            RoomType.privateGroup,
          }),
        ),
      );
      expect(c.state.ephemeral, isEmpty);
    });

    test('nieparzysty blok kodu jest domykany przed rozpoznaniem', () async {
      final c = cubit();
      await c.load();
      await c.submit('/poll ```kod');
      expect(api.runs.single.params, ' ```kod');
    });

    test('komendy wyłączone (pokój E2E): tekst idzie jako wiadomość', () async {
      final c = cubit();
      c.setEnabled(enabled: false);
      c.textChanged('/');
      expect(c.state.filter, isNull);
      expect(await c.submit('/shrug'), const CommandNotHandled());
    });
  });

  test('wiadomości efemeryczne serwera tylko dla tego pokoju', () async {
    final c = cubit();
    Message eph(String id, String rid) => message(id, rid: rid).copyWith(
      author: const UserRef(id: 'rocket.cat', username: 'rocket.cat'),
    );
    events
      ..add(EphemeralMessageReceived(eph('e1', 'r1')))
      ..add(EphemeralMessageReceived(eph('e2', 'r2')))
      ..add(EphemeralMessageReceived(eph('e1', 'r1')));
    await pumpEventQueue();
    expect(c.state.ephemeral.map((m) => m.id), ['e1']);
  });

  test('pole wątku tylko z jego tmid, pole pokoju bez wątków', () async {
    final room = cubit();
    final thread = cubit(threadId: 't1');
    Message eph(String id, String? tmid) => message(id).copyWith(
      author: const UserRef(id: 'rocket.cat', username: 'rocket.cat'),
      threadId: tmid,
    );
    events
      ..add(EphemeralMessageReceived(eph('e1', null)))
      ..add(EphemeralMessageReceived(eph('e2', 't1')))
      ..add(EphemeralMessageReceived(eph('e3', 't2')));
    await pumpEventQueue();
    expect(thread.state.ephemeral.map((m) => m.id), ['e2']);
    // Jak oś oryginału: wiadomości wątków (także efemeryczne) nie trafiają na oś pokoju.
    expect(room.state.ephemeral.map((m) => m.id), ['e1']);
  });
}
