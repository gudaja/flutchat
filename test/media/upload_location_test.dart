import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/media/file_media_source.dart';
import 'package:flutchat/src/media/location_scrubber.dart';
import 'package:flutchat/src/media/location_scrubber_io.dart';
import 'package:flutchat/src/media/location_scrubber_stub.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/media_fakes.dart';
import 'location/readers.dart';
import 'location/samples.dart';

/// Atrapa usuwania położenia: plik o nazwie z „gps” traci go (kopia z zerami), z „zly”
/// nie da się go oczyścić, reszta bez zmian.
final class _FakeScrubber implements LocationScrubber {
  final scrubbed = <String>[];
  Completer<void>? gate;
  Exception? error;

  @override
  Future<LocationScrubResult> scrub(MediaSource source) async {
    scrubbed.add(source.name);
    await gate?.future;
    if (error case final Exception e) throw e;
    if (source.name.contains('zly')) return const LocationNotRemoved('test');
    if (!source.name.contains('gps')) return const LocationKept();
    return LocationRemoved(
      BytesMediaSource(source.name, Uint8List(source.length)),
      const {LocationKind.exifGps},
      copyPath: '/tmp/kopia-${source.name}',
    );
  }
}

final class _FakeEncryption implements UploadEncryption {
  final prepared = <List<int>>[];

  @override
  Future<EncryptedUpload?> prepare(
    String rid, {
    required String name,
    required String mimeType,
    required int length,
    required Stream<List<int>> Function() read,
  }) async {
    final bytes = <int>[];
    await for (final chunk in read()) {
      bytes.addAll(chunk);
    }
    prepared.add(bytes);
    return null;
  }

