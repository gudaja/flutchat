import 'dart:io';

import 'package:flutter/services.dart';
import 'package:rc_ui/rc_ui.dart';

const _interFiles = [
  'Inter-Regular.ttf',
  'Inter-Medium.ttf',
  'Inter-SemiBold.ttf',
  'Inter-Bold.ttf',
  'Inter-ExtraBold.ttf',
];

/// Ładuje Inter (pod nazwą rodziny z [RcTypography]) i ikony z `packages/rc_ui/fonts`.
///
/// Krój kodu w testach to też Inter: systemowe fonty mono różnią się między
/// maszynami (§4.2 specyfikacji).
Future<void> loadRcFonts({String fontsDir = 'fonts'}) async {
  final bytes = [
    for (final f in _interFiles)
      ByteData.sublistView(File('$fontsDir/$f').readAsBytesSync()),
  ];
  for (final family in [rcInterFamily, rcMonoFamily]) {
    final loader = FontLoader(family);
    for (final b in bytes) {
      loader.addFont(Future.value(b));
    }
    await loader.load();
  }
  await (FontLoader('packages/rc_ui/${RcIcons.at.fontFamily}')..addFont(
        Future.value(
          ByteData.sublistView(
            File('$fontsDir/RocketChatIcons.ttf').readAsBytesSync(),
          ),
        ),
      ))
      .load();
}
