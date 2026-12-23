import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutchat/src/room/content/room_gallery.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

import '../helpers/media_fakes.dart';
import '../room/content/harness.dart';

/// SHA-256 napisu „abc” (wektor testowy FIPS 180-2).
const _abcSha256 =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

final _server = Uri.parse('https://chat.example.com');

final _encryption = <String, Object?>{
  'key': {
    'kty': 'oct',
    'k': base64Url
        .encode(List.generate(32, (i) => i * 7 % 256))
        .replaceAll('=', ''),
    'alg': 'A256CTR',
    'ext': true,
    'key_ops': ['encrypt', 'decrypt'],
  },
  'iv': base64.encode(List.generate(16, (i) => 255 - i)),
};

/// AES-CTR: zaszyfrowanie to to samo przekształcenie co odszyfrowanie.
Future<Uint8List> _encrypt(List<int> plain) async => decryptFileBytes(
  plain,
  (await attachmentSecret(Attachment(encryption: _encryption)))!,
);

Attachment _file(String name, {String? sha256 = _abcSha256}) => Attachment(
  type: 'file',
  title: name,
  titleLink: '/file-upload/F1/skrot',
  format: 'TXT',
  size: 3,
  encryption: _encryption,
  hashes: sha256 == null ? null : {'sha256': sha256},
);

Attachment _image({String? sha256}) => Attachment(
  type: 'file',
  title: 'zdjecie.png',
  titleLink: '/file-upload/F2/skrot',
  imageUrl: '/file-upload/F2/skrot',
  imageType: 'image/png',
  imageDimensions: const ImageDimensions(width: 64, height: 48),
  encryption: _encryption,
  hashes: sha256 == null ? null : {'sha256': sha256},
);

Attachment _audio() => Attachment(
  type: 'file',
  title: 'nagranie.ogg',
  titleLink: '/file-upload/A1/skrot',
  audioUrl: '/file-upload/A1/skrot',
  audioType: 'audio/ogg',
  encryption: _encryption,
  hashes: const {'sha256': _abcSha256},
);

/// Okno zapisu, które od razu „wybiera miejsce” i zbiera treść.
class _FakePicker extends FilePickerPlatform {
  final saved = <String, List<int>>{};

  @override
  bool get supportsSaveFileFromStream => true;

  @override
  Future<Uri?> saveFileFromStream({
    required String fileName,
    required Stream<Uint8List> data,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    void Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    final bytes = <int>[];
    // Jak wtyczka: błąd strumienia przerywa zapis i nowy plik znika.
    await for (final chunk in data) {
      bytes.addAll(chunk);
    }
    saved[fileName] = bytes;
    return Uri.file('/pobrane/$fileName');
  }
}

/// Odtwarzacz w pamięci: zapisuje otwarty adres.
final class _FakePlayback implements MediaPlayback {
  final opened = <Uri>[];
  final _status = ValueNotifier(const PlaybackStatus());

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Future<void> open(
    Uri url, {
    Map<String, String> headers = const {},
    bool play = true,
  }) async {
    opened.add(url);
    _status.value = const PlaybackStatus(playing: true);
  }

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setRate(double rate) async {}

  @override
  Widget video(BuildContext context) => const SizedBox.expand();

