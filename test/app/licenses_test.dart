import 'package:flutchat/src/app/licenses.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('licencje zasobów są w aplikacji', (tester) async {
    registerAssetLicenses();
    final entries = await tester.runAsync(LicenseRegistry.licenses.toList);
    String text(String name) => entries!
        .where((entry) => entry.packages.contains(name))
        .expand((entry) => entry.paragraphs)
        .map((paragraph) => paragraph.text)
        .join(' ');
    expect(text('Inter'), contains('SIL Open Font License'));
    expect(text('Rocket.Chat Icons'), contains('Rocket.Chat Technologies'));
    expect(text('emojibase'), contains('MIT License'));
  });
}
