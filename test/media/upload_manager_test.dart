import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/media/file_media_source.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/media/uploads_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/media_fakes.dart';

MediaSource _file(String name, {int size = 10, String? type}) =>
    BytesMediaSource(
      name,
      Uint8List(size)..fillRange(0, size, 7),
      mimeType: type,
    );

void main() {
  late FakeUploadApi api;
  late ServerSettings settings;
  late UploadManager manager;
  var ids = 0;

  setUp(() {
    api = FakeUploadApi();
    settings = const ServerSettings({
      'FileUpload_Enabled': true,
      'FileUpload_Enabled_Direct': true,
      'FileUpload_MaxFileSize': 1000,
      'FileUpload_MediaTypeWhiteList': '',
      'FileUpload_MediaTypeBlackList': 'image/svg+xml',
    });
    ids = 0;
    manager = UploadManager(
      api: api,
      settings: () => settings,
      newId: () => 'u${++ids}',
    );
  });

  tearDown(() => manager.close());

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  UploadTask task(String id) => manager.tasks.firstWhere((t) => t.id == id);

  group('zasady serwera przed wysłaniem', () {
    test(
      'typ z czarnej listy, za duży, pusty, wyłączony w DM i wyłączony',
      () async {
        final svg = manager.add('r', _file('a.svg'));
        final svgAsOctet = manager.add(
          'r',
          _file('b.svg', type: 'application/octet-stream'),
        );
        final big = manager.add('r', _file('c.bin', size: 1001));
        final empty = manager.add('r', _file('d.txt', size: 0));
        settings = settings.withValue('FileUpload_Enabled_Direct', false);
        final direct = manager.add('d', _file('e.txt'), direct: true);
        settings = settings.withValue('FileUpload_Enabled', false);
        final disabled = manager.add('r', _file('f.txt'));
        expect(
          [
            svg,
            svgAsOctet,
            big,
            empty,
            direct,
            disabled,
          ].map((t) => t.rejection),
          [
            UploadRejection.typeNotAllowed,
            UploadRejection.typeNotAllowed,
            UploadRejection.tooLarge,
            UploadRejection.empty,
            UploadRejection.disabledInDirect,
            UploadRejection.disabled,
          ],
        );
        expect(
          manager.tasks.map((t) => t.phase),
          everyElement(UploadPhase.rejected),
        );
        await settle();
        expect(api.calls, isEmpty);
      },
    );

    test('biała lista z symbolem wieloznacznym', () {
      settings = settings.withValue(
        'FileUpload_MediaTypeWhiteList',
        'image/*, text/plain',
      );
      expect(manager.add('r', _file('a.png')).rejection, isNull);
      expect(manager.add('r', _file('a.txt')).rejection, isNull);
      expect(
        manager.add('r', _file('a.pdf')).rejection,
        UploadRejection.typeNotAllowed,
      );
      expect(
        manager.add('r', _file('x', type: 'image/heic')).rejection,
        isNull,
      );
    });
  });

  test('wysyłka: postęp, potwierdzenie z opisem, tekstem i wątkiem', () async {
    final states = <UploadTask>[];
    final sub = manager.watch('r').listen((tasks) {
      if (tasks.isNotEmpty) states.add(tasks.single);
    });
    final added = manager.add(
      'r',
      _file('zdjęcie.png', size: 500),
      threadId: 'T1',
      text: 'tekst',
      description: 'opis',
    );
    expect(added.mimeType, 'image/png');
    await settle();
    final done = task(added.id);
    expect(done.phase, UploadPhase.done);
    expect(done.message!.threadId, 'T1');
    expect(done.message!.text, 'tekst');
    expect(done.message!.attachments.single.description, 'opis');
    expect(api.calls, ['upload r zdjęcie.png', 'confirm r F1']);
    expect(api.uploadedBytes['F1'], hasLength(500));
    final phases = states.map((s) => s.phase).toSet();
    expect(
      phases,
      containsAll([
        UploadPhase.queued,
        UploadPhase.uploading,
        UploadPhase.confirming,
        UploadPhase.done,
      ]),
    );
    final progress = [
      for (final s in states)
        if (s.phase == UploadPhase.uploading && s.total > 0) s.progress!,
    ];
    expect(progress, isNotEmpty);
    expect(progress.last, 1);
    expect(progress, orderedEquals([...progress]..sort()));
    await sub.cancel();
  });

  test('w pokoju po kolei, różne pokoje równolegle', () async {
    api.uploadGate = Completer<void>();
    manager
      ..add('r1', _file('a.txt'))
      ..add('r1', _file('b.txt'))
      ..add('r2', _file('c.txt'));
    await settle();
    expect(api.calls, ['upload r1 a.txt', 'upload r2 c.txt']);
    expect(manager.tasks.map((t) => t.phase), [
      UploadPhase.uploading,
      UploadPhase.queued,
      UploadPhase.uploading,
    ]);
    api.uploadGate!.complete();
    await settle();
    expect(
      api.calls,
      containsAllInOrder(['upload r1 a.txt', 'upload r1 b.txt']),
    );
    expect(manager.tasks.map((t) => t.phase), everyElement(UploadPhase.done));
  });

  test(
    'przerwanie w trakcie przesyłania i w kolejce, potem ponowienie',
    () async {
      api.uploadGate = Completer<void>();
      final first = manager.add('r', _file('a.txt'));
      final second = manager.add('r', _file('b.txt'));
      await settle();
      expect(manager.cancel(second.id), isTrue);
      expect(manager.cancel(first.id), isTrue);
      await settle();
      expect(task(first.id).phase, UploadPhase.cancelled);
      expect(task(second.id).phase, UploadPhase.cancelled);
      expect(api.calls.where((c) => c.startsWith('confirm')), isEmpty);
      expect(api.calls.where((c) => c == 'upload r b.txt'), isEmpty);

      api.uploadGate = null;
      expect(manager.retry(first.id), isTrue);
      await settle();
      expect(task(first.id).phase, UploadPhase.done);
      expect(manager.dismiss(first.id), isTrue);
      expect(manager.tasks.map((t) => t.id), [second.id]);
    },
  );

  test('błąd przesyłania: ponowienie wysyła plik od nowa', () async {
    api.uploadError = const RcNetworkException('brak sieci');
    final added = manager.add('r', _file('a.txt'));
    await settle();
    expect(task(added.id).phase, UploadPhase.failed);
    expect(task(added.id).error, isA<RcNetworkException>());
    expect(manager.retry(added.id), isTrue);
    await settle();
    expect(task(added.id).phase, UploadPhase.done);
    expect(api.calls, ['upload r a.txt', 'upload r a.txt', 'confirm r F1']);
  });

  test(
    'niepewne potwierdzenie: wiadomość jest, więc bez drugiego potwierdzenia',
    () async {
      api.confirmError = const RcNetworkException('zerwane po wykonaniu');
      final added = manager.add('r', _file('a.txt'));
      await settle();
      final done = task(added.id);
      expect(done.phase, UploadPhase.done);
      expect(done.message!.files.single.id, 'F1');
      expect(api.messages, hasLength(1));
      expect(api.calls.where((c) => c.startsWith('confirm')), hasLength(1));
      // Szukanie od czasu serwera z wysyłki minus zapas.
      final since = api.serverTime!.millisecondsSinceEpoch - 2000;
      expect(api.calls, contains('updated r $since'));
    },
  );

  test('niepewne potwierdzenie bez wiadomości: ponowienie sprawdza, potem potwierdza', () async {
    api
      ..confirmRefusal = const RcNetworkException('nie doszło')
      ..searchError = const RcNetworkException('nadal bez sieci');
    final added = manager.add('r', _file('a.txt'));
    await settle();
    expect(task(added.id).phase, UploadPhase.uncertain);
    expect(task(added.id).canRetry, isTrue);
    expect(task(added.id).canCancel, isFalse);
    expect(manager.dismiss(added.id), isFalse);

    expect(manager.retry(added.id), isTrue);
    await settle();
    final done = task(added.id);
    expect(done.phase, UploadPhase.done);
    expect(api.messages, hasLength(1));
    // Ten sam plik (bez ponownego przesyłania), sprawdzenie przed drugim potwierdzeniem.
    expect(api.calls, [
      'upload r a.txt',
      'confirm r F1',
      'updated r ${api.serverTime!.millisecondsSinceEpoch - 2000}',
      'updated r ${api.serverTime!.millisecondsSinceEpoch - 2000}',
      'confirm r F1',
    ]);
  });

  test(
    'ponowienie niepewnego, gdy wiadomość już powstała, niczego nie dubluje',
    () async {
      api
        ..confirmError = const RcNetworkException('zerwane po wykonaniu')
        ..searchError = const RcNetworkException('chwilowo bez sieci');
      final added = manager.add('r', _file('a.txt'));
      await settle();
      expect(task(added.id).phase, UploadPhase.uncertain);
      manager.retry(added.id);
      await settle();
      expect(task(added.id).phase, UploadPhase.done);
      expect(api.messages, hasLength(1));
      expect(api.calls.where((c) => c.startsWith('confirm')), hasLength(1));
    },
  );

  test('bez czasu serwera (web) szuka od najstarszej z najnowszych wiadomości', () async {
    api
      ..serverTime = null
      ..confirmError = const RcNetworkException('zerwane');
    // Odpowiedź w wątku: nie ma jej w historii osi, ale jest w zmianach pokoju.
    final added = manager.add('r', _file('a.txt'), threadId: 'T');
    await settle();
    expect(task(added.id).phase, UploadPhase.done);
    expect(api.calls, contains('history r'));
    expect(api.calls.where((c) => c.startsWith('confirm')), hasLength(1));
  });

  test('odmowa potwierdzenia: ponowienie wysyła plik od nowa', () async {
    api.confirmRefusal = const RcForbiddenException('brak prawa');
    final added = manager.add('r', _file('a.txt'));
    await settle();
    expect(task(added.id).phase, UploadPhase.failed);
    expect(task(added.id).error, isA<RcForbiddenException>());
    manager.retry(added.id);
    await settle();
    expect(task(added.id).phase, UploadPhase.done);
    expect(api.calls, [
      'upload r a.txt',
      'confirm r F1',
      'upload r a.txt',
      'confirm r F2',
    ]);
  });

  test(
    'przerwanie ponowienia niepewnej nie gubi pliku: bez drugiego przesłania',
    () async {
      api
        ..confirmRefusal = const RcNetworkException('nie doszło')
        ..searchError = const RcNetworkException('nadal bez sieci');
      final first = manager.add('r', _file('a.txt'));
      await settle();
      expect(task(first.id).phase, UploadPhase.uncertain);
      // Drugi plik pokoju jest w trakcie, więc ponowienie pierwszego czeka w kolejce.
      api.uploadGate = Completer<void>();
      manager.add('r', _file('b.txt'));
      await settle();
      expect(manager.retry(first.id), isTrue);
      expect(task(first.id).phase, UploadPhase.queued);
      expect(manager.cancel(first.id), isTrue);
      expect(manager.retry(first.id), isTrue);
      api.uploadGate!.complete();
      await settle();
      expect(task(first.id).phase, UploadPhase.done);
      expect(api.calls.where((c) => c == 'upload r a.txt'), hasLength(1));
      expect(
        api.calls.where((c) => c.startsWith('confirm r F1')),
        hasLength(2),
      );
      expect(
        api.messages.where((m) => m.files.single.id != 'F2'),
        hasLength(1),
      );
    },
  );

  for (final (name, error) in [
    (
      'nieczytelna odpowiedź 2xx',
      const RcApiException('nieoczekiwany kształt'),
    ),
    ('HTTP 500', const RcApiException('HTTP 500', statusCode: 500)),
    ('strona proxy z 200', const RcApiException('nie JSON', statusCode: 200)),
  ]) {
    test('$name przy potwierdzeniu to stan niepewny, nie odmowa', () async {
      // Wiadomość powstała, ale klient dostał błąd inny niż błąd sieci.
      api.confirmError = error;
      final added = manager.add('r', _file('a.txt'));
      await settle();
      expect(task(added.id).phase, UploadPhase.done);
      expect(api.messages, hasLength(1));
      expect(api.calls.where((c) => c.startsWith('upload')), hasLength(1));
    });
  }

  test('odmowa 4xx przy potwierdzeniu to błąd', () async {
    api.confirmRefusal = const RcApiException('HTTP 400', statusCode: 400);
    final added = manager.add('r', _file('a.txt'));
    await settle();
    expect(task(added.id).phase, UploadPhase.failed);
  });

  test(
    'web: początek szukania sprzed potwierdzenia, nie z chwili ponowienia',
    () async {
      api
        ..serverTime = null
        ..confirmError = const RcNetworkException('zerwane po wykonaniu')
        ..searchError = const RcNetworkException('chwilowo bez sieci');
      final added = manager.add('r', _file('a.txt'));
      await settle();
      expect(task(added.id).phase, UploadPhase.uncertain);
      // Zanim użytkownik ponowi, w pokoju przybywa 80 wiadomości.
      for (var i = 0; i < 80; i++) {
        final at = DateTime.utc(2026, 12, 22, 13, 0, 0, i);
        api.messages.add(
          Message(
            id: 'N$i',
            rid: 'r',
            text: '$i',
            ts: at,
            updatedAt: at,
            author: const UserRef(id: 'b', username: 'bob'),
          ),
        );
      }
      manager.retry(added.id);
      await settle();
      expect(task(added.id).phase, UploadPhase.done);
      expect(api.calls.where((c) => c.startsWith('confirm')), hasLength(1));
    },
  );

  test(
    'zmian więcej niż limit stron: nadal niepewne, bez drugiego potwierdzenia',
    () async {
      final endless = _EndlessChangesApi()
        ..confirmRefusal = const RcNetworkException('nie wiadomo');
      final manager = UploadManager(api: endless, settings: () => settings);
      addTearDown(manager.close);
      final added = manager.add('r', _file('a.txt'));
      await settle();
      final id = added.id;
      UploadTask current() => manager.tasks.firstWhere((t) => t.id == id);
      expect(current().phase, UploadPhase.uncertain);
      manager.retry(id);
      for (var i = 0; i < 5; i++) {
        await settle();
      }
      expect(current().phase, UploadPhase.uncertain);
      expect(endless.calls.where((c) => c.startsWith('confirm')), hasLength(1));
    },
  );

  test('postęp po wysyłaniu od nowa (po 429) nie stoi w miejscu', () async {
    final restart = _RestartingUploadApi();
    final manager = UploadManager(api: restart, settings: () => settings);
    addTearDown(manager.close);
    final sent = <int>[];
    final sub = manager.watch('r').listen((tasks) {
      for (final task in tasks) {
        if (task.phase == UploadPhase.uploading) sent.add(task.sent);
      }
    });
    manager.add('r', _file('a.txt'));
    await settle();
    await sub.cancel();
    expect(sent, containsAllInOrder([800, 100, 200]));
  });

  test('zakończone i odrzucone zadania nie trzymają treści pliku', () async {
    api.uploadError = const RcNetworkException('brak sieci');
    final failed = manager.add('r', _file('a.txt'));
    final rejected = manager.add('r', _file('b.txt', size: 1001));
    await settle();
    expect(task(failed.id).phase, UploadPhase.failed);
    expect(manager.holdsSource(failed.id), isTrue);
    expect(manager.holdsSource(rejected.id), isFalse);
    manager.retry(failed.id);
    await settle();
    expect(task(failed.id).phase, UploadPhase.done);
    expect(manager.holdsSource(failed.id), isFalse);
  });

  test('potwierdzenia nie da się przerwać', () async {
    api.confirmGate = Completer<void>();
    final added = manager.add('r', _file('a.txt'));
    await settle();
    expect(task(added.id).phase, UploadPhase.confirming);
    expect(manager.cancel(added.id), isFalse);
    api.confirmGate!.complete();
    await settle();
    expect(task(added.id).phase, UploadPhase.done);
  });

  group('powrót sieci i restart', () {
    late StreamController<RealtimeStatus> connection;
    late _PendingStore pending;
    late Directory dir;

    setUp(() async {
      connection = StreamController.broadcast(sync: true);
      pending = _PendingStore();
      dir = await Directory.systemTemp.createTemp('flutchat_upload');
    });

    tearDown(() async {
      await connection.close();
      await dir.delete(recursive: true);
    });

    UploadManager open() {
      final opened = UploadManager(
        api: api,
        settings: () => settings,
        newId: () => 'u${++ids}',
        connection: connection.stream,
        pending: pending,
      );
      addTearDown(opened.close);
      return opened;
    }

    Future<MediaSource> disk(String name, {int size = 10}) async {
      final file = File('${dir.path}/$name')
        ..writeAsBytesSync(List.filled(size, 7));
      return fileMediaSource(file.path);
    }

    // Plik z dysku czyta się prawdziwym wejściem-wyjściem: kilka obrotów pętli zdarzeń
    // nie zawsze wystarcza (pod obciążeniem test przechodził albo nie).
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 500 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    test(
      'wysyłka przerwana przez sieć rusza sama po powrocie połączenia',
      () async {
        final uploads = open();
        connection.add(RealtimeStatus.connected);
        api.uploadError = const RcNetworkException('brak sieci');
        final added = uploads.add('r', await disk('a.txt'));
        await until(() => uploads.tasks.single.phase == UploadPhase.failed);
        expect(uploads.tasks.single.phase, UploadPhase.failed);
        connection
          ..add(RealtimeStatus.connecting)
          ..add(RealtimeStatus.connected);
        await until(() => uploads.tasks.single.phase == UploadPhase.done);
        expect(uploads.tasks.single.phase, UploadPhase.done);
        expect(api.messages, hasLength(1));
        expect(pending.saved.containsKey(added.id), isFalse);
      },
    );

    test(
      'niepewne potwierdzenie po powrocie sieci nie tworzy drugiej wiadomości',
      () async {
        final uploads = open();
        connection.add(RealtimeStatus.connected);
        api
          ..confirmError = const RcNetworkException('zerwane po wykonaniu')
          ..searchError = const RcNetworkException('nadal bez sieci');
        uploads.add('r', _file('a.txt'));
        await settle();
        expect(uploads.tasks.single.phase, UploadPhase.uncertain);
        connection
          ..add(RealtimeStatus.connecting)
          ..add(RealtimeStatus.connected);
        await settle();
        expect(uploads.tasks.single.phase, UploadPhase.done);
        expect(api.messages, hasLength(1));
        expect(api.calls.where((c) => c.startsWith('confirm')), hasLength(1));
      },
    );

    test('odmowa serwera nie jest ponawiana sama', () async {
      final uploads = open();
      connection.add(RealtimeStatus.connected);
      api.uploadError = const RcApiException('za duży', statusCode: 413);
      uploads.add('r', _file('a.txt'));
      await settle();
      connection
        ..add(RealtimeStatus.connecting)
        ..add(RealtimeStatus.connected);
      await settle();
      expect(uploads.tasks.single.phase, UploadPhase.failed);
      expect(api.calls, ['upload r a.txt']);
    });

    test(
      'po restarcie wysyłka pliku z dysku wraca, gdy plik jeszcze jest',
      () async {
        final first = open();
        api.uploadError = const RcNetworkException('brak sieci');
        final a = await disk('a.txt');
        final b = await disk('b.txt');
        final kept = first.add('r', a, text: 'opis', threadId: 't');
        final gone = first.add('r', b);
        // Bajty w pamięci (web, schowek) nie przeżyją restartu.
        first.add('r', _file('c.txt'));
        expect(pending.saved.keys, {kept.id, gone.id});
        // Zamknięcie aplikacji w trakcie wysyłki.
        await first.close();
        await settle();
        expect(pending.saved.keys, {kept.id, gone.id});
        File('${dir.path}/b.txt').deleteSync();

        api
          ..uploadError = null
          ..calls.clear();
        final second = open();
        await until(() => second.tasks.any((t) => t.phase == UploadPhase.done));
        expect(second.tasks.map((t) => t.fileName), ['a.txt']);
        final restored = second.tasks.single;
        expect(restored.phase, UploadPhase.done);
        expect(api.calls, [
          'upload r a.txt',
          matches(RegExp(r'^confirm r F\d$')),
        ]);
        expect(api.messages.single.text, 'opis');
        expect(api.messages.single.threadId, 't');
        expect(pending.saved, isEmpty);
      },
    );

    test(
      'po restarcie przesłany, a niepotwierdzony plik najpierw jest szukany',
      () async {
        final first = open();
        api
          ..confirmError = const RcNetworkException('zerwane po wykonaniu')
          ..searchError = const RcNetworkException('bez sieci');
        first.add('r', await disk('a.txt'));
        await until(() => first.tasks.single.phase == UploadPhase.uncertain);
        expect(first.tasks.single.phase, UploadPhase.uncertain);
        expect(pending.saved.values.single['fileId'], 'F1');
        await first.close();

        api.calls.clear();
        final second = open();
        await until(() => second.tasks.any((t) => t.phase == UploadPhase.done));
        expect(second.tasks.single.phase, UploadPhase.done);
        expect(api.messages, hasLength(1));
        expect(api.calls, everyElement(startsWith('updated')));
      },
    );
  });

  group('UploadsCubit', () {
    test(
      'wyjście z pokoju nie przerywa wysyłki, nowy cubit ją widzi',
      () async {
        api.uploadGate = Completer<void>();
        final first = UploadsCubit(manager, 'r');
        first.add(
          [_file('a.txt'), _file('b.txt')],
          text: 'tekst',
          description: 'opis',
        );
        await settle();
        expect(first.state.map((t) => t.phase), [
          UploadPhase.uploading,
          UploadPhase.queued,
        ]);
        expect(first.state.first.text, 'tekst');
        expect(first.state.last.text, isNull);
        expect(first.state.last.description, isNull);
        await first.close();

        api.uploadGate!.complete();
        final again = UploadsCubit(manager, 'r');
        await settle();
        expect(again.state.map((t) => t.phase), everyElement(UploadPhase.done));
        expect(again.state, hasLength(2));
        again.dismissFinished();
        await settle();
        expect(again.state, isEmpty);
        await again.close();
      },
    );

    test('tekst dostaje pierwszy plik przyjęty przez zasady serwera', () async {
      final cubit = UploadsCubit(manager, 'r');
      final added = cubit.add(
        [_file('film.mov', size: 1001), _file('zdjecie.jpg'), _file('c.txt')],
        text: 'zobaczcie',
        description: 'opis',
      );
      expect(added.first.phase, UploadPhase.rejected);
      expect(added[1].text, 'zobaczcie');
      expect(added[1].description, 'opis');
      expect(added[2].text, isNull);
      await settle();
      expect(api.messages.map((m) => m.text), contains('zobaczcie'));
      await cubit.close();
    });

    test('oś pokoju i wątek widzą tylko swoje wysyłki', () async {
      final room = UploadsCubit(manager, 'r');
      final thread = UploadsCubit(manager, 'r', threadId: 'T');
      final other = UploadsCubit(manager, 'r2');
      room.add([_file('a.txt')]);
      thread.add([_file('b.txt')]);
      await settle();
      expect(room.state.map((t) => t.fileName), ['a.txt']);
      expect(thread.state.map((t) => t.fileName), ['b.txt']);
      expect(thread.state.single.threadId, 'T');
      expect(other.state, isEmpty);
      await room.close();
      await thread.close();
      await other.close();
    });

    test('rozmowa bezpośrednia stosuje FileUpload_Enabled_Direct', () async {
      settings = settings.withValue('FileUpload_Enabled_Direct', false);
      final dm = UploadsCubit(manager, 'd', direct: true);
      final added = dm.add([_file('a.txt')]);
      expect(added.single.rejection, UploadRejection.disabledInDirect);
      await dm.close();
    });
  });
}

