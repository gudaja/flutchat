import 'dart:async';
import 'dart:typed_data';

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