  @override
  Future<UploadedFile> upload(
    String rid,
    EncryptedUpload upload, {
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) => throw UnimplementedError();

  @override
  Future<Message> confirm(
    String rid,
    EncryptedUpload upload,
    UploadedFile uploaded, {
    String? text,
    String? description,
    String? threadId,
  }) => throw UnimplementedError();
}

MediaSource _file(String name, {int size = 10}) =>
    BytesMediaSource(name, Uint8List(size)..fillRange(0, size, 7));

void main() {
  late FakeUploadApi api;
  late _FakeScrubber scrubber;
  late List<String?> released;
  var strip = true;
  var ids = 0;

  setUp(() {
    api = FakeUploadApi();
    scrubber = _FakeScrubber();
    released = [];
    strip = true;
    ids = 0;
  });

  UploadManager open({UploadEncryption? encryption}) {
    final manager = UploadManager(
      api: api,
      settings: () => const ServerSettings({
        'FileUpload_Enabled': true,
        'FileUpload_MaxFileSize': 100000,
      }),
      newId: () => 'u${++ids}',
      encryption: encryption,
      scrubber: scrubber,
      stripLocation: () async => strip,
      release: (path) async => released.add(path),
    );
    addTearDown(manager.close);
    return manager;
  }

  Future<void> settle() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test(
    'włączone: idzie kopia bez położenia, kopia znika po wysłaniu',
    () async {
      final manager = open();
      manager.add('r', _file('gps.jpg'));
      await settle();
      expect(manager.tasks.single.phase, UploadPhase.done);
      expect(api.uploadedBytes['F1'], everyElement(0), reason: 'kopia');
      expect(released, contains('/tmp/kopia-gps.jpg'));
    },
  );

  test('wyłączone: plik idzie bez zmian, bez przeglądania', () async {
    strip = false;
    final manager = open();
    manager.add('r', _file('gps.jpg'));
    await settle();
    expect(scrubber.scrubbed, isEmpty);
    expect(api.uploadedBytes['F1'], everyElement(7));
  });

  test('włączenie przed ponowieniem: ponowienie idzie bez położenia', () async {
    strip = false;
    api.uploadError = const RcNetworkException('brak sieci');
    final manager = open();
    final task = manager.add('r', _file('gps.jpg'));
    await settle();
    expect(manager.tasks.single.phase, UploadPhase.failed);
    strip = true;
    api.uploadError = null;
    manager.retry(task.id);
    await settle();
    expect(manager.tasks.single.phase, UploadPhase.done);
    expect(scrubber.scrubbed, ['gps.jpg']);
    expect(api.uploadedBytes.values.last, everyElement(0));
  });

  test(
    'ustawienie czytane przed każdym plikiem: zmiana od następnego',
    () async {
      final manager = open();
      manager.add('r', _file('gps1.jpg'));
      await settle();
      strip = false;
      manager.add('r', _file('gps2.jpg'));
      await settle();
      expect(scrubber.scrubbed, ['gps1.jpg']);
      expect(api.uploadedBytes['F1'], everyElement(0));
      expect(api.uploadedBytes['F2'], everyElement(7));
    },
  );

  test('pokój szyfrowany: szyfrowana jest kopia bez położenia', () async {
    final encryption = _FakeEncryption();
    final manager = open(encryption: encryption);
    manager.add('r', _file('gps.jpg'));
    await settle();
    expect(encryption.prepared.single, everyElement(0));
  });

  test(
    'położenia nie da się usunąć: nic nie idzie, potem świadomie oryginał',
    () async {
      final manager = open();
      final task = manager.add('r', _file('zly.jpg'));
      await settle();
      final stopped = manager.tasks.single;
      expect(stopped.phase, UploadPhase.failed);
      expect(stopped.locationProblem, isTrue);
      expect(api.calls, isEmpty);
      // Zwykłe ponowienie przegląda plik od nowa i znów staje.
      expect(manager.retry(task.id), isTrue);
      await settle();
      expect(manager.tasks.single.locationProblem, isTrue);
      expect(api.calls, isEmpty);
      expect(manager.sendWithLocation(task.id), isTrue);
      await settle();
      expect(manager.tasks.single.phase, UploadPhase.done);
      expect(manager.tasks.single.locationProblem, isFalse);
      expect(api.uploadedBytes['F1'], everyElement(7));
      expect(scrubber.scrubbed, ['zly.jpg', 'zly.jpg']);
    },
  );

  test('błąd przeglądania pliku też zatrzymuje wysyłkę', () async {
    scrubber.error = const FileSystemException('brak dostępu');
    final manager = open();
    manager.add('r', _file('gps.jpg'));
    await settle();
    expect(manager.tasks.single.locationProblem, isTrue);
    expect(api.calls, isEmpty);
    expect(manager.sendWithLocation('u2'), isFalse);
  });

  test(
    'w trakcie usuwania widać stan przygotowania; przerwanie sprząta kopię',
    () async {
      scrubber.gate = Completer();
      final manager = open();
      final task = manager.add('r', _file('gps.jpg'));
      await settle();
      expect(manager.tasks.single.phase, UploadPhase.uploading);
      expect(manager.tasks.single.preparing, isTrue);
      expect(manager.cancel(task.id), isTrue);
      scrubber.gate!.complete();
      await settle();
      expect(manager.tasks.single.phase, UploadPhase.cancelled);
      expect(api.calls, isEmpty);
      expect(released, contains('/tmp/kopia-gps.jpg'));
    },
  );

  test(
    'przerwanie po usunięciu: kopia usunięta, ponowienie przygotowuje od nowa',
    () async {
      api.uploadGate = Completer();
      final manager = open();
      final task = manager.add('r', _file('gps.jpg'));
      await settle();
      expect(manager.tasks.single.preparing, isFalse);
      manager.cancel(task.id);
      await settle();
      expect(released, contains('/tmp/kopia-gps.jpg'));
      api.uploadGate = null;
      manager.retry(task.id);
      await settle();
      expect(manager.tasks.single.phase, UploadPhase.done);
      expect(scrubber.scrubbed, hasLength(2));
      expect(api.uploadedBytes.values.last, everyElement(0));
    },
  );

  test('ponowienie po błędzie sieci używa tej samej kopii', () async {
    api.uploadError = const RcNetworkException('brak sieci');
    final manager = open();
    final task = manager.add('r', _file('gps.jpg'));
    await settle();
    expect(manager.tasks.single.phase, UploadPhase.failed);
    expect(manager.tasks.single.locationProblem, isFalse);
    manager.retry(task.id);
    await settle();
    expect(manager.tasks.single.phase, UploadPhase.done);
    expect(scrubber.scrubbed, hasLength(1));
    expect(api.uploadedBytes['F1'], everyElement(0));
  });

  test('usunięcie z listy i wylogowanie sprzątają kopię', () async {
    api.uploadError = const RcApiException('odmowa', statusCode: 400);
    final manager = open();
    final first = manager.add('r', _file('gps1.jpg'));
    await settle();
    expect(manager.tasks.single.phase, UploadPhase.failed);
    expect(released, isEmpty, reason: 'kopia czeka na ponowienie');
    expect(manager.dismiss(first.id), isTrue);
    expect(released, contains('/tmp/kopia-gps1.jpg'));
    api.uploadGate = Completer();
    manager.add('r', _file('gps2.jpg'));
    await settle();
    expect(manager.tasks.single.phase, UploadPhase.uploading);
    await manager.close();
    await manager.releaseAll();
    expect(released, contains('/tmp/kopia-gps2.jpg'));
  });

  group('na dysku (prawdziwe pliki, osobny wątek)', () {
    late Directory dir;
    late Directory temp;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('flutchat_location');
      temp = await Directory.systemTemp.createTemp('flutchat_location_tmp');
    });

    tearDown(() async {
      await dir.delete(recursive: true);
      await temp.delete(recursive: true);
    });

    Future<MediaSource> disk(String name, List<int> data) async {
      final file = File('${dir.path}/$name')..writeAsBytesSync(data);
      return fileMediaSource(file.path);
    }

    test('kopia w katalogu tymczasowym, oryginał nietknięty', () async {
      final original = richJpeg();
      final source = await disk('zdjęcie.jpg', original);
      final result = await IoLocationScrubber(root: temp).scrub(source);
      final removed = result as LocationRemoved;
      expect(removed.source.name, 'zdjęcie.jpg');
      expect(removed.kinds, contains(LocationKind.exifGps));
      final copy = File(removed.copyPath!);
      expect(copy.parent.parent.path, temp.path);
      expect(
        copy.parent.path.split(Platform.pathSeparator).last,
        startsWith('$cleanCopyPrefix$pid-'),
      );
      expect(File('${dir.path}/zdjęcie.jpg').readAsBytesSync(), original);
      final cleaned = copy.readAsBytesSync();
      expect(cleaned.length, original.length);
      expect(containsText(cleaned, 'Atlantyda'), isFalse);
      for (final base in exifBlocks(cleaned)) {
        expect(tiffTags(cleaned, base).containsKey(0x8825), isFalse);
      }
      final streamed = <int>[];
      await for (final chunk in removed.source.openRead()) {
        streamed.addAll(chunk);
      }
      expect(streamed, cleaned);
    });

    test('bez położenia i z położeniem nie do usunięcia: bez kopii', () async {
      final scrub = IoLocationScrubber(root: temp);
      expect(
        await scrub.scrub(await disk('a.jpg', fixture('plain.jpg'))),
        isA<LocationKept>(),
      );
      final broken = exifWithGps()..[3] = 43;
      expect(
        await scrub.scrub(
          await disk(
            'b.jpg',
            insertSegments(fixture('plain.jpg'), [exifSegment(broken)]),
          ),
        ),
        isA<LocationNotRemoved>(),
      );
      expect(temp.listSync(), isEmpty);
    });

    test('nie da się utworzyć katalogu kopii (brak miejsca): plik bez '
        'położenia idzie bez zmian, z położeniem nie idzie', () async {
      // Zwykły plik zamiast katalogu: tworzenie katalogu w nim zawodzi także dla roota.
      final blocked = File('${temp.path}/nie-katalog')..writeAsStringSync('x');
      final scrub = IoLocationScrubber(root: Directory(blocked.path));
      expect(
        await scrub.scrub(await disk('a.jpg', fixture('plain.jpg'))),
        isA<LocationKept>(),
      );
      await expectLater(
        scrub.scrub(await disk('b.jpg', richJpeg())),
        throwsA(isA<FileSystemException>()),
      );
    });

    test(
      'duży plik: zmiany na styku kawałków odczytu, film za zdjęciem',
      () async {
        // Film z położeniem zaczyna się tuż przed granicą 1 MB, więc pudełko „loci” wypada
        // na styku kawałków zapisu.
        final photo = insertSegments(fixture('plain.jpg'), [
          exifSegment(exifWithGps()),
        ]);
        final movie = fixture('gps.mp4');
        final loci = String.fromCharCodes(movie).indexOf('loci');
        final pad = 1024 * 1024 - photo.length - loci - 2;
        final data = concat([photo, List.filled(pad, 0), movie]);
        final result = await IoLocationScrubber(root: temp)
            .scrub(await disk('ruch.jpg', data));
        final copy = File((result as LocationRemoved).copyPath!)
            .readAsBytesSync();
        expect(copy.length, data.length);
        final moved = copy.sublist(copy.length - movie.length);
        expect(boxTypes(moved, ['moov', 'udta']), isNot(contains('loci')));
        expect(moved.sublist(0, loci - 4), movie.sublist(0, loci - 4));
      },
    );

    test('plik w pamięci (schowek): kopia w pamięci', () async {
      final result = await IoLocationScrubber(root: temp)
          .scrub(BytesMediaSource('wklejony.png', richPng()));
      final removed = result as LocationRemoved;
      expect(removed.copyPath, isNull);
      final out = <int>[];
      await for (final chunk in removed.source.openRead()) {
        out.addAll(chunk);
      }
      expect(containsText(Uint8List.fromList(out), 'Atlantyda'), isFalse);
    });

    test('sprzątanie kopii po wcześniejszych uruchomieniach', () async {
      Directory('${temp.path}/${cleanCopyPrefix}999999-a').createSync();
      Directory('${temp.path}/${cleanCopyPrefix}888-a').createSync();
      Directory('${temp.path}/$cleanCopyPrefix$pid-a').createSync();
      Directory('${temp.path}/flutchat-capture-zdjecie').createSync();
      final removed = await sweepCleanCopies(
        root: temp,
        isRunning: (p) => p == 888,
      );
      expect(removed, 1);
      expect(
        temp.listSync().map((e) => e.path.split(Platform.pathSeparator).last),
        unorderedEquals([
          '${cleanCopyPrefix}888-a',
          '$cleanCopyPrefix$pid-a',
          'flutchat-capture-zdjecie',
        ]),
      );
    });

    test(
      'kolejka z prawdziwym usuwaniem: wysłany plik bez położenia',
      () async {
        final manager = UploadManager(
          api: api,
          settings: () => const ServerSettings({
            'FileUpload_Enabled': true,
            'FileUpload_MaxFileSize': 100000,
          }),
          newId: () => 'u${++ids}',
          scrubber: IoLocationScrubber(root: temp),
          stripLocation: () async => true,
        );
        addTearDown(manager.close);
        final original = richJpeg();
        manager.add('r', await disk('a.jpg', original));
        for (
          var i = 0;
          i < 500 && manager.tasks.single.phase != UploadPhase.done;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(manager.tasks.single.phase, UploadPhase.done);
        final sent = Uint8List.fromList(api.uploadedBytes['F1']!);
        expect(sent.length, original.length);
        expect(containsText(sent, 'Atlantyda'), isFalse);
        expect(File('${dir.path}/a.jpg').readAsBytesSync(), original);
        for (var i = 0; i < 100 && temp.listSync().isNotEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(temp.listSync(), isEmpty, reason: 'kopia usunięta po wysłaniu');
      },
    );
  });

  group('MemoryLocationScrubber (przeglądarka)', () {
    Future<Uint8List> read(MediaSource source) async {
      final out = <int>[];
      await for (final chunk in source.openRead()) {
        out.addAll(chunk);
      }
      return Uint8List.fromList(out);
    }

    test('kopia w pamięci bez położenia, oryginał nietknięty', () async {
      final original = richJpeg();
      final before = Uint8List.fromList(original);
      final result = await MemoryLocationScrubber().scrub(
        BytesMediaSource('zdjecie.jpg', original, mimeType: 'image/jpeg'),
      );
      final removed = result as LocationRemoved;
      expect(removed.copyPath, isNull);
      expect(removed.source.mimeType, 'image/jpeg');
      final cleaned = await read(removed.source);
      expect(cleaned.length, original.length);
      expect(containsText(cleaned, 'Atlantyda'), isFalse);
      for (final base in exifBlocks(cleaned)) {
        expect(tiffTags(cleaned, base).containsKey(0x8825), isFalse);
      }
      expect(original, before);
    });

    test('bez położenia: bez kopii; nie do usunięcia: zatrzymanie', () async {
      final scrub = MemoryLocationScrubber();
      expect(
        await scrub.scrub(BytesMediaSource('a.jpg', fixture('plain.jpg'))),
        isA<LocationKept>(),
      );
      final broken = exifWithGps()..[3] = 43;
      expect(
        await scrub.scrub(
          BytesMediaSource(
            'b.jpg',
            insertSegments(fixture('plain.jpg'), [exifSegment(broken)]),
          ),
        ),
        isA<LocationNotRemoved>(),
      );
    });
  });
}
