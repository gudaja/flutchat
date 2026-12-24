import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutchat/src/media/server_image.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../helpers/media_fakes.dart';
import 'harness.dart';

/// Okno zapisu, które od razu „wybiera miejsce” i zbiera treść.
class _FakePicker extends FilePickerPlatform {
  final saved = <String, List<int>>{};

  /// Gdy ustawione, zapis czeka na nie przed czytaniem treści.
  Completer<void>? gate;
  bool cancelDialog = false;

  /// Nazwa, którą użytkownik wpisał w oknie zapisu zamiast proponowanej.
  String? renameTo;

  /// Miejsce zwracane zamiast pliku w `/pobrane`.
  Uri? returns;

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
    if (cancelDialog) return null;
    final bytes = <int>[];
    await for (final chunk in data) {
      bytes.addAll(chunk);
      await gate?.future;
    }
    final name = renameTo ?? fileName;
    saved[name] = bytes;
    return returns ?? Uri.file('/pobrane/$name');
  }
}

final _server = Uri.parse('https://chat.example.com');

void main() {
  late ContentHarness h;
  late _FakePicker picker;

  setUp(() {
    h = ContentHarness();
    picker = _FakePicker();
    FilePickerPlatform.instance = picker;
  });
  tearDown(() => h.close());

  group('obraz', () {
    testWidgets(
      'miejsce ma wymiary z serwera, zanim i po tym, jak obraz przyjdzie',
      (tester) async {
        h.media.serve(
          _server.resolve('/file-upload/F1/zdjecie.png'),
          FakeMedia(tinyPng),
        );
        final m = fixtureMessage('att-image');
        final image = message(
          attachments: [
            imageAttachment(preview: m.attachments.single.imagePreview),
          ],
        );
        await h.pump(tester, image);

        final box = find.byType(AttachmentImageBox);
        expect(tester.getSize(box), const Size(64, 48));
        // Rozmyty podgląd z `image_preview` do czasu pobrania.
        expect(find.byType(ImageFiltered), findsOneWidget);
        final before = tester.getRect(find.byType(Scaffold));

        await loadImages(tester);

        expect(tester.getSize(box), const Size(64, 48));
        expect(tester.getRect(find.byType(Scaffold)), before);
        final resized = tester
            .widgetList<Image>(find.byType(Image))
            .map((i) => i.image)
            .whereType<ResizeImage>()
            .single;
        // Dekodowany do pola miniatury w gęstości co najmniej 2, nie w pełnym rozmiarze.
        expect((resized.width, resized.height), (128, 96));
        expect(resized.policy, ResizeImagePolicy.fit);
        final server = resized.imageProvider as ServerImage;
        expect(server.url.path, '/file-upload/F1/zdjecie.png');
      },
    );

    testWidgets('duże i dziwne wymiary mieszczą się w granicach motywu', (
      tester,
    ) async {
      final m = RcMetrics.desktop();
      Future<Size> sizeOf(double? w, double? h2, {double width = 600}) async {
        await h.pump(
          tester,
          message(
            attachments: [imageAttachment(width: w, height: h2)],
          ),
          width: width,
        );
        return tester.getSize(find.byType(AttachmentImageBox));
      }

      expect(
        await sizeOf(4000, 100),
        Size(m.attachmentImageMaxWidth, 100 * m.attachmentImageMaxWidth / 4000),
      );
      expect(
        await sizeOf(100, 4000),
        Size(
          100 * m.attachmentImageMaxHeight / 4000,
          m.attachmentImageMaxHeight,
        ),
      );
      // Bez wymiarów i z wymiarami niedodatnimi: kwadrat zastępczy.
      final square = Size.square(m.attachmentImageFallback);
      expect(await sizeOf(null, null), square);
      expect(await sizeOf(-5, 0), square);
      // Wąskie okno: obraz nie wychodzi poza treść.
      final narrow = await sizeOf(480, 360, width: 200);
      expect(narrow.width, lessThanOrEqualTo(200 - 16));
      expect(tester.takeException(), isNull);
    });

    testWidgets('błąd pobrania: komunikat i ponowienie bez zmiany wysokości', (
      tester,
    ) async {
      final url = _server.resolve('/file-upload/F1/zdjecie.png');
      h.media.serve(
        url,
        const RcApiException('GET: HTTP 503', statusCode: 503),
      );
      await h.pump(tester, message(attachments: [imageAttachment()]));
      await loadImages(tester);
      final box = find.byType(AttachmentImageBox);

      expect(find.text('Nie udało się wczytać obrazu.'), findsOneWidget);
      expect(tester.getSize(box), const Size(64, 48));

      h.media.serve(url, FakeMedia(tinyPng));
      // Nieudany obraz znika z pamięci obrazów, więc `loadImages` też go pobiera:
      // liczą się żądania od dotknięcia.
      int requests() => h.media.requests.where((u) => u == url).length;
      final before = requests();
      await tester.tap(find.text('Wczytaj ponownie'));
      await tester.pump();
      expect(requests(), before + 1);
      await loadImages(tester);

      expect(find.text('Nie udało się wczytać obrazu.'), findsNothing);
      expect(requests(), before + 1);
      expect(tester.getSize(box), const Size(64, 48));
    });

    testWidgets('SVG rysuje się, a niebezpieczne SVG to plik bez podglądu', (
      tester,
    ) async {
      const svg =
          '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="48"> '
          '<rect width="64" height="48" fill="#f00"/>';
      h.media
        ..serve(
          _server.resolve('/file-upload/F1/dobry.svg'),
          FakeMedia(utf8.encode('$svg</svg>'), contentType: 'image/svg+xml'),
        )
        ..serve(
          _server.resolve('/file-upload/F1/zly.svg'),
          FakeMedia(
            utf8.encode('$svg<image href="https://example.com/x.png"/></svg>'),
            contentType: 'image/svg+xml',
          ),
        );
      // Rysowanie SVG kończy się w prawdziwym czasie, także gdy zaczęło się przy budowie.
      await tester.runAsync(() async {
        await h.pump(
          tester,
          message(
            attachments: [
              imageAttachment(name: 'dobry.svg'),
              imageAttachment(name: 'zly.svg'),
            ],
          ),
        );
        for (var i = 0; i < 50; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();

      expect(find.text('Nie udało się wczytać obrazu.'), findsNothing);
      expect(find.text('Wczytaj ponownie'), findsNothing);
      // Nazwa w nagłówku załącznika i w miejscu obrazu.
      expect(find.text('zly.svg'), findsNWidgets(2));
      expect(find.text('Podgląd niedostępny'), findsOneWidget);
      final painted = tester
          .widgetList<RawImage>(find.byType(RawImage))
          .where((image) => image.image != null);
      expect(painted, hasLength(1));
    });

    testWidgets('czytnik ekranu czyta opis obrazu', (tester) async {
      final handle = tester.ensureSemantics();
      await h.pump(tester, fixtureMessage('att-image'));

      expect(
        find.bySemanticsLabel('Obraz: Obrazek z *opisem*'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('zwijanie chowa obraz, wiersz tytułu zostaje', (tester) async {
      await h.pump(tester, fixtureMessage('att-image'));
      expect(find.byType(AttachmentImageBox), findsOneWidget);
      expect(find.text('img.png'), findsOneWidget);
      expect(find.text('446 B'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Zwiń'));
      await tester.pumpAndSettle();

      expect(find.byType(AttachmentImageBox), findsNothing);
      expect(find.text('img.png'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Rozwiń'));
      await tester.pumpAndSettle();
      expect(find.byType(AttachmentImageBox), findsOneWidget);
    });

    testWidgets('po zmianie załącznika pobiera się nowy plik', (tester) async {
      h.media
        ..serve(_server.resolve('/file-upload/F1/a.png'), FakeMedia([1]))
        ..serve(_server.resolve('/file-upload/F1/b.png'), FakeMedia([2]));
      await h.pump(
        tester,
        message(attachments: [imageAttachment(name: 'a.png')]),
      );
      await h.pump(
        tester,
        message(attachments: [imageAttachment(name: 'b.png')]),
      );

      await tester.tap(find.bySemanticsLabel('Pobierz'));
      await tester.pumpAndSettle();

      expect(picker.saved, {
        'b.png': [2],
      });
    });

    testWidgets('załącznik z collapsed zaczyna zwinięty', (tester) async {
      await h.pump(
        tester,
        message(attachments: [imageAttachment().copyWith(collapsed: true)]),
      );
      expect(find.byType(AttachmentImageBox), findsNothing);
      expect(find.text('zdjecie.png'), findsOneWidget);
    });
  });

  group('podgląd pełnoekranowy', () {
    final two = message(
      attachments: [
        imageAttachment(name: 'pierwszy.png'),
        imageAttachment(name: 'drugi.png'),
      ],
    );

    testWidgets('dotknięcie otwiera, strzałki zmieniają obraz, Esc zamyka', (
      tester,
    ) async {
      await h.pump(tester, two);

      await tester.tap(find.byType(AttachmentImageBox).last);
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsOneWidget);
      expect(find.text('drugi.png · 2 z 2'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('drugi.png · 2 z 2'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('pierwszy.png · 1 z 2'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsNothing);
    });

    testWidgets('przyciski poprzedni/następny i zamknięcie', (tester) async {
      await h.pump(tester, two);
      await tester.tap(find.byType(AttachmentImageBox).first);
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Następny obraz'));
      await tester.pumpAndSettle();
      expect(find.text('drugi.png · 2 z 2'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Zamknij'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsNothing);
    });

    testWidgets('klawiatura: Tab do obrazu i Enter otwiera podgląd', (
      tester,
    ) async {
      await h.pump(tester, message(attachments: [imageAttachment()]));
      for (
        var i = 0;
        i < 6 && find.byType(ImageViewer).evaluate().isEmpty;
        i++
      ) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused != null &&
            find
                .ancestor(
                  of: find.byElementPredicate((e) => e == focused),
                  matching: find.byType(AttachmentImageBox),
                )
                .evaluate()
                .isNotEmpty) {
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
        }
      }
      expect(find.byType(ImageViewer), findsOneWidget);
    });

    testWidgets('klawisze + i 0 powiększają i przywracają', (tester) async {
      await h.pump(tester, message(attachments: [imageAttachment()]));
      await tester.tap(find.byType(AttachmentImageBox));
      await tester.pumpAndSettle();
      final viewer = find.byType(InteractiveViewer);
      double scale() => tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!
          .value
          .getMaxScaleOnAxis();

      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.pump();
      expect(scale(), greaterThan(1));

      await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
      await tester.pump();
      expect(scale(), 1);
    });

    testWidgets('pobranie oryginału z podglądu', (tester) async {
      h.media.serve(
        _server.resolve('/file-upload/F1/zdjecie.png'),
        FakeMedia(tinyPng),
      );
      await h.pump(tester, message(attachments: [imageAttachment()]));
      await tester.tap(find.byType(AttachmentImageBox));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(ImageViewer),
          matching: find.bySemanticsLabel('Pobierz'),
        ),
      );
      await tester.pumpAndSettle();

      expect(picker.saved['zdjecie.png'], tinyPng);
      expect(find.text('Zapisano'), findsOneWidget);
    });
    testWidgets('inny obraz i zamknięcie podglądu nie przerywają pobierania', (
      tester,
    ) async {
      h.media
        ..serve(
          _server.resolve('/file-upload/F1/pierwszy.png'),
          FakeMedia(List.filled(14, 1)),
        )
        ..chunkSize = 7;
      picker.gate = Completer();
      await h.pump(tester, two);
      await tester.tap(find.byType(AttachmentImageBox).first);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(ImageViewer),
          matching: find.bySemanticsLabel('Pobierz'),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      // Kafelek tego obrazu pokazuje trwające pobieranie.
      expect(find.text('Pobieranie… 50%'), findsOneWidget);

      picker.gate!.complete();
      await tester.pumpAndSettle();
      expect(picker.saved['pierwszy.png'], List.filled(14, 1));
    });
  });

  group('plik', () {
    testWidgets('nazwa, rozmiar i format; pobranie z postępem', (tester) async {
      final m = fixtureMessage('att-file');
      final link = _server.resolve(m.attachments.single.titleLink!);
      h.media
        ..serve(link, FakeMedia(List.filled(14, 65)))
        ..chunkSize = 7;
      picker.gate = Completer();
      await h.pump(tester, m);
      final card = find.byType(FileCard);
      final height = tester.getSize(card).height;

      expect(find.text('notatka.txt'), findsOneWidget);
      expect(find.text('14 B · TXT'), findsOneWidget);
      expect(find.text('Plik tekstowy'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Pobierz'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Pobieranie… 50%'), findsOneWidget);
      expect(find.bySemanticsLabel('Przerwij pobieranie'), findsOneWidget);
      expect(tester.getSize(card).height, height);

      picker.gate!.complete();
      await tester.pumpAndSettle();
      expect(picker.saved['notatka.txt'], List.filled(14, 65));
      expect(find.text('Zapisano'), findsOneWidget);
      expect(tester.getSize(card).height, height);
    });

    testWidgets('pobieranie trwa, gdy kafelek zniknie z ekranu', (
      tester,
    ) async {
      final m = fixtureMessage('att-file');
      h.media
        ..serve(
          _server.resolve(m.attachments.single.titleLink!),
          FakeMedia(List.filled(14, 65)),
        )
        ..chunkSize = 7;
      picker.gate = Completer();
      await h.pump(tester, m);
      await tester.tap(find.bySemanticsLabel('Pobierz'));
      await tester.pump();
      await tester.pump();

      // Lista usuwa kafelek przewinięty poza ekran, a po powrocie tworzy go od nowa.
      await h.pump(tester, message(text: 'inna'));
      await h.pump(tester, m);
      expect(find.text('Pobieranie… 50%'), findsOneWidget);
      expect(find.bySemanticsLabel('Przerwij pobieranie'), findsOneWidget);

      picker.gate!.complete();
      await tester.pumpAndSettle();
      expect(picker.saved['notatka.txt'], List.filled(14, 65));
      expect(find.text('Zapisano'), findsOneWidget);
    });

    group('po zapisie', () {
      final launched = <String>[];
      var opens = true;

      setUp(() {
        launched.clear();
        opens = true;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/url_launcher'),
              (call) async {
                launched.add((call.arguments as Map)['url'] as String);
                return opens;
              },
            );
      });
      tearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/url_launcher'),
              null,
            ),
      );

      Future<void> download(WidgetTester tester, {String? name}) async {
        final m = fixtureMessage('att-file');
        final attachment = m.attachments.single;
        h.media.serve(
          _server.resolve(attachment.titleLink!),
          FakeMedia(List.filled(14, 65)),
        );
        await h.pump(
          tester,
          m.copyWith(
            attachments: [attachment.copyWith(title: name ?? attachment.title)],
          ),
        );
        await tester.tap(find.bySemanticsLabel('Pobierz'));
        await tester.pumpAndSettle();
      }

      testWidgets('na komputerze: otwórz plik i pokaż w folderze', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await download(tester);
        expect(find.text('Zapisano'), findsOneWidget);
        expect(find.bySemanticsLabel('Pobierz'), findsNothing);

        await tester.tap(find.bySemanticsLabel('Otwórz plik'));
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('Pokaż w folderze'));
        await tester.pump();
        expect(launched, ['file:///pobrane/notatka.txt', 'file:///pobrane/']);
        debugDefaultTargetPlatformOverride = null;
      });

      // MED-06: na telefonie zapisany plik otwiera open_filex (na Androidzie adres
      // content:// z dostawcy aplikacji), a nie url_launcher z adresem file://.
      testWidgets('na telefonie tylko otwórz; błąd otwarcia widać', (
        tester,
      ) async {
        final opened = <Object?>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('open_file'), (
              call,
            ) async {
              opened.add((call.arguments as Map)['file_path']);
              return '{"type":-4,"message":"błąd"}';
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(const MethodChannel('open_file'), null),
        );
        await download(tester);
        expect(find.bySemanticsLabel('Pokaż w folderze'), findsNothing);
        await tester.tap(find.bySemanticsLabel('Otwórz plik'));
        await tester.pumpAndSettle();
        expect(opened, ['/pobrane/notatka.txt']);
        expect(launched, isEmpty);
        expect(find.text('Nie udało się otworzyć pliku.'), findsOneWidget);
      });

      // Android (f28): `file_picker` zwraca samą ścieżkę z adresu dokumentu SAF (bez
      // schematu i dostawcy), której nie da się otworzyć. „Otwórz plik” pobiera wtedy
      // plik od nowa do pamięci aplikacji (MED-06, test/media/file_open_test.dart),
      // a nie otwiera ścieżki SAF.
      testWidgets(
        'miejsce zapisu bez schematu: zapisano, otwarcie z pamięci aplikacji',
        (tester) async {
          picker.returns = Uri.parse('/document/primary:Download/notatka.txt');
          await download(tester);
          expect(find.text('Zapisano'), findsOneWidget);
          expect(find.bySemanticsLabel('Otwórz plik'), findsOneWidget);
          expect(find.bySemanticsLabel('Pobierz'), findsOneWidget);
          expect(launched, isEmpty);
        },
      );

      testWidgets('program: bez „Otwórz”, tylko folder i ostrzeżenie', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await download(tester, name: 'instalator.EXE');
        expect(find.bySemanticsLabel('Otwórz plik'), findsNothing);
        expect(find.bySemanticsLabel('Pokaż w folderze'), findsOneWidget);
        expect(
          find.text('Zapisano. To program, uruchamiaj ostrożnie.'),
          findsOneWidget,
        );
        debugDefaultTargetPlatformOverride = null;
      });

      // Windows zapisuje „a.exe.” i „a.exe ” jako „a.exe”.
      for (final name in ['instalator.exe.', 'instalator.exe ', 'a.Exe. .']) {
        testWidgets('program mimo końcowej kropki albo spacji: „$name”', (
          tester,
        ) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.windows;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          await download(tester, name: name);
          expect(find.bySemanticsLabel('Otwórz plik'), findsNothing);
          expect(
            find.text('Zapisano. To program, uruchamiaj ostrożnie.'),
            findsOneWidget,
          );
          debugDefaultTargetPlatformOverride = null;
        });
      }

      testWidgets('liczy się nazwa zapisanego pliku, nie tylko załącznika', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        picker.renameTo = 'notatka.bat';
        await download(tester);
        expect(find.bySemanticsLabel('Otwórz plik'), findsNothing);
        expect(find.bySemanticsLabel('Pokaż w folderze'), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      });

      test('typowe programy systemów', () {
        for (final name in [
          'a.pif',
          'a.scf',
          'a.msc',
          'a.chm',
          'a.jnlp',
          'ustawienia.settingcontent-ms',
          'dodatek.xll',
          'skrypt.pyw',
          'skrot.fileloc',
          'gra.xapk',
          'program.flatpakref',
        ]) {
          expect(isProgramFile(name), isTrue, reason: name);
        }
        expect(isProgramFile('raport.pdf'), isFalse);
        expect(isProgramFile('bez rozszerzenia'), isFalse);
      });
    });

    testWidgets('przerwanie pobierania nie zapisuje pliku', (tester) async {
      final m = fixtureMessage('att-file');
      h.media
        ..serve(
          _server.resolve(m.attachments.single.titleLink!),
          FakeMedia(List.filled(14, 65)),
        )
        ..chunkSize = 7;
      picker.gate = Completer();
      await h.pump(tester, m);

      await tester.tap(find.bySemanticsLabel('Pobierz'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Przerwij pobieranie'));
      picker.gate!.complete();
      await tester.pumpAndSettle();

      expect(picker.saved, isEmpty);
      expect(find.text('14 B · TXT'), findsOneWidget);
      expect(find.bySemanticsLabel('Pobierz'), findsOneWidget);
    });

    testWidgets('błąd serwera: komunikat, ponowna próba możliwa', (
      tester,
    ) async {
      await h.pump(tester, fixtureMessage('att-file'));

      await tester.tap(find.bySemanticsLabel('Pobierz'));
      await tester.pumpAndSettle();

      expect(find.text('Nie udało się pobrać pliku.'), findsOneWidget);
      expect(find.bySemanticsLabel('Pobierz'), findsOneWidget);
    });

    testWidgets('anulowane okno zapisu nie pobiera pliku', (tester) async {
      picker.cancelDialog = true;
      await h.pump(tester, fixtureMessage('att-file'));

      await tester.tap(find.bySemanticsLabel('Pobierz'));
      await tester.pumpAndSettle();

      expect(h.media.requests, isEmpty);
      expect(find.text('14 B · TXT'), findsOneWidget);
    });

    testWidgets('dźwięk i wideo na razie jako pliki do pobrania', (
      tester,
    ) async {
      for (final name in ['att-audio-ogg', 'att-video']) {
        await h.pump(tester, fixtureMessage(name));
        expect(find.byType(FileCard), findsOneWidget, reason: name);
        expect(find.bySemanticsLabel('Pobierz'), findsOneWidget, reason: name);
      }
      expect(find.text('Wideo testowe'), findsOneWidget);
    });

    test('rozmiar pliku jak w oryginale', () {
      expect(fileSizeText('pl', 14), '14 B');
      expect(fileSizeText('pl', 1536), '1,5 KB');
      expect(fileSizeText('en', 5 * 1024 * 1024), '5 MB');
      expect(fileDetailsText('pl', size: 446, format: 'png'), '446 B · PNG');
      expect(fileDetailsText('pl'), '');
    });
  });

  group('cytat', () {
    testWidgets('autor, treść i link do oryginału; znacznik [ ](link) znika', (
      tester,
    ) async {
      await h.pump(tester, fixtureMessage('quote-permalink'));

      expect(find.byType(RcQuote), findsWidgets);
      final text = allText(tester);
      expect(text, contains('r-features-u1'));
      expect(text, contains('Release 1.2'));
      // Treść wiadomości bez znacznika cytatu i odstępu po nim.
      expect(text, contains('cytuję powyższe'));
      expect(text, isNot(contains('  cytuję')));
      final body = tester
          .widgetList<RcMessageBody>(find.byType(RcMessageBody))
          .first;
      expect(body.blocks.single, isA<MdParagraph>());
      expect((body.blocks.single as MdParagraph).children, [
        const MdText('cytuję powyższe'),
      ]);

      await tester.tap(find.bySemanticsLabel('Przejdź do wiadomości'));
      expect(h.calls, [
        'link http://rc.test:3000/channel/r-features-md?msg=rfeat-md-mixed',
      ]);
    });

    testWidgets('wysyłana (bez md z serwera): znacznik [ ](link) też znika', (
      tester,
    ) async {
      await h.pump(
        tester,
        message(
          text:
              '[ ](https://chat.example.com/channel/general?msg=q1)\n'
              'cytuję to [ ](https://example.com/x)',
        ),
      );
      final body = tester
          .widgetList<RcMessageBody>(find.byType(RcMessageBody))
          .first;
      expect(allText(tester), isNot(contains('[ ]')));
      // Obcy adres to nie cytat: zostaje jako link.
      final links = (body.blocks.single as MdParagraph).children
          .whereType<MdLink>();
      expect(links.map((l) => l.url), ['https://example.com/x']);
    });

    testWidgets('awatar autora z author_icon, nie z wyświetlanej nazwy', (
      tester,
    ) async {
      await h.pump(
        tester,
        message(
          attachments: const [
            Attachment(
              messageLink: 'https://chat.example.com/channel/x?msg=q',
              authorName: 'Anna Nowak',
              authorIcon: '/avatar/anna',
              text: 'cytat',
            ),
          ],
        ),
      );
      final avatar = tester.widget<RcAvatar>(find.byType(RcAvatar));
      expect((avatar.image! as ServerImage).url.path, '/avatar/anna');
    });

    testWidgets('względny link cytatu prowadzi na serwer konta', (
      tester,
    ) async {
      await h.pump(tester, fixtureMessage('sys-discussion-created'));
      await tester.tap(find.bySemanticsLabel('Przejdź do wiadomości'));
      expect(h.calls, [
        'link https://chat.example.com/channel/r-features-md?msg=rfeat-md-plain',
      ]);
    });

    testWidgets('cytaty w cytatach do ograniczonej głębokości', (tester) async {
      Attachment quote(int level, List<Attachment> inner) => Attachment(
        messageLink: 'https://chat.example.com/channel/x?msg=q$level',
        authorName: 'autor$level',
        text: 'poziom $level',
        attachments: inner,
      );
      var chain = <Attachment>[];
      for (var i = 9; i >= 0; i--) {
        chain = [quote(i, chain)];
      }
      await h.pump(tester, message(attachments: chain), width: 320);

      expect(allText(tester), contains('poziom 3'));
      expect(allText(tester), isNot(contains('poziom 4')));
      expect(tester.takeException(), isNull);
    });
  });

  group('załącznik z integracji', () {
    testWidgets('pasek w kolorze, tytuł jako link, tekst i pola', (
      tester,
    ) async {
      await h.pump(tester, fixtureMessage('att-legacy-fields-actions'));

      final text = allText(tester);
      for (final part in [
        'CI Bot',
        'Build #42 failed',
        // Tekst bez `md` serwera rozkłada parser markdown.
        'Testy nie przeszły',
        'Branch',
        'main',
        'Czas',
        '3m 12s',
      ]) {
        expect(text, contains(part));
      }
      final bar = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.border)
          .whereType<BorderDirectional>()
          .first;
      expect(bar.start.color, const Color(0xFFFF0000));
      // Krótkie pola stoją obok siebie.
      expect(
        tester.getTopLeft(find.text('Branch')).dy,
        tester.getTopLeft(find.text('Czas')).dy,
      );

      await tester.tap(find.text('Build #42 failed'));
      expect(h.calls, ['link https://example.com/build/42']);
    });

    testWidgets('pola w markdownie, pole bez wartości zwykłym tekstem', (
      tester,
    ) async {
      await h.pump(
        tester,
        message(
          attachments: [
            const Attachment(
              fields: [
                {'title': 'Stan *ważny*', 'value': '*gotowe* i `kod`\n~stare~'},
                {'title': 'Sam *tytuł*'},
              ],
            ),
          ],
        ),
      );

      final text = allText(tester);
      expect(text, contains('Stan ważny'));
      expect(text, isNot(contains('*gotowe*')));
      expect(text, isNot(contains('`')));
      expect(text, isNot(contains('~')));
      // Każdy wiersz wartości osobno, jak w oryginale; kod w osobnym kafelku.
      expect(text, contains('kod\nstare'));
      expect(text, contains('Sam *tytuł*'));
      bool bold(String word) =>
          tester.widgetList<RichText>(find.byType(RichText)).any((w) {
            var found = false;
            w.text.visitChildren((span) {
              if (span is TextSpan &&
                  span.text == word &&
                  (span.style?.fontWeight?.value ?? 0) >= 600) {
                found = true;
              }
              return !found;
            });
            return found;
          });
      expect(bold('gotowe'), isTrue);
    });

    testWidgets('collapsed: najpierw sam tytuł', (tester) async {
      await h.pump(
        tester,
        message(
          attachments: [
            const Attachment(
              title: 'Raport',
              text: 'szczegóły',
              collapsed: true,
            ),
          ],
        ),
      );
      expect(find.text('Raport'), findsOneWidget);
      expect(allText(tester), isNot(contains('szczegóły')));

      await tester.tap(find.bySemanticsLabel('Rozwiń'));
      await tester.pumpAndSettle();
      expect(allText(tester), contains('szczegóły'));
    });

    testWidgets('link z niedozwolonym schematem nie trafia do akcji', (
      tester,
    ) async {
      await h.pump(
        tester,
        message(
          attachments: [
            const Attachment(title: 'Zły', titleLink: 'javascript:alert(1)'),
          ],
        ),
      );
      await tester.tap(find.text('Zły'));
      expect(h.calls, isEmpty);
    });
  });
}
