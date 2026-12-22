import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadRcFonts);

  test('pubspec deklaruje Inter 400–800, pliki i licencja są w pakiecie', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    const files = {
      'Inter-Regular.ttf': null,
      'Inter-Medium.ttf': 500,
      'Inter-SemiBold.ttf': 600,
      'Inter-Bold.ttf': 700,
      'Inter-ExtraBold.ttf': 800,
    };
    for (final MapEntry(key: name, value: weight) in files.entries) {
      expect(File('fonts/$name').lengthSync(), greaterThan(100000));
      final entry = RegExp(
        '- asset: fonts/${RegExp.escape(name)}\n'
        '${weight == null ? '' : ' +weight: $weight\n'}',
      );
      expect(pubspec, contains(entry), reason: name);
    }
    expect(
      File('fonts/LICENSE-Inter.txt').readAsStringSync(),
      contains('SIL Open Font License, Version 1.1'),
    );
    final sums = File('fonts/SHA256SUMS').readAsLinesSync();
    expect(sums.map((l) => l.split('  ').last).toSet(), {
      ...files.keys,
      'LICENSE-Inter.txt',
      'RocketChatIcons.ttf',
      'LICENSE-RocketChatIcons.txt',
    });
  });

  test('ikony rysują się z fontu pakietu i mieszczą w swoim polu', () {
    const icons = [RcIcons.at, RcIcons.hashLock, RcIcons.magnifier];
    for (final icon in icons) {
      expect(icon.fontPackage, 'rc_ui');
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: 20,
            // Jak widget Icon.
            height: 1,
          ),
        ),
      )..layout();
      // Glif wypełnia pole od linii bazowej w górę; inna wartość przesuwa ikonę w pionie.
      expect(painter.size, const Size(20, 20));
      expect(
        painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        20,
      );
      painter.dispose();
    }
  });
}
