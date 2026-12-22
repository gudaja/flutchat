import 'dart:io';
import 'dart:ui' show PictureRecorder;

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

  test('narysowana ikona jest na środku swojego pola', () async {
    const size = 100;
    // Ikony symetryczne w obu osiach.
    for (final icon in [RcIcons.at, RcIcons.cog, RcIcons.plus, RcIcons.hash]) {
      final recorder = PictureRecorder();
      TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(
              fontFamily: icon.fontFamily,
              package: icon.fontPackage,
              fontSize: size.toDouble(),
              height: 1,
            ),
          ),
        )
        ..layout()
        ..paint(Canvas(recorder), Offset.zero)
        ..dispose();
      final image = await recorder.endRecording().toImage(size, size);
      final pixels = (await image.toByteData())!;
      image.dispose();
      final xs = <int>[];
      final ys = <int>[];
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          if (pixels.getUint8((y * size + x) * 4 + 3) > 127) {
            xs.add(x);
            ys.add(y);
          }
        }
      }
      ys.sort();
      xs.sort();
      expect(
        (xs.first + xs.last + 1) / 2,
        closeTo(size / 2, 2),
        reason: '$icon',
      );
      expect(
        (ys.first + ys.last + 1) / 2,
        closeTo(size / 2, 2),
        reason: '$icon',
      );
    }
  });
}
