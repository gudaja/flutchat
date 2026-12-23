import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fonts.dart';

// Fonty z pakietu zamiast czcionki testowej Fluttera: goldeny mają wyglądać jak
// aplikacja i wychodzić tak samo na każdej maszynie z Linuksem.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  // W przeglądarce (`--platform chrome`) nie ma `dart:io`; goldeny są tylko w VM.
  if (!kIsWeb) await loadRcFonts();
  await testMain();
}
