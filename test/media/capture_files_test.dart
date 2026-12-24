import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/media/capture_recovery.dart';
import 'package:flutchat/src/media/device_camera.dart';
import 'package:flutchat/src/media/device_camera_picker.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/temp_files_io.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/media_fakes.dart';

/// Systemowy aparat i galeria (`image_picker`) z gotowymi wynikami.
class _FakePicker extends Mock implements ImagePicker {
  XFile? photo;
  XFile? video;
  List<XFile> gallery = const [];
  LostDataResponse lost = LostDataResponse.empty();
  PlatformException? error;
  final calls = <String>[];

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    calls.add(
      'image ${source.name} metadata=$requestFullMetadata '
      'quality=$imageQuality width=$maxWidth',
    );
    if (error case final e?) throw e;
    return photo;
  }

  @override
  Future<XFile?> pickVideo({
    required ImageSource source,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    Duration? maxDuration,
  }) async {
    calls.add('video ${source.name}');
    if (error case final e?) throw e;
    return video;
  }

  @override
  Future<List<XFile>> pickMultipleMedia({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    calls.add('gallery metadata=$requestFullMetadata');
    if (error case final e?) throw e;
    return gallery;
  }

  @override
  Future<LostDataResponse> retrieveLostData() async => lost;
}

/// Aparat z wynikami do podania w teście.
class _FakeCamera implements DeviceCamera {
  List<MediaSource> lost = const [];

  @override
  bool get supported => true;

  @override
  Future<List<MediaSource>> capture(CaptureKind kind) async => const [];

