import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/share_in/share_inbox.dart';
import 'package:flutchat/src/share_in/shared_content.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/media_fakes.dart';
import 'share_fakes.dart';

void main() {
  late FakeShareSource source;
  late MemoryShareFiles files;
  var now = DateTime.utc(2026, 12, 24, 12);

  setUp(() {
    source = FakeShareSource();
    files = MemoryShareFiles();
    now = DateTime.utc(2026, 12, 24, 12);
  });

  ShareInbox inbox({AppLockController? lock}) {
    final inbox = ShareInbox(
      source: source,
      lock: lock,
      files: files,
      clock: () => now,
    );
    addTearDown(inbox.dispose);
    return inbox;
  }

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test(
    'zimny start: paczka z kanału czeka, pliki pod bezpieczną nazwą',
    () async {
      final batch = source.offer(
        files.batch(now, ['../../databases/konto.sqlite', 'IMG_1']),
      );
      final box = inbox();
      await settle();
      expect(box.next?.id, batch.id);
      expect(box.next!.files.map((f) => f.path), [
        '${batch.dir}/0/konto.sqlite',
        '${batch.dir}/1/IMG_1',
      ]);
      expect(files.files, {
        '${batch.dir}/0/konto.sqlite',
        '${batch.dir}/1/IMG_1',
      });
    },
  );

  test('kolejne paczki po sygnale z kanału, po kolei', () async {
    final box = inbox();
    await settle();
    expect(box.next, isNull);
    final first = source.offer(files.batch(now, [], text: 'a'), notify: true);
    final second = source.offer(files.batch(now, [], text: 'b'), notify: true);
    await settle();
    expect(box.take()?.id, first.id);
    expect(box.take()?.id, second.id);
    expect(box.take(), isNull);
  });

  test('paczka nieudanej zmiany nazwy: plik jako nieczytelny', () async {
    files.failRename = true;
    source.offer(files.batch(now, ['a.txt'], text: 'x'));
    final box = inbox();
    await settle();
    expect(box.next!.files, isEmpty);
    expect(box.next!.skipped, const [
      SkippedFile(ShareSkipReason.unreadable, name: 'a.txt'),
    ]);
  });

  test('przy blokadzie paczka czeka na odblokowanie (whenUnlocked)', () async {
    final pin = await PinHash.create('123456', iterations: 10);
    final lock = AppLockController(
      store: MemoryAppLockStore(AppLockRecord(pin: pin)),
      iterations: 10,
    );
    addTearDown(lock.dispose);
    source.offer(files.batch(now, [], text: 'tajne'));
    final box = inbox(lock: lock);
    await settle();
    // Zapis blokady jeszcze niewczytany: treść zakryta, paczka czeka.
    expect(box.next, isNull);
    await lock.load();
    expect(lock.isLocked, isTrue);
    await settle();
    expect(box.next, isNull);
    expect(await lock.unlock('123456'), isA<Unlocked>());
    await settle();
    expect(box.next?.text, 'tajne');
  });

  test('rezygnacja usuwa kopie paczki', () async {
    final batch = source.offer(files.batch(now, ['a.txt']));
    final box = inbox();
    await settle();
    final taken = box.take()!;
    await box.discard(taken);
    expect(files.dirs, isNot(contains(batch.dir)));
    expect(files.files, isEmpty);
  });

  group('kopie a wysyłki', () {
    late FakeUploadApi api;
    late UploadManager manager;
    var ids = 0;

    setUp(() {
      api = FakeUploadApi();
      ids = 0;
      manager = UploadManager(
        api: api,
        settings: () => const ServerSettings({'FileUpload_MaxFileSize': 100}),
        newId: () => 'u${++ids}',
      );
      addTearDown(manager.close);
    });

    MediaSource bytes(String name, int size) =>
        BytesMediaSource(name, Uint8List(size));

    test('kopie zostają do końca wysyłek, potem znikają', () async {
      final gate = api.uploadGate = Completer<void>();
      final batch = source.offer(files.batch(now, ['a.txt', 'b.txt']));
      final box = inbox();
      await settle();
      final taken = box.take()!;
      final a = manager.add('r1', bytes('a.txt', 10));
      final b = manager.add('r2', bytes('b.txt', 10));
      box.track(taken, [
        (manager: manager, rid: 'r1', taskId: a.id),
        (manager: manager, rid: 'r2', taskId: b.id),
      ]);
      await settle();
      expect(files.dirs, contains(batch.dir));
      // Sprzątanie po starcie też ich nie rusza, choć paczka jest stara.
      now = now.add(const Duration(days: 3));
      await box.sweep();
      expect(files.dirs, contains(batch.dir));
      gate.complete();
      await settle();
      expect(manager.tasks.map((t) => t.phase), [
        UploadPhase.done,
        UploadPhase.done,
      ]);
      await settle();
      expect(files.dirs, isNot(contains(batch.dir)));
    });

    test(
      'nieudana czeka na ponowienie; usunięta z listy zwalnia kopie',
      () async {
        api.uploadError = const RcNetworkException('brak sieci');
        final batch = source.offer(files.batch(now, ['a.txt']));
        final box = inbox();
        await settle();
        final taken = box.take()!;
        final a = manager.add('r1', bytes('a.txt', 10));
        box.track(taken, [(manager: manager, rid: 'r1', taskId: a.id)]);
        await settle();
        expect(manager.tasks.single.phase, UploadPhase.failed);
        expect(files.dirs, contains(batch.dir));
        manager.dismiss(a.id);
        await settle();
        expect(files.dirs, isNot(contains(batch.dir)));
      },
    );

    test(
      'plik ponad limit serwera: odrzucony od razu, kopie znikają',
      () async {
        final batch = source.offer(files.batch(now, ['duzy.bin']));
        final box = inbox();
        await settle();
        final taken = box.take()!;
        final big = manager.add('r1', bytes('duzy.bin', 101));
        expect(big.rejection, UploadRejection.tooLarge);
        box.track(taken, [(manager: manager, rid: 'r1', taskId: big.id)]);
        await settle();
        expect(files.dirs, isNot(contains(batch.dir)));
        expect(api.calls, isEmpty);
      },
    );

    test('bez wysyłek (sam tekst) kopie znikają od razu', () async {
      final batch = source.offer(files.batch(now, ['a.txt'], text: 'x'));
      final box = inbox();
      await settle();
      box.track(box.take()!, const []);
      await settle();
      expect(files.dirs, isNot(contains(batch.dir)));
    });
  });

  group('sprzątanie po starcie', () {
    test(
      'stare bez odwołań znikają; nowe, użyte i czekające zostają',
      () async {
        final old = files.batch(now.subtract(const Duration(days: 2)), ['a']);
        final referenced = files.batch(now.subtract(const Duration(days: 2)), [
          'b',
        ]);
        final fresh = files.batch(now.subtract(const Duration(hours: 1)), [
          'c',
        ]);
        files.dirs.add('${files.root}/obcy-katalog');
        final waiting = source.offer(
          files.batch(now.subtract(const Duration(days: 5)), ['d']),
        );
        final box = inbox();
        await settle();
        await box.sweep(keepPaths: {'${referenced.dir}/0/data'});
        expect(files.dirs, {referenced.dir, fresh.dir, waiting.dir});
        expect(files.dirs, isNot(contains(old.dir)));
      },
    );

    test(
      'kopia wysyłki sprzed restartu znika, gdy wysyłka się skończy',
      () async {
        final restored = files.batch(now.subtract(const Duration(hours: 1)), [
          'a',
        ]);
        final box = inbox();
        await settle();
        final path = '${restored.dir}/0/data';
        await box.sweep(keepPaths: {path});
        expect(files.dirs, contains(restored.dir));
        expect(box.hasReferenced, isTrue);
        // Wysyłka skończona: zapamiętanej już nie ma, a paczka jest młodsza niż keepFor.
        await box.sweep();
        expect(files.dirs, isNot(contains(restored.dir)));
        expect(box.hasReferenced, isFalse);
      },
    );

    test('bez kanału (inne platformy) nic nie robi', () async {
      final box = ShareInbox(files: files);
      addTearDown(box.dispose);
      files.batch(now.subtract(const Duration(days: 2)), ['a']);
      await box.sweep();
      expect(files.dirs, hasLength(1));
    });
  });

  test('odpowiedź kanału z błędem nie psuje skrzynki', () async {
    source.error = Exception('kanał');
    final box = inbox();
    await settle();
    expect(box.next, isNull);
    source.error = null;
    source.offer(files.batch(now, [], text: 'a'), notify: true);
    await settle();
    expect(box.next?.text, 'a');
  });
}
