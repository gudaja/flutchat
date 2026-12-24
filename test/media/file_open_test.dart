import 'dart:io';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/media/file_opener.dart';
import 'package:flutchat/src/media/temp_files_io.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';

/// Inna aplikacja telefonu: zapisuje, co i z jaką treścią dostała do otwarcia.
class _FakeOpener implements FileOpener {
  OpenOutcome outcome = OpenOutcome.opened;
  final opened = <String>[];
  final contents = <List<int>>[];
  final types = <String?>[];

  @override
  bool get opensFromCache => true;

  @override
  Future<OpenOutcome> open(String path, {String? mimeType}) async {
    opened.add(path);
    contents.add(File(path).readAsBytesSync());
    types.add(mimeType);
    return outcome;
  }
}

/// Otwieranie pobranych plików na telefonie (MED-06): plik idzie do własnego katalogu
/// w pamięci podręcznej aplikacji (`flutchat-open`, ścieżki dostawcy plików Androida)
/// pod oczyszczoną nazwą i stamtąd do innej aplikacji.
void main() {
  final pl = lookupAppLocalizations(const Locale('pl'));
  late FakeMediaClient client;
  late _FakeOpener opener;

  setUp(() {
    client = FakeMediaClient();
    opener = _FakeOpener();
  });
  tearDown(deleteOpenedFiles);

  FileDownload download(String name, {String? mimeType}) {
    const link = '/file-upload/f1/plik';
    client.serve(
      Uri.parse('https://chat.example.com$link'),
      FakeMedia(const [1, 2, 3], contentType: mimeType),
    );
    return FileDownload(
      media: testMedia(testSession(), client: client),
      link: link,
      fileName: name,
      mimeType: mimeType,
      opener: opener,
    );
  }

  String openDir() =>
      '${Directory.systemTemp.path}${Platform.pathSeparator}$openDirName';

  test('pobranie do pamięci aplikacji i otwarcie w innej aplikacji', () async {
    final d = download('raport.pdf', mimeType: 'application/pdf');
    expect(d.opensHere, isTrue);
    await d.openHere();
    expect(d.phase, DownloadPhase.done);
    final path = opener.opened.single;
    expect(path, startsWith(openDir()));
    expect(path, endsWith('${Platform.pathSeparator}raport.pdf'));
    expect(opener.contents.single, [1, 2, 3]);
    expect(opener.types.single, 'application/pdf');

    // Drugie dotknięcie otwiera już pobrany plik, bez pobierania od nowa.
    await d.openHere();
    expect(opener.opened, [path, path]);
    expect(downloadStatusText(pl, d), 'Zapisano');
  });

  test('nazwa od nadawcy: bez katalogów, znaków kierunku i kropek', () async {
    for (final (name, expected) in [
      ('../../shared_prefs/x.xml', '.._.._shared_prefs_x.xml'),
      ('zdjęcie\u202Egpj.txt', 'zdjęciegpj.txt'),
      (r'..\..\a.txt', '.._.._a.txt'),
      ('..', null),
    ]) {
      opener.opened.clear();
      final d = download(name);
      await d.openHere();
      final path = opener.opened.singleOrNull;
      if (expected == null) {
        // Nazwa „..” po oczyszczeniu jest pusta: plik dostaje nazwę zastępczą.
        expect(path, endsWith('${Platform.pathSeparator}file'), reason: name);
        continue;
      }
      expect(path, isNotNull, reason: name);
      expect(File(path!).parent.parent.path, openDir(), reason: name);
      expect(path.split(Platform.pathSeparator).last, expected, reason: name);
    }
  });

  test('programy tylko przez „Pobierz” (okno zapisu), nie „Otwórz”', () async {
    for (final name in [
      'instalator.apk',
      'faktura.pdf.exe',
      'zdjęcie\u202Eexe.jpg',
      'skrypt.sh',
    ]) {
      final d = download(name);
      if (!d.isProgram) {
        // RTL: wyświetla się „…gpj.exe”, a naprawdę to „.jpg”: nie program.
        expect(name, contains('\u202E'));
        continue;
      }
      expect(d.opensHere, isFalse, reason: name);
      await d.openHere();
      expect(opener.opened, isEmpty, reason: name);
    }
  });

  test('brak aplikacji: komunikat z „Pobierz”, błąd otwarcia osobno', () async {
    opener.outcome = OpenOutcome.noApp;
    final d = download('dane.xyz');
    await d.openHere();
    expect(d.noApp, isTrue);
    expect(downloadStatusText(pl, d), pl.contentFileNoApp);
    expect(pl.contentFileNoApp, contains('Pobierz'));

    opener.outcome = OpenOutcome.failed;
    await d.openHere();
    expect(d.noApp, isFalse);
    expect(downloadStatusText(pl, d), 'Nie udało się otworzyć pliku.');

    opener.outcome = OpenOutcome.opened;
    await d.openHere();
    expect(downloadStatusText(pl, d), 'Zapisano');
  });

  test('wylogowanie usuwa pobrane do otwarcia pliki', () async {
    final d = download('tajne.txt');
    await d.openHere();
    final path = opener.opened.single;
    expect(File(path).existsSync(), isTrue);
    await deleteOpenedFiles();
    expect(File(path).existsSync(), isFalse);
    expect(File(path).parent.existsSync(), isFalse);
  });

  test(
    'Android: katalog w cache aplikacji, z którego dostawca plików daje adresy',
    () {
      // Na Androidzie Directory.systemTemp to code_cache; dostawca (cache-path) go nie zna
      // i open_filex kończył się IllegalArgumentException przy każdym pliku.
      final paths = File('android/app/src/main/res/xml/flutchat_open_paths.xml')
          .readAsStringSync();
      expect(
        paths,
        contains('<cache-path name="open" path="flutchat-open/"/>'),
      );
      expect(
        openFilesRoot(
          os: 'android',
          systemTemp: '/data/user/0/io.github.gudaja.flutchat/code_cache',
        ),
        '/data/user/0/io.github.gudaja.flutchat/cache/flutchat-open',
      );
      expect(
        openFilesRoot(os: 'ios', systemTemp: '/k/tmp'),
        '/k/tmp/flutchat-open',
      );
    },
    testOn: '!windows',
  );

  group('kanał open_filex', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late List<Map<Object?, Object?>> calls;
    late String reply;

    setUp(() {
      calls = [];
      reply = '{"type":0,"message":"done"}';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('open_file'), (
            call,
          ) async {
            calls.add(call.arguments as Map<Object?, Object?>);
            return reply;
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('open_file'), null),
    );

    test('telefon: ścieżka i typ, wynik z odpowiedzi', () async {
      const opener = PlatformFileOpener(platform: TargetPlatform.android);
      expect(opener.opensFromCache, isTrue);
      expect(
        await opener.open('/c/flutchat-open/1-a/a.pdf', mimeType: 'x/y'),
        OpenOutcome.opened,
      );
      expect(calls.single['file_path'], '/c/flutchat-open/1-a/a.pdf');
      expect(calls.single['type'], 'x/y');
      reply = '{"type":-1,"message":"No APP found to open this file。"}';
      expect(await opener.open('/c/a.xyz'), OpenOutcome.noApp);
      reply = '{"type":-3,"message":"Permission denied"}';
      expect(await opener.open('/c/a.xyz'), OpenOutcome.failed);
    });

    test('komputer: nie przez open_filex (cmd /c start, xdg-open)', () {
      const opener = PlatformFileOpener(platform: TargetPlatform.windows);
      expect(opener.opensFromCache, isFalse);
    });
  });
}