  @override
  Future<List<MediaSource>> recoverLost() async => lost;
}

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('f43-test-'));
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  File write(String name, [List<int> bytes = const [1, 2, 3]]) =>
      File('${root.path}/$name')..writeAsBytesSync(bytes);

  group('pliki z aparatu', () {
    test('przeniesione do własnego katalogu i usuwane razem z nim', () async {
      final original = write('image_picker_123.jpg');
      final source = await adoptCapturedFile(
        original.path,
        name: 'IMG_20261224_101500.jpg',
        mimeType: 'image/jpeg',
        root: root,
      );
      expect(original.existsSync(), isFalse);
      expect(source, isA<DiskMediaSource>());
      final path = (source as DiskMediaSource).path;
      expect(source.name, 'IMG_20261224_101500.jpg');
      expect(source.length, 3);
      expect(isCapturedFile(path), isTrue);
      final dir = File(path).parent;
      await discardCapturedFile(path);
      expect(dir.existsSync(), isFalse);
    });

    test('zwykły plik użytkownika nie jest usuwany', () async {
      final own = write('raport.pdf');
      expect(isCapturedFile(own.path), isFalse);
      await discardCapturedFile(own.path);
      expect(own.existsSync(), isTrue);
    });

    test('sprzątanie przy starcie: tylko stare katalogi z aparatu', () async {
      final a = Directory('${root.path}/${captureTempPrefix}a')..createSync();
      final b = Directory('${root.path}/${captureTempPrefix}b')..createSync();
      final other = Directory('${root.path}/inny')..createSync();
      // Świeże mogą jeszcze czekać w kolejce wysyłek (wznowienie po restarcie).
      expect(await sweepCapturedFiles(root: root), 0);
      final removed = await sweepCapturedFiles(
        root: root,
        now: DateTime.now().add(const Duration(days: 8)),
      );
      expect(removed, 2);
      expect(a.existsSync() || b.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });
  });

  group('pliki do otwarcia', () {
    test('nazwa z katalogiem albo „..” jest odrzucana', () async {
      for (final name in ['../a.txt', r'a\b.txt', '..', 'a/b', '']) {
        await expectLater(
          createOpenTarget(name, root: root),
          throwsArgumentError,
          reason: name,
        );
      }
    });

    test('plik w katalogu flutchat-open z numerem procesu', () async {
      final path = await createOpenTarget('umowa.pdf', root: root);
      expect(path, startsWith('${root.path}/$openDirName/$pid-'));
      expect(path, endsWith('/umowa.pdf'));
      File(path).writeAsStringSync('x');
      expect(await deleteOpenedFiles(), 1);
      expect(File(path).existsSync(), isFalse);
    });

    test(
      'start: znika katalog zakończonego procesu, zostaje działającego',
      () async {
        final base = Directory('${root.path}/$openDirName')..createSync();
        final dead = Directory('${base.path}/999999-a')..createSync();
        final alive = Directory('${base.path}/4242-b')..createSync();
        final mine = Directory('${base.path}/$pid-c')..createSync();
        final removed = await sweepOpenedFiles(
          root: root,
          isRunning: (p) => p == 4242,
        );
        expect(removed, 1);
        expect(dead.existsSync(), isFalse);
        expect(alive.existsSync(), isTrue);
        expect(mine.existsSync(), isTrue);
      },
    );
  });

  group('aparat (image_picker)', () {
    late _FakePicker picker;
    late List<(String, String, String?)> adopted;

    ImagePickerCamera camera({
      TargetPlatform platform = TargetPlatform.android,
    }) => ImagePickerCamera(
      picker: picker,
      platform: platform,
      clock: () => DateTime(2026, 12, 24, 9, 5, 7),
      adopt: (path, name, mime) async {
        adopted.add((path, name, mime));
        return BytesMediaSource(name, Uint8List(1), mimeType: mime);
      },
    );

    setUp(() {
      picker = _FakePicker();
      adopted = [];
    });

    test(
      'zdjęcie bez zmian (bez kompresji) i bez pytania o całą bibliotekę',
      () async {
        picker.photo = XFile('/cache/scaled_abc.jpg', mimeType: 'image/jpeg');
        final files = await camera().capture(CaptureKind.photo);
        expect(picker.calls, [
          'image camera metadata=false quality=null width=null',
        ]);
        expect(files.single.name, 'IMG_20261224_090507.jpg');
        expect(adopted.single.$1, '/cache/scaled_abc.jpg');
      },
    );

    test('film z aparatu i kilka plików z galerii', () async {
      picker
        ..video = XFile('/cache/v.mp4')
        ..gallery = [
          // Na Androidzie image_picker kopiuje plik pod oryginalną nazwą.
          XFile('/cache/u1/wakacje.jpg'),
          // Znak odwracający kierunek: „gpj.exe” udawałby obraz.
          XFile('/cache/u2/zdj\u202Egpj.exe'),
          XFile(r'/cache/u3/..\..\klip.mov'),
        ];
      expect(
        (await camera().capture(CaptureKind.video)).single.name,
        'VID_20261224_090507.mp4',
      );
      final gallery = await camera().capture(CaptureKind.gallery);
      expect(gallery.map((f) => f.name), [
        'wakacje.jpg',
        'zdjgpj.exe',
        'klip.mov',
      ]);
      expect(picker.calls.last, 'gallery metadata=false');
    });

    test('odmowa dostępu i brak aparatu: własne wyjątki', () async {
      picker.error = PlatformException(code: 'camera_access_denied');
      await expectLater(
        camera().capture(CaptureKind.photo),
        throwsA(
          isA<CaptureDenied>().having((e) => e.kind, 'kind', CaptureKind.photo),
        ),
      );
      picker.error = PlatformException(code: 'photo_access_denied');
      await expectLater(
        camera().capture(CaptureKind.gallery),
        throwsA(isA<CaptureDenied>()),
      );
      picker.error = PlatformException(code: 'no_available_camera');
      await expectLater(
        camera().capture(CaptureKind.video),
        throwsA(isA<CaptureUnavailable>()),
      );
    });

    test('komputer: bez aparatu, nic nie woła', () async {
      final desktop = camera(platform: TargetPlatform.linux);
      expect(desktop.supported, isFalse);
      expect(await desktop.capture(CaptureKind.photo), isEmpty);
      expect(await desktop.recoverLost(), isEmpty);
      expect(picker.calls, isEmpty);
    });

    test('Android: zdjęcie odzyskane po zamknięciu aplikacji', () async {
      picker.lost = LostDataResponse(
        file: XFile('/cache/lost.jpg'),
        type: RetrieveType.image,
      );
      final files = await camera().recoverLost();
      expect(files.single.name, 'IMG_20261224_090507.jpg');
      expect(await camera(platform: TargetPlatform.iOS).recoverLost(), isEmpty);
    });
  });

  group('odzyskanie do właściwego pola', () {
    late SharedPreferences prefs;
    late _FakeCamera camera;
    late List<String?> discarded;
    const target = CaptureTarget(accountKey: 'k1', rid: 'r1', threadId: 't1');

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      camera = _FakeCamera();
      discarded = [];
    });

    CaptureRecovery recovery() => CaptureRecovery(
      prefs: prefs,
      camera: camera,
      discard: (path) async => discarded.add(path),
    );

    test('zapisane pole dostaje odzyskane zdjęcie, inne nie', () async {
      await recovery().remember(target);
      camera.lost = [BytesMediaSource('IMG.jpg', Uint8List(1))];
      final r = recovery();
      var changes = 0;
      r.addListener(() => changes++);
      await r.recover();
      expect(r.pending?.target, target);
      expect(changes, 1);
      expect(prefs.getKeys(), isEmpty, reason: 'zapis pola znika po odczycie');
      expect(
        r.take(const CaptureTarget(accountKey: 'k1', rid: 'r1')),
        isNull,
        reason: 'pokój bez wątku to inne pole',
      );
      expect(
        r.take(
          const CaptureTarget(accountKey: 'k2', rid: 'r1', threadId: 't1'),
        ),
        isNull,
        reason: 'inne konto',
      );
      expect(r.take(target)!.single.name, 'IMG.jpg');
      expect(r.pending, isNull);
      expect(r.take(target), isNull, reason: 'tylko raz');
    });

    test('bez zapisanego pola zdjęcie jest usuwane, a nie wysyłane', () async {
      camera.lost = [_DiskFile('/tmp/flutchat-capture-x/IMG.jpg')];
      final r = recovery();
      await r.recover();
      expect(r.pending, isNull);
      expect(discarded, ['/tmp/flutchat-capture-x/IMG.jpg']);
    });

    test('po zwykłym powrocie z aparatu zapis znika', () async {
      final r = recovery();
      await r.remember(target);
      expect(jsonDecode(prefs.getString('aparat.otwarty_z')!), target.toJson());
      await r.forget();
      await r.recover();
      expect(r.pending, isNull);
    });
  });

  group('kolejka wysyłek zwalnia pliki z aparatu', () {
    late FakeUploadApi api;
    late List<String?> released;
    late UploadManager manager;

    setUp(() {
      api = FakeUploadApi();
      released = [];
      manager = UploadManager(
        api: api,
        settings: () => const ServerSettings({
          'FileUpload_Enabled': true,
          'FileUpload_MaxFileSize': 1000,
        }),
        release: (path) async => released.add(path),
      );
    });
    tearDown(() => manager.close());

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('po wysłaniu i po usunięciu z listy, nie wcześniej', () async {
      final sent = manager.add('r', _DiskFile('/c/flutchat-capture-1/a.jpg'));
      await settle();
      expect(manager.tasks.single.phase, UploadPhase.done);
      expect(released, ['/c/flutchat-capture-1/a.jpg']);

      api.uploadError = const RcNetworkException('sieć');
      final failed = manager.add('r', _DiskFile('/c/flutchat-capture-2/b.jpg'));
      await settle();
      expect(manager.tasks.last.phase, UploadPhase.failed);
      expect(
        released,
        hasLength(1),
        reason: '„Ponów” jeszcze potrzebuje pliku',
      );
      manager.dismiss(failed.id);
      await settle();
      expect(released.last, '/c/flutchat-capture-2/b.jpg');
      expect(sent.id, isNot(failed.id));
    });

    test('wylogowanie usuwa zdjęcie czekające w kolejce', () async {
      api.uploadError = const RcNetworkException('sieć');
      manager.add('r', _DiskFile('/c/flutchat-capture-3/c.jpg'));
      await settle();
      expect(manager.tasks.single.phase, UploadPhase.failed);
      expect(released, isEmpty);
      await manager.close();
      await manager.releaseAll();
      expect(released, ['/c/flutchat-capture-3/c.jpg']);
    });
  });
}

/// Plik z dysku bez dysku (treść w pamięci).
final class _DiskFile implements DiskMediaSource {
  _DiskFile(this.path);

  @override
  final String path;

  @override
  String get name => path.split('/').last;

  @override
  int get length => 3;

  @override
  String? get mimeType => null;

  @override
  Stream<List<int>> openRead() => Stream.value(const [1, 2, 3]);
}
