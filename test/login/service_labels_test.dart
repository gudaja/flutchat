import 'package:flutchat/src/login/login_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';

import 'entry_harness.dart';
import 'golden_frames.dart' show loadGoldenFonts;

/// Napisy przycisków logowania z prawdziwą czcionką (w zwykłych testach widżetów każdy znak
/// ma szerokość 1 em, więc szerokości tekstu nic nie mówią). Przycisk ma jedną linię, więc
/// za długi napis kończy się wielokropkiem.
void main() {
  setUpAll(loadGoldenFonts);

  for (final width in [360.0, 390.0]) {
    testWidgets('napisy przycisków bez wielokropka przy $width px', (
      tester,
    ) async {
      final deps = EntryDeps();
      addTearDown(deps.close);
      deps.externalApi.services = [
        {'service': 'github', 'name': 'github'},
        {'service': 'gitlab', 'name': 'gitlab'},
      ];
      setView(tester, Size(width, 1400));
      await deps.loadSettings();
      await tester.pumpWidget(entryApp(deps, LoginView(server: testServer)));
      await tester.pumpAndSettle();
      final labels = find.descendant(
        of: find.byType(RcButton),
        matching: find.byType(RichText),
      );
      expect(labels, findsAtLeastNWidgets(4));
      for (final label in labels.evaluate()) {
        final paragraph = label.renderObject! as RenderParagraph;
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: paragraph.text.toPlainText(),
        );
      }
    });
  }
}
