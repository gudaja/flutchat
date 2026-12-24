import 'dart:convert';

import 'package:flutchat/src/preview/text/text_work.dart';
import 'package:flutchat/src/room/content/code_highlight.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/media_fakes.dart';
import '../room/content/harness.dart';

// Osobny plik: gramatyki muszą się wczytać w prawdziwym czasie, a wczytywanie zaczęte
// w udawanym czasie innego testu nigdy by się nie skończyło.
Future<R> _now<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  String? debugLabel,
}) async => callback(message);

void main() {
  testWidgets('dokument z dużym blokiem kodu nie blokuje interfejsu', (
    tester,
  ) async {
    TextWork.runner = _now;
    addTearDown(() => TextWork.runner = compute);
    final h = ContentHarness();
    addTearDown(h.close);
    await tester.runAsync(CodeHighlighting.load);
    // Blok INI z łańcuchem kluczy bez `=`: gramatyka liczy go w czasie kwadratowym
    // (18 KB to około 9 s), a bloki dokumentu koloruje wątek interfejsu.
    final doc =
        '# Konfiguracja\n\n```ini\n${'ab.' * 6000}\n```\n\n```ini\nk = 1\n```\n';
    final url = Uri.parse('https://chat.example.com/file-upload/F1/konfig.md');
    h.media.serve(url, FakeMedia(utf8.encode(doc)));
    await h.pump(
      tester,
      message(
        id: 'f1',
        attachments: [
          Attachment(
            type: 'file',
            title: 'konfig.md',
            titleLink: '/file-upload/F1/konfig.md',
            size: doc.length,
          ),
        ],
      ),
    );
    final sw = Stopwatch()..start();
    await tester.tap(find.bySemanticsLabel(RegExp('^Podgląd pliku konfig.md')));
    await tester.pumpAndSettle();
    expect(find.text('Konfiguracja', findRichText: true), findsOneWidget);
    expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
  });
}
