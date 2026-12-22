import 'dart:io';

import 'package:flutter/services.dart';

var _loaded = false;

/// Ładuje font Material Icons z SDK, żeby ikony były widoczne w goldenach.
///
/// SDK jest przypięte w `.fvmrc`, więc font jest ten sam na każdej maszynie.
/// Ikony w komponentach są tymczasowe (do zastąpienia fontem ikon, WYG-26).
Future<void> loadMaterialIcons() async {
  if (_loaded) return;
  _loaded = true;
  // flutter_tester leży w <sdk>/bin/cache/artifacts/engine/<platforma>/.
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  final file = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  await loader.load();
}
