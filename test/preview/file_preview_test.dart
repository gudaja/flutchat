import 'dart:async';
import 'dart:convert';

import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutchat/src/preview/text/markdown_document.dart';
import 'package:flutchat/src/preview/text/text_preview.dart';
import 'package:flutchat/src/preview/text/text_rows.dart';
import 'package:flutchat/src/preview/text/text_work.dart';
import 'package:flutchat/src/room/content/file_card.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/media_fakes.dart';
import '../room/content/harness.dart';

final _server = Uri.parse('https://chat.example.com');

Message _withFile(String name, {int? size, String? link}) => message(
  id: 'f1',
  attachments: [
    Attachment(
      type: 'file',
      title: name,
      titleLink: link ?? '/file-upload/F1/$name',
      size: size,
    ),
  ],
);

Uri _url(String name) => _server.resolve('/file-upload/F1/$name');

Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

void main() {
  late ContentHarness h;

  setUp(() {
    h = ContentHarness();
    TextWork.runner = _now;
  });
  tearDown(() {
    h.close();
    TextWork.runner = compute;
  });

  Future<void> openCard(WidgetTester tester, String name) async {
    await tester.tap(find.bySemanticsLabel(RegExp('^Podgląd pliku $name')));
    await tester.pumpAndSettle();
  }

  group('rejestr formatów', () {
    test('rozszerzenie, typ z serwera i znane formaty binarne', () {
      expect(previewFormatFor('notatka.TXT', null), isA<TextPreviewFormat>());
      expect(
        previewFormatFor('README.md', 'text/plain'),
        isNot(isA<TextPreviewFormat>()),
      );
      expect(
        previewFormatFor('dane.json', 'application/octet-stream'),
        isNotNull,
      );
      expect(
        previewFormatFor('plan.pdf', 'text/plain'),
        isNot(isA<TextPreviewFormat>()),
      );
      expect(previewFormatFor('projekt.psd', null), isNull);
      expect(previewFormatFor('bez-rozszerzenia', 'text/plain'), isNotNull);
      // Zip ma spis zawartości (MED-18); 7z, rar, bz2 i xz nie mają podglądu.
      expect(previewFormatFor('archiwum.zip', null), isNotNull);
      for (final name in ['a.7z', 'a.rar', 'a.tar.bz2', 'a.tar.xz', 'a.xz']) {
        expect(previewFormatFor(name, null), isNull, reason: name);
      }
      expect(binarySignature(Uint8List.fromList(tinyPng)), 'png');
      expect(binarySignature(utf8.encode('%PDF-1.7')), 'pdf');
      expect(binarySignature(utf8.encode('zwykły tekst')), isNull);
    });

    test('nagłówki dokumentu Markdown poza gramatyką wiadomości', () {
      expect(
        documentMarkdown(
          'Tytuł\n===\nSekcja\n---\n##### Pięć\n```\n# kod\n```',
        ),
        '# Tytuł\n## Sekcja\n#### Pięć\n```\n# kod\n```',
      );
      final blocks = markdownDocumentBlocks(utf8.encode('Tytuł\n=====\n'));
      expect(blocks.single, isA<MdHeading>());
    });
  });

  group('otwarcie z karty pliku', () {
    testWidgets('plik tekstowy: podgląd z treścią, Esc zamyka, fokus wraca', (
      tester,
    ) async {
      h.media.serve(
        _url('notatka.txt'),
        FakeMedia(utf8.encode('Ala ma kota\ndrugi wiersz')),
      );
      await h.pump(tester, _withFile('notatka.txt', size: 24));
      await openCard(tester, 'notatka.txt');

      expect(find.text('Ala ma kota', findRichText: true), findsOneWidget);
      expect(find.text('drugi wiersz', findRichText: true), findsOneWidget);
      expect(find.text('Kodowanie: UTF-8'), findsOneWidget);
      expect(find.text('2 wiersze'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Ala ma kota', findRichText: true), findsNothing);
      final focused = FocusManager.instance.primaryFocus;
      expect(focused?.debugLabel, 'FileCard');
    });

    testWidgets('plik w nieznanym formacie nie otwiera podglądu', (
      tester,
    ) async {
      await h.pump(tester, _withFile('projekt.psd', size: 10));
      expect(find.bySemanticsLabel('Podgląd pliku projekt.psd'), findsNothing);
      expect(find.byType(FileCard), findsOneWidget);
      expect(h.media.requests, isEmpty);
    });

    testWidgets('postęp, przerwanie i ponowienie', (tester) async {
      h.media
        ..serve(_url('log.txt'), FakeMedia(List.filled(20, 0x61)))
        ..gate = Completer();
      await h.pump(tester, _withFile('log.txt', size: 20));
      await tester.tap(find.bySemanticsLabel(RegExp('^Podgląd pliku log.txt')));
      await tester.pump();
      expect(find.textContaining('Wczytywanie pliku…'), findsOneWidget);

      await tester.tap(find.text('Anuluj'));
      await tester.pump();
      expect(find.text('Wczytywanie przerwane.'), findsOneWidget);

      h.media.gate!.complete();
      h.media.gate = null;
      await tester.tap(find.text('Ponów'));
      await tester.pumpAndSettle();
      expect(find.text('a' * 20, findRichText: true), findsOneWidget);
    });

    testWidgets('plik usunięty z serwera: komunikat bez ponowienia', (
      tester,
    ) async {
      await h.pump(tester, _withFile('stary.txt', size: 5));
      await openCard(tester, 'stary.txt');
      expect(find.text('Tego pliku nie ma już na serwerze.'), findsOneWidget);
      expect(find.text('Ponów'), findsNothing);
    });

    testWidgets('brak sieci i brak dostępu: komunikat i „Ponów”', (
      tester,
    ) async {
      h.media.serve(_url('a.txt'), const RcNetworkException('brak sieci'));
      await h.pump(tester, _withFile('a.txt', size: 5));
      await openCard(tester, 'a.txt');
      expect(
        find.text('Brak połączenia z serwerem. Sprawdź sieć i ponów.'),
        findsOneWidget,
      );

      h.media.serve(_url('a.txt'), const RcForbiddenException('403'));
      await tester.tap(find.text('Ponów'));
      await tester.pumpAndSettle();
      expect(find.text('Nie masz dostępu do tego pliku.'), findsOneWidget);
    });

    testWidgets('plik ponad limit: komunikat bez pobierania', (tester) async {
      await h.pump(
        tester,
        _withFile('ogromny.log', size: maxTextPreviewBytes + 1),
      );
      await openCard(tester, 'ogromny.log');
      expect(
        find.textContaining('a podgląd pokazuje pliki do 64 MB'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Zapisz'), findsOneWidget);
      expect(h.media.requests, isEmpty);
    });

    testWidgets('„tekst”, który jest obrazem, nie trafia do podglądu tekstu', (
      tester,
    ) async {
      h.media.serve(_url('obraz.txt'), FakeMedia(tinyPng));
      await h.pump(tester, _withFile('obraz.txt', size: tinyPng.length));
      await openCard(tester, 'obraz.txt');
      expect(
        find.textContaining('Tego pliku nie da się pokazać'),
        findsOneWidget,
      );
    });

    testWidgets('plik binarny bez znanego początku też nie jest tekstem', (
      tester,
    ) async {
      h.media.serve(
        _url('dane.log'),
        FakeMedia([
          for (var i = 0; i < 300; i++)
            if (i % 7 == 0) 0 else 0x41 + i % 20,
        ]),
      );
      await h.pump(tester, _withFile('dane.log', size: 300));
      await openCard(tester, 'dane.log');
      expect(
        find.textContaining('Tego pliku nie da się pokazać'),
        findsOneWidget,
      );
    });
  });

  group('tekst', () {
    testWidgets('Windows-1250 rozpoznane, ręczna zmiana na ISO-8859-2', (
      tester,
    ) async {
      // „Śląsk” w Windows-1250.
      h.media.serve(_url('cp.txt'), FakeMedia([0x8C, 0x6C, 0xB9, 0x73, 0x6B]));
      await h.pump(tester, _withFile('cp.txt', size: 5));
      await openCard(tester, 'cp.txt');
      expect(find.text('Kodowanie: Windows-1250'), findsOneWidget);
      expect(find.text('Śląsk', findRichText: true), findsOneWidget);

      await tester.tap(find.text('Kodowanie: Windows-1250'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ISO-8859-2').last);
      await tester.pumpAndSettle();
      expect(find.text('Kodowanie: ISO-8859-2'), findsOneWidget);
      // 0x8C to w ISO-8859-2 znak sterujący, 0xB9 to „š”.
      expect(find.text('�lšsk', findRichText: true), findsOneWidget);
    });

    testWidgets('Ctrl+F, trafienia, Enter i Shift+Enter, Esc zamyka szukanie', (
      tester,
    ) async {
      h.media.serve(
        _url('s.txt'),
        FakeMedia(utf8.encode('pierwszy kot\ndrugi\ntrzeci KOT\n')),
      );
      await h.pump(tester, _withFile('s.txt', size: 31));
      await openCard(tester, 's.txt');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'kot');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('1 z 2'), findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('2 z 2'), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('1 z 2'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsNothing);
      // Podgląd dalej otwarty: Esc w szukaniu zamyka tylko szukanie.
      expect(find.text('drugi', findRichText: true), findsOneWidget);

      // Fokus wraca na podgląd: kolejny Esc zamyka ekran.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('drugi', findRichText: true), findsNothing);
    });

    testWidgets('szukanie na telefonie: przyciski nie skaczą z licznikiem', (
      tester,
    ) async {
      h.media.serve(_url('p.txt'), FakeMedia(utf8.encode('kot\nkot\n')));
      await h.pump(tester, _withFile('p.txt', size: 8), width: 360);
      await openCard(tester, 'p.txt');
      await tester.tap(find.bySemanticsLabel('Szukaj w pliku'));
      await tester.pumpAndSettle();
      final next = find.bySemanticsLabel('Następne trafienie');
      final before = tester.getRect(next);
      await tester.enterText(find.byType(EditableText), 'kot');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('1 z 2'), findsOneWidget);
      expect(tester.getRect(next), before);
    });

    testWidgets('klawiatura ekranowa nie zasłania treści ani trafienia', (
      tester,
    ) async {
      final text = '${'wiersz\n' * 60}szukane\n${'wiersz\n' * 60}';
      h.media.serve(_url('k.txt'), FakeMedia(utf8.encode(text)));
      await h.pump(tester, _withFile('k.txt', size: text.length));
      await openCard(tester, 'k.txt');
      final view = tester.view;
      final screen = view.physicalSize.height / view.devicePixelRatio;
      view.viewInsets = FakeViewPadding(bottom: 250 * view.devicePixelRatio);
      addTearDown(view.resetViewInsets);
      await tester.tap(find.bySemanticsLabel('Szukaj w pliku'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'szukane');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      final hit = find.text('szukane', findRichText: true).last;
      expect(tester.getRect(hit).bottom, lessThanOrEqualTo(screen - 250));
      expect(
        tester.getRect(find.byType(TextPreview)).bottom,
        lessThanOrEqualTo(screen - 250),
      );
    });

    testWidgets('niski ekran z klawiaturą: bez przepełnień', (tester) async {
      h.media.serve(_url('n.txt'), FakeMedia(utf8.encode('krótki\n' * 50)));
      await h.pump(tester, _withFile('n.txt', size: 350), textScale: 2);
      await openCard(tester, 'n.txt');
      await tester.tap(find.bySemanticsLabel('Szukaj w pliku'));
      await tester.pumpAndSettle();
      final view = tester.view;
      view.viewInsets = FakeViewPadding(bottom: 450 * view.devicePixelRatio);
      addTearDown(view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(EditableText), findsOneWidget);
    });

    testWidgets('plik z samych końców wiersza: początek i informacja', (
      tester,
    ) async {
      const size = maxTextRows + 1000;
      h.media.serve(
        _url('puste.log'),
        FakeMedia(Uint8List(size)..fillRange(0, size, 0x0A)),
      );
      await h.pump(tester, _withFile('puste.log', size: size));
      await openCard(tester, 'puste.log');
      expect(
        find.text('Plik ma za dużo wierszy: widać tylko jego początek.'),
        findsOneWidget,
      );
    });

    testWidgets('zawijanie dzieli długi wiersz według szerokości okna', (
      tester,
    ) async {
      h.media.serve(_url('w.txt'), FakeMedia(utf8.encode('x' * 300)));
      await h.pump(tester, _withFile('w.txt', size: 300));
      await openCard(tester, 'w.txt');
      expect(find.text('x' * 300, findRichText: true), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Zawijaj wiersze'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text('x' * 300, findRichText: true), findsNothing);
      // Numer tylko przy pierwszym wierszu ekranu.
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsNothing);
    });

    testWidgets('wąskie okno 320 i tekst w skali 2 bez przepełnień', (
      tester,
    ) async {
      h.media.serve(_url('n.txt'), FakeMedia(utf8.encode('krótki\n' * 50)));
      await h.pump(
        tester,
        _withFile('n.txt', size: 350),
        width: 320,
        textScale: 2,
      );
      await openCard(tester, 'n.txt');
      expect(tester.takeException(), isNull);
      expect(find.text('krótki', findRichText: true), findsWidgets);
    });
  });

  group('Markdown', () {
    const doc = '''
# Tytuł dokumentu

| Kolumna | Wartość |
|---|---|
| a | 1 |

<b>bez HTML</b>

![logo](https://obcy.example/logo.png)
''';

    testWidgets('sformatowany, obraz z obcego adresu dopiero po przycisku', (
      tester,
    ) async {
      h.media.serve(_url('README.md'), FakeMedia(utf8.encode(doc)));
      await h.pump(tester, _withFile('README.md', size: doc.length));
      await openCard(tester, 'README.md');

      expect(find.text('Tytuł dokumentu', findRichText: true), findsOneWidget);
      expect(find.text('Wartość', findRichText: true), findsOneWidget);
      expect(find.text('<b>bez HTML</b>', findRichText: true), findsOneWidget);
      expect(
        find.textContaining('obraz z adresu https://obcy.example/logo.png'),
        findsOneWidget,
      );
      expect(h.media.requests.where((u) => u.host == 'obcy.example'), isEmpty);

      await tester.tap(find.text('Pokaż obraz'));
      await tester.pumpAndSettle();
      expect(
        h.media.requests.where((u) => u.host == 'obcy.example'),
        isNotEmpty,
      );
    });

    testWidgets('przełącznik na źródło pokazuje tekst pliku', (tester) async {
      h.media.serve(_url('README.md'), FakeMedia(utf8.encode(doc)));
      await h.pump(tester, _withFile('README.md', size: doc.length));
      await openCard(tester, 'README.md');
      await tester.tap(find.text('Źródło'));
      await tester.pumpAndSettle();
      expect(
        find.text('# Tytuł dokumentu', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Kodowanie: UTF-8'), findsOneWidget);
    });
  });

  group('limit rozmiaru', () {
    testWidgets('bez długości z serwera i bez rozmiaru w wiadomości', (
      tester,
    ) async {
      // Serwer z `Transfer-Encoding: chunked`: limit działa w trakcie pobierania, a nie
      // dopiero po wczytaniu całego pliku do pamięci (na web limit podglądu jest mniejszy
      // niż limit wczytywania).
      final url = _url('duzy.txt');
      h.media
        ..chunkSize = 4
        ..serve(url, FakeMedia(List.filled(400, 65), sendsLength: false));
      final load = PreviewLoad(
        PreviewFile(
          name: 'duzy.txt',
          media: h.account.media,
          link: url.toString(),
        ),
        const _SmallFormat(),
      );
      addTearDown(load.dispose);
      await tester.runAsync(load.start);
      expect(load.phase, PreviewPhase.tooLarge);
      // Żądanie przerwane (dio zamyka wtedy połączenie; atrapa i tak oddaje resztę).
      expect(h.media.cancels.single?.isCancelled, isTrue);
    });
  });

  group('programy', () {
    // Niewidoczne znaki kierunku i sterujące znikają z nazwy przy zapisie do otwarcia
    // (`safeFileName`): „x.js‎” to na dysku „x.js”, który Windows uruchamia.
    for (final name in ['skrypt.js\u200e', 'run.ba\u200ft', 'a.cm\td']) {
      testWidgets('„${name.codeUnits}” bez „Otwórz w innej aplikacji”', (
        tester,
      ) async {
        final url = _url('x');
        h.media.serve(url, FakeMedia(utf8.encode('echo 1')));
        await tester.pumpWidget(
          app(
            FilePreviewPage(
              file: PreviewFile(
                name: name,
                media: h.account.media,
                link: url.toString(),
                mimeType: 'text/plain',
              ),
              format: previewFormatFor(name, 'text/plain')!,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('echo 1', findRichText: true), findsOneWidget);
        expect(find.bySemanticsLabel('Otwórz w innej aplikacji'), findsNothing);
        expect(isProgramFile(name), isTrue);
      });
    }
  });
}

/// Format z małym limitem (test limitu w trakcie pobierania).
final class _SmallFormat extends PreviewFormat {
  const _SmallFormat();

  @override
  bool matches(String extension, String? mimeType) => true;

  @override
  int get maxBytes => 12;

  @override
  Widget build(BuildContext context, PreviewContent content) =>
      const SizedBox.shrink();
}
