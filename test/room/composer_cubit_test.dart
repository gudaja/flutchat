import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import 'fakes.dart';

void main() {
  const minute = Duration(minutes: 1);
  final own = message('own', author: me, after: minute, text: 'stara treść');
  final older = message('older', author: me, text: 'jeszcze starsza');
  final foreign = message('foreign', after: minute * 2);

  late RoomTestAccount account;
  late FakeRoomRealtime realtime;
  late ComposerDrafts drafts;
  late List<Future<void> Function()> closers;

  setUp(() {
    account = RoomTestAccount()
      ..rooms.current = [roomEntry(), roomEntry(rid: 'r2')]
      ..messages.timeline = [foreign, own, older];
    realtime = FakeRoomRealtime();
    drafts = ComposerDrafts();
    closers = [];
  });

  tearDown(() async {
    for (final close in closers.reversed) {
      await close();
    }
  });

  Future<(RoomCubit, ComposerCubit)> create({String rid = 'r1'}) async {
    final room = RoomCubit(
      account: account,
      realtime: realtime,
      session: testSession(),
      rid: rid,
      clock: FakeClock(),
    );
    final composer = ComposerCubit(
      room: room,
      account: account,
      realtime: realtime,
      drafts: drafts,
    );
    closers.addAll([room.close, composer.close]);
    await settle();
    return (room, composer);
  }

  group('szkic', () {
    test('osobny dla każdego pokoju i wraca po ponownym otwarciu', () async {
      final (_, first) = await create();
      first.setText('w pierwszym');
      final (_, second) = await create(rid: 'r2');
      expect(second.state.text, '');
      second.setText('w drugim');
      await first.close();
      await second.close();

      final (_, again) = await create();
      expect(again.state.text, 'w pierwszym');
      final (_, again2) = await create(rid: 'r2');
      expect(again2.state.text, 'w drugim');
    });

    test('wysłanie czyści szkic', () async {
      final (_, composer) = await create();
      composer.setText('cześć');
      await composer.submit();
      expect(drafts.read('r1'), '');
    });

    test('szkic z bazy przychodzi po otwarciu nietkniętego pola', () async {
      final store = _SlowStore();
      drafts = ComposerDrafts(store: store);
      final (_, untouched) = await create();
      final (_, typed) = await create(rid: 'r2');
      expect(untouched.state.text, '');
      typed.setText('już piszę');
      store.loaded.complete({
        'r1': (text: 'z bazy', base: null),
        'r2': (text: 'stary', base: null),
      });
      await settle();
      expect(untouched.state.text, 'z bazy');
      expect(typed.state.text, 'już piszę');
    });

    test('zamknięcie pola zapisuje szkic na serwerze', () async {
      final api = _DraftsApi();
      drafts = ComposerDrafts(
        api: api,
        rooms: Stream.value([roomEntry()]),
        serverDelay: const Duration(hours: 1),
      );
      final (_, composer) = await create();
      composer.setText('na później');
      expect(api.calls, isEmpty);
      await composer.close();
      expect(api.calls, ['r1=na później']);
      await drafts.close();
    });

    test('cytat z odpowiedzi prywatnej trafia nad pole rozmowy', () async {
      drafts.addQuote('r1', 'https://chat.example.com/channel/r2?msg=m1');
      final (_, composer) = await create();
      expect(composer.state.quotes, [
        'https://chat.example.com/channel/r2?msg=m1',
      ]);
      expect(composer.state.text, '');
      // Pole już otwarte dostaje następny.
      drafts.addQuote('r1', 'https://chat.example.com/channel/r2?msg=m2');
      expect(composer.state.quotes, hasLength(2));
    });
  });

  group('wysyłanie', () {
    test('przycina tekst i czyści pole', () async {
      final (_, composer) = await create();
      composer.setText('  cześć\n ');
      expect(composer.state.canSubmit, isTrue);
      expect(await composer.submit(), ComposerResult.sent);
      expect(account.messages.calls.last, 'send r1 cześć');
      expect(composer.state.text, '');
    });

    test('pusty tekst nie jest wysyłany', () async {
      final (_, composer) = await create();
      composer.setText(' \n\t ');
      expect(composer.state.canSubmit, isFalse);
      expect(await composer.submit(), ComposerResult.empty);
      expect(
        account.messages.calls.where((c) => c.startsWith('send')),
        isEmpty,
      );
    });

    test('limit Message_MaxAllowedSize po przycięciu', () async {
      account.setSettings(const ServerSettings({'Message_MaxAllowedSize': 5}));
      final (_, composer) = await create();
      composer.setText('  12345  ');
      expect(composer.state.isTooLong, isFalse);
      composer.setText('123456');
      expect(composer.state.isTooLong, isTrue);
      expect(composer.state.canSubmit, isFalse);
      expect(await composer.submit(), ComposerResult.tooLong);
      expect(composer.state.text, '123456');
      expect(
        account.messages.calls.where((c) => c.startsWith('send')),
        isEmpty,
      );
    });

    test('błąd zapisu lokalnego oddaje tekst', () async {
      final (_, composer) = await create();
      composer.setText('ważne');
      account.messages.error = const RcApiException('baza');
      expect(await composer.submit(), ComposerResult.failed);
      expect(composer.state.text, 'ważne');
      expect(drafts.read('r1'), 'ważne');
    });
  });

  group('„pisze…”', () {
    test('start przy pisaniu, koniec po wysłaniu', () async {
      final (_, composer) = await create();
      composer
        ..setText('c')
        ..setText('cz');
      expect(realtime.typing, [true, true]);
      await composer.submit();
      expect(realtime.typing, [true, true, false]);
    });

    test('koniec po wyczyszczeniu pola i nic więcej po zamknięciu', () async {
      final (_, composer) = await create();
      composer
        ..setText('abc')
        ..setText('');
      expect(realtime.typing, [true, false]);
      await composer.close();
      expect(realtime.typing, [true, false]);
    });

    test('koniec po opuszczeniu pokoju', () async {
      final (_, composer) = await create();
      composer.setText('abc');
      await composer.close();
      expect(realtime.typing, [true, false]);
    });

    test('same spacje i edycja nie dają sygnału', () async {
      final (_, composer) = await create();
      composer.setText('   ');
      expect(composer.startEditing(own), isTrue);
      composer.setText('zmiana');
      expect(realtime.typing, isEmpty);
    });
  });

  group('edycja', () {
    test('wejście, zapis i powrót do szkicu sprzed edycji', () async {
      final (_, composer) = await create();
      composer.setText('szkic');
      expect(composer.startEditing(own), isTrue);
      expect(composer.state.isEditing, isTrue);
      expect(composer.state.text, 'stara treść');
      expect(realtime.typing, [true, false]);

      composer.setText(' nowa treść ');
      expect(drafts.read('r1'), 'szkic');
      expect(await composer.submit(), ComposerResult.edited);
      expect(account.messages.calls.last, 'edit own nowa treść');
      expect(composer.state.isEditing, isFalse);
      expect(composer.state.text, 'szkic');
    });

    test('anulowanie bez zapisu', () async {
      final (_, composer) = await create();
      composer.setText('szkic');
      composer.startEditing(own);
      composer.setText('inna');
      composer.cancelEditing();
      expect(composer.state, const ComposerState(text: 'szkic'));
      expect(
        account.messages.calls.where((c) => c.startsWith('edit')),
        isEmpty,
      );
    });

    test('treść bez zmian kończy edycję bez wywołania serwera', () async {
      final (_, composer) = await create();
      composer.startEditing(own);
      expect(await composer.submit(), ComposerResult.edited);
      expect(composer.state.isEditing, isFalse);
      expect(
        account.messages.calls.where((c) => c.startsWith('edit')),
        isEmpty,
      );
    });

    test('nieudana edycja nie traci wpisanego tekstu', () async {
      final (room, composer) = await create();
      final failures = <RoomActionFailure>[];
      final subscription = room.failures.listen(failures.add);
      composer.startEditing(own);
      composer.setText('poprawiona');
      account.messages.error = const RcNetworkException('brak sieci');
      expect(await composer.submit(), ComposerResult.failed);
      expect(composer.state.text, 'poprawiona');
      expect(composer.state.editing, own);
      expect(composer.state.saving, isFalse);
      await settle();
      expect(failures.single.failure, const Failure(FailureKind.network));

      account.messages.error = null;
      expect(await composer.submit(), ComposerResult.edited);
      expect(composer.state.isEditing, isFalse);
      await subscription.cancel();
    });

    test('w trakcie zapisu kolejne wysłanie czeka', () async {
      final (_, composer) = await create();
      composer.startEditing(own);
      composer.setText('nowa');
      account.messages.editing = Completer();
      final saving = composer.submit();
      await settle();
      expect(composer.state.saving, isTrue);
      expect(await composer.submit(), ComposerResult.busy);
      expect(composer.startEditing(older), isFalse);
      account.messages.editing!.complete();
      expect(await saving, ComposerResult.edited);
    });

    test('litery wpisane w trakcie zapisu zostają w polu', () async {
      final (_, composer) = await create();
      composer.startEditing(own);
      composer.setText('nowa');
      account.messages.editing = Completer();
      final saving = composer.submit();
      await settle();
      // Enter i od razu następna wiadomość, zanim serwer potwierdzi edycję.
      composer.setText('nowanext');
      account.messages.editing!.complete();
      expect(await saving, ComposerResult.edited);
      expect(account.messages.calls.last, 'edit own nowa');
      expect(composer.state.isEditing, isFalse);
      expect(composer.state.text, 'next');
      expect(drafts.read('r1'), 'next');
    });

    test('anulowanie w trakcie zapisu nie przywraca edycji', () async {
      final (_, composer) = await create();
      composer.setText('szkic');
      composer.startEditing(own);
      composer.setText('nowa');
      account.messages.editing = Completer();
      final saving = composer.submit();
      await settle();
      composer.cancelEditing();
      account.messages.editing!.complete();
      await saving;
      expect(composer.state, const ComposerState(text: 'szkic'));
    });

    test('cudzej wiadomości edytować nie wolno', () async {
      final (_, composer) = await create();
      expect(composer.startEditing(foreign), isFalse);
      expect(composer.state.isEditing, isFalse);
    });

    test('strzałka w górę w pustym polu edytuje ostatnią własną', () async {
      final (_, composer) = await create();
      expect(composer.editLast(), isTrue);
      expect(composer.state.editing, own);
    });

    test(
      'strzałka w górę nic nie robi przy tekście w polu albo bez własnych',
      () async {
        final (_, composer) = await create();
        composer.setText('x');
        expect(composer.editLast(), isFalse);
        account.messages.setTimeline([foreign]);
        composer.setText('');
        await settle();
        expect(composer.editLast(), isFalse);
      },
    );
  });

  group('tylko do odczytu', () {
    test('powód z pokoju i blokada wysyłki', () async {
      account.rooms.current = [roomEntry(readOnly: true)];
      final (_, composer) = await create();
      expect(composer.state.block, WriteBlock.readOnly);
      composer.setText('nie przejdzie');
      expect(realtime.typing, isEmpty);
      expect(await composer.submit(), ComposerResult.blocked);
    });

    test(
      'wyciszenie kończy edycję; po powrocie prawa pole jest zwykłe',
      () async {
        final (_, composer) = await create();
        composer.setText('nowa wiadomość');
        expect(composer.startEditing(own), isTrue);
        account.rooms.emit([
          roomEntry(muted: ['anna']),
        ]);
        await settle();
        expect(composer.state.block, isNotNull);
        expect(composer.state.isEditing, isFalse);
        account.rooms.emit([roomEntry()]);
        await settle();
        expect(composer.state.block, isNull);
        expect(composer.state.isEditing, isFalse);
        expect(composer.state.text, 'nowa wiadomość');
      },
    );

    test('zmiana w trakcie pisania kończy „pisze…”', () async {
      final (_, composer) = await create();
      composer.setText('pisze');
      account.rooms.emit([roomEntry(archived: true)]);
      await settle();
      expect(composer.state.block, WriteBlock.archived);
      expect(realtime.typing, [true, false]);
      expect(composer.state.canSubmit, isFalse);
    });
  });
}

class _SlowStore implements DraftRepository {
  final loaded = Completer<Map<String, StoredDraft>>();

  @override
  Future<Map<String, StoredDraft>> readDrafts() => loaded.future;

  @override
  void saveDraft(String key, StoredDraft? draft) {}
}

class _DraftsApi implements RcDraftsApi {
  final calls = <String>[];

  @override
  Future<void> saveDraft(String rid, String draft, {String? threadId}) async =>
      calls.add('$rid=$draft');
}