/// Zmiany pokoju bez końca (zawsze kolejna strona) i bez wiadomości z plikiem.
class _EndlessChangesApi extends FakeUploadApi {
  @override
  Future<MessageChangesPage> updatedMessages(
    String rid, {
    required String cursor,
    int count = 100,
  }) async {
    calls.add('updated $rid $cursor');
    return (
      updated: const <Message>[],
      deleted: const <({String id, DateTime deletedAt})>[],
      next: '${int.parse(cursor) + 1}',
    );
  }
}

/// Wysyłka, którą klient HTTP zaczyna od nowa w połowie (np. po 429).
class _RestartingUploadApi extends FakeUploadApi {
  @override
  Future<UploadedFile> uploadMedia(
    String rid, {
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    calls.add('upload $rid $fileName');
    for (final sent in [400, 800, 100, 200, 300]) {
      onProgress?.call(sent, 1000);
      await Future<void>.delayed(Duration.zero);
    }
    return const UploadedFile(id: 'F1', url: '/file-upload/F1/a');
  }
}

class _PendingStore implements PendingUploadRepository {
  final saved = <String, Json>{};

  @override
  Future<Map<String, Json>> readPendingUploads() async => Map.of(saved);

  @override
  void savePendingUpload(String id, Json? upload) {
    if (upload == null) {
      saved.remove(id);
    } else {
      saved[id] = upload;
    }
  }
}
