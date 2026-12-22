import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'support/fonts.dart';

// Fonty z pakietu zamiast czcionki testowej Fluttera: goldeny mają wyglądać jak
// aplikacja i wychodzić tak samo na każdej maszynie z Linuksem.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await loadRcFonts();
  await testMain();
}
