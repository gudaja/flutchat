import 'package:flutchat/src/room/content/code_highlight.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

// Osobny plik: gramatyki ładują się raz na proces testów, a tu pierwsza próba ma się
// nie udać.
void main() {
  testWidgets('nieudane wczytanie gramatyk: kod jako tekst, potem nowa próba', (
    tester,
  ) async {
    final real = CodeHighlighting.loadLibrary;
    addTearDown(() => CodeHighlighting.loadLibrary = real);
    var calls = 0;
    CodeHighlighting.loadLibrary = () async {
      calls++;
      if (calls == 1) throw StateError('brak sieci');
      await real();
    };
    final h = ContentHarness();
    addTearDown(h.close);

    await h.pump(tester, fixtureMessage('md-code-block'));
    expect(tester.takeException(), isNull);
    expect(CodeHighlighting.isReady, isFalse);
    expect(allText(tester), contains("print('hi');"));

    // Kolejny blok kodu próbuje jeszcze raz.
    await tester.pumpWidget(const SizedBox());
    await h.pump(tester, fixtureMessage('md-code-block'));
    expect(calls, 2);
    expect(CodeHighlighting.isReady, isTrue);
  });
}