  @override
  Future<void> dispose() async {}
}

/// Prawdziwe operacje na plikach kończą się poza udawanym czasem testu: na zmianę czeka
/// na nie i przetwarza ich wyniki, aż [done] albo limit prób.
Future<void> _settleIo(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

void main() {
  late ContentHarness h;
  late _FakePicker picker;

  setUp(() {
    h = ContentHarness();
    picker = _FakePicker();
    FilePickerPlatform.instance = picker;
  });
  tearDown(() => h.close());

  group('pobranie pliku z pokoju szyfrowanego', () {
    testWidgets('zapisuje plik odszyfrowany, nie szyfrogram', (tester) async {
      final ciphertext = await _encrypt(utf8.encode('abc'));
      h.media.serve(
        _server.resolve('/file-upload/F1/skrot'),
        FakeMedia(ciphertext, contentType: 'application/octet-stream'),
      );
      await h.pump(tester, message(attachments: [_file('tajne.txt')]));
      expect(find.text('tajne.txt'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Pobierz'));
      await tester.pumpAndSettle();
      expect(utf8.decode(picker.saved['tajne.txt']!), 'abc');
      expect(find.text('Zapisano'), findsOneWidget);
    });

    testWidgets('inny skrót: nic nie zostaje zapisane, komunikat o podmianie', (
      tester,
    ) async {
      final ciphertext = await _encrypt(utf8.encode('abd'));
      h.media.serve(
        _server.resolve('/file-upload/F1/skrot'),
        FakeMedia(ciphertext, contentType: 'application/octet-stream'),
      );
      await h.pump(tester, message(attachments: [_file('tajne.txt')]));

      await tester.tap(find.bySemanticsLabel('Pobierz'));
      await tester.pumpAndSettle();
      expect(picker.saved, isEmpty);
      expect(
        find.text('Plik jest uszkodzony albo został podmieniony'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Pobierz'), findsOneWidget);
    });
  });

  group('obraz z pokoju szyfrowanego', () {
    testWidgets('w wiadomości odszyfrowany obraz, w galerii też', (
      tester,
    ) async {
      h.media.serve(
        _server.resolve('/file-upload/F2/skrot'),
        FakeMedia(
          await _encrypt(tinyPng),
          contentType: 'application/octet-stream',
        ),
      );
      await h.pump(tester, message(attachments: [_image()]));
      await loadImages(tester);
      final provider = tester
          .widgetList<Image>(find.byType(Image))
          .map((i) => i.image)
          .whereType<ResizeImage>()
          .single
          .imageProvider;
      expect((provider as ServerImage).encrypted, isNotNull);
      expect(find.text('Nie udało się wczytać obrazu.'), findsNothing);
    });

    testWidgets('podmieniony obraz: komunikat o podmianie zamiast obrazu', (
      tester,
    ) async {
      h.media.serve(
        _server.resolve('/file-upload/F2/skrot'),
        FakeMedia(
          await _encrypt(tinyPng),
          contentType: 'application/octet-stream',
        ),
      );
      await h.pump(tester, message(attachments: [_image(sha256: _abcSha256)]));
      await loadImages(tester);
      expect(
        find.text('Plik jest uszkodzony albo został podmieniony'),
        findsOneWidget,
      );
    });

    test('plik pokoju: z kluczem odszyfrowany, bez klucza bez obrazu', () {
      final media = h.account.media;
      const plain = RoomFile(
        id: 'f0',
        name: 'a.png',
        url: '/file-upload/f0/a.png',
      );
      const locked = RoomFile(
        id: 'f1',
        name: 'skrot',
        url: '/file-upload/f1/skrot',
        e2eContent: {'algorithm': 'rc.v1.aes-sha2', 'ciphertext': 'x'},
      );
      final open = RoomFile(
        id: 'f2',
        name: 'zdjecie.png',
        type: 'image/png',
        url: '/file-upload/f2/skrot',
        encryption: _encryption,
      );
      expect(roomFileImage(media, plain), isA<ServerImage>());
      expect(roomFileImage(media, locked), isNull);
      expect((roomFileImage(media, open)! as ServerImage).encrypted, isNotNull);
      final gallery = galleryImageOfFile(media, open);
      expect(gallery.secret, isNotNull);
      expect(galleryImageOfFile(media, plain).secret, isNull);
    });
  });

  group('dźwięk z pokoju szyfrowanego', () {
    late _FakePlayback player;

    setUp(() {
      player = _FakePlayback();
      mediaPlaybackFactory = ({required video}) => player;
    });
    tearDown(() => mediaPlaybackFactory = null);

    testWidgets('odtwarzacz dostaje odszyfrowany plik tymczasowy', (
      tester,
    ) async {
      h.media.serve(
        _server.resolve('/file-upload/A1/skrot'),
        FakeMedia(await _encrypt(utf8.encode('abc')), contentType: 'audio/ogg'),
      );
      await h.pump(tester, message(attachments: [_audio()]));
      await tester.tap(find.bySemanticsLabel('Odtwórz nagranie.ogg'));
      await _settleIo(tester, () => player.opened.isNotEmpty);
      final uri = player.opened.single;
      expect(uri.scheme, 'file');
      final file = File.fromUri(uri);
      expect(await tester.runAsync(file.readAsString), 'abc');

      // Zamknięcie odtwarzacza usuwa odszyfrowany plik.
      await tester.pumpWidget(const SizedBox());
      await _settleIo(tester, () => !file.existsSync());
      expect(file.existsSync(), isFalse);
    });

    testWidgets('podmieniony plik: komunikat, odtwarzacz nic nie otwiera', (
      tester,
    ) async {
      h.media.serve(
        _server.resolve('/file-upload/A1/skrot'),
        FakeMedia(await _encrypt(utf8.encode('abd')), contentType: 'audio/ogg'),
      );
      await h.pump(tester, message(attachments: [_audio()]));
      await tester.tap(find.bySemanticsLabel('Odtwórz nagranie.ogg'));
      await _settleIo(
        tester,
        () => find
            .text('Plik jest uszkodzony albo został podmieniony')
            .evaluate()
            .isNotEmpty,
      );
      expect(player.opened, isEmpty);
      expect(
        find.text('Plik jest uszkodzony albo został podmieniony'),
        findsOneWidget,
      );
    });
  });
}
