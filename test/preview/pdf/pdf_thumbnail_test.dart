// MED-14: miniatura pierwszej strony PDF na karcie pliku, tylko z bajtów już na urządzeniu.
import 'dart:typed_data';

import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/preview/pdf/pdf_thumbnail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart' show ServerMediaUrls;

import '../../helpers/media_fakes.dart';
import '../../room/content/harness.dart';
import 'pdf_helpers.dart';
import 'pdf_samples.dart';

final _server = Uri.parse('https://chat.example.com');

Message _withFile(String name, {int? size}) => message(
  id: 'f1',
  attachments: [
    Attachment(
      type: 'file',
      title: name,
      titleLink: '/file-upload/F1/$name',
      size: size,
    ),
  ],
);

Uri _url(String name) => _server.resolve('/file-upload/F1/$name');

Finder get _thumbnail => find.descendant(
  of: find.byType(PdfThumbnail),
  matching: find.byType(RawImage),
);

void main() {
  late ContentHarness h;

  setUpAll(warmUpPdfEngine);
  setUp(() {
    clearPdfThumbnails();
    h = ContentHarness();
  });
  tearDown(() => h.close());

  Future<void> cache(String name, Uint8List bytes) =>
      h.account.media.cache.write(
        ServerMediaUrls.cacheKey(_url(name)),
        CachedMedia(bytes, contentType: 'application/pdf'),
      );

  testWidgets(
    'bez bajtów na urządzeniu: karta jak dotąd, nic nie jest pobierane',
    (tester) async {
      final bytes = richSamplePdf();
      h.media.serve(_url('raport.pdf'), FakeMedia(bytes));
      await h.pump(tester, _withFile('raport.pdf', size: bytes.length));
      await settle(tester);
      expect(find.byType(PdfThumbnail), findsOneWidget);
      expect(_thumbnail, findsNothing);
      expect(h.media.requests, isEmpty);
    },
  );

  testWidgets('bajty w pamięci podręcznej: pierwsza strona bez pobierania', (
    tester,
  ) async {
    final bytes = richSamplePdf();
    await tester.runAsync(() => cache('raport.pdf', bytes));
    await h.pump(tester, _withFile('raport.pdf', size: bytes.length));
    await pumpUntil(tester, _thumbnail);
    final image = tester.widget<RawImage>(_thumbnail).image!;
    // Strona A4 w pionie: wyższa niż szersza.
    expect(image.height, greaterThan(image.width));
    expect(h.media.requests, isEmpty);
    // Miniatura nie jest osobnym elementem dla czytnika: kartę opisuje jej etykieta.
    expect(
      find.bySemanticsLabel(RegExp('^Podgląd pliku raport.pdf')),
      findsOneWidget,
    );
  });

  testWidgets('po zamknięciu podglądu karta dostaje miniaturę', (tester) async {
    final bytes = richSamplePdf();
    h.media.serve(_url('raport.pdf'), FakeMedia(bytes));
    await h.pump(tester, _withFile('raport.pdf', size: bytes.length));
    expect(_thumbnail, findsNothing);
    await tester.tap(
      find.bySemanticsLabel(RegExp('^Podgląd pliku raport.pdf')),
    );
    await pumpUntil(tester, find.text('z 6'));
    await tester.tap(find.bySemanticsLabel('Zamknij').last);
    await pumpUntil(tester, _thumbnail);
    expect(h.media.requests, hasLength(1));
  });

  testWidgets('dokument z hasłem, uszkodzony albo za duży: bez miniatury', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await cache('tajne.pdf', passwordPdf());
      await cache('zepsuty.pdf', garbagePdf());
      await cache('wielki.pdf', richSamplePdf());
    });
    for (final (name, size) in [
      ('tajne.pdf', 1261),
      ('zepsuty.pdf', 65536),
      ('wielki.pdf', maxPdfThumbnailSourceBytes + 1),
    ]) {
      await h.pump(tester, _withFile(name, size: size));
      await settle(tester, rounds: 20);
      expect(_thumbnail, findsNothing, reason: name);
    }
    expect(h.media.requests, isEmpty);
  });

  testWidgets(
    'wylogowanie w trakcie rysowania: miniatura nie zostaje w pamięci',
    (tester) async {
      final bytes = richSamplePdf();
      await tester.runAsync(() => cache('raport.pdf', bytes));
      final before = pdfThumbnailOpens;
      await h.pump(tester, _withFile('raport.pdf', size: bytes.length));
      // Bajty przeczytane, PDFium otwiera dokument.
      for (var i = 0; i < 200 && pdfThumbnailOpens == before; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1)),
        );
        await tester.pump();
      }
      expect(pdfThumbnailOpens, before + 1);
      // Rysowanie trwa; wylogowanie (AccountMedia.wipe) czyści pamięć podręczną i miniatury.
      await tester.runAsync(() => h.account.media.cache.wipe());
      clearPdfThumbnails();
      await settle(tester, rounds: 20);
      expect(_thumbnail, findsNothing);
      // Następne konto na tym serwerze: bez bajtów nie ma też miniatury z pamięci.
      await h.pump(tester, message(id: 'inna', text: 'inna'));
      await h.pump(tester, _withFile('raport.pdf', size: bytes.length));
      await settle(tester, rounds: 20);
      expect(_thumbnail, findsNothing);
    },
  );

  testWidgets('nieudana miniatura nie wraca po każdym zamknięciu podglądu', (
    tester,
  ) async {
    await tester.runAsync(() => cache('tajne.pdf', passwordPdf()));
    final before = pdfThumbnailOpens;
    await h.pump(tester, _withFile('tajne.pdf', size: 1261));
    await settle(tester, rounds: 20);
    expect(pdfThumbnailOpens, before + 1);
    // Zamknięcie podglądu PDF: karty bez bajtów sprawdzają pamięć jeszcze raz, ta już nie.
    pdfThumbnailSources.value++;
    await settle(tester, rounds: 20);
    expect(pdfThumbnailOpens, before + 1);
    expect(_thumbnail, findsNothing);
  });
}
