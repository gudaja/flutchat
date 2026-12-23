import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Katalog `bin/cache` Fluttera, z którego działa ten test (`flutter_tester` leży pod nim).
Directory _flutterCache() {
  var dir = File(Platform.resolvedExecutable).parent;
  while (dir.path != dir.parent.path) {
    if (Directory('${dir.path}/flutter_web_sdk').existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('Nie znaleziono flutter_web_sdk');
}

void main() {
  final engine = '${_flutterCache().path}/flutter_web_sdk/lib/_engine/engine';
  final urlPattern = RegExp(r"'([a-z0-9]+/v\d+/[\w.-]+\.woff2)'");

  // Web pobiera fonty zapasowe z `web/fonts/` (NAP-16). Silnik szuka ich pod ścieżkami ze
  // swojej listy, więc po zmianie wersji Fluttera ten test pokaże brakujące pliki.
  test('emoji i Roboto silnika są w web/fonts', () {
    final fallback = File('$engine/font_fallback_data.dart').readAsStringSync();
    final emoji = [
      for (final m in urlPattern.allMatches(fallback))
        if (m.group(1)!.startsWith('notocoloremoji/')) m.group(1)!,
    ];
    expect(emoji, hasLength(10));
    final roboto = {
      for (final file in [
        '$engine/canvaskit/fonts.dart',
        '$engine/skwasm/skwasm_impl/font_collection.dart',
      ])
        for (final m in RegExp(
          r'roboto/v\d+/[\w.-]+\.woff2',
        ).allMatches(File(file).readAsStringSync()))
          m.group(0)!,
    };
    expect(roboto, isNotEmpty);
    final missing = [
      for (final path in [...emoji, ...roboto])
        if (!File('web/fonts/$path').existsSync()) path,
    ];
    expect(missing, isEmpty);
  });

  test(
    'flutter_bootstrap.js kieruje CanvasKit i fonty do plików aplikacji',
    () {
      final bootstrap = File('web/flutter_bootstrap.js').readAsStringSync();
      expect(bootstrap, contains('canvasKitBaseUrl: "canvaskit/"'));
      expect(bootstrap, contains('fontFallbackBaseUrl: "fonts/"'));
      // Pliki strony (bez opisów i samych fontów) nie mogą wskazywać serwerów Google.
      final web = [
        for (final f in Directory('web').listSync(recursive: true))
          if (f is File && RegExp(r'\.(js|html|json)$').hasMatch(f.path))
            f.path,
      ];
      for (final path in web) {
        expect(
          File(path).readAsStringSync(),
          isNot(matches(RegExp(r'gstatic\.com|fonts\.googleapis'))),
          reason: path,
        );
      }
    },
  );
}
