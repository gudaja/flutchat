import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/preview/file_preview_page.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/preview/preview_load.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';

final _server = Uri.parse('https://chat.example.com');

/// Otwiera podgląd pliku [name] z treścią [bytes] tak jak z karty pliku: przycisk na
/// ekranie, potem trasa podglądu. Kopiowanie trafia do [clipboard], linki do [links].
Future<void> openPreview(
  WidgetTester tester,
  Uint8List bytes,
  String name, {
  Size size = const Size(900, 700),
  double textScale = 1,
  bool rtl = false,
  List<String>? clipboard,
  List<String>? links,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard?.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  final link = '/file-upload/P/$name';
  final media = testMedia(
    testSession(),
    client: FakeMediaClient()..serve(_server.resolve(link), FakeMedia(bytes)),
  );
  await tester.pumpWidget(
    MediaQuery.fromView(
      view: tester.view,
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildThemeData(RcThemes.light()),
            themeAnimationDuration: Duration.zero,
            locale: const Locale('pl'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            builder: (context, child) => Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: child!,
            ),
            home: Builder(
              builder: (context) => Center(
                child: RcButton(
                  onPressed: () => showFilePreview(
                    context,
                    file: PreviewFile(
                      name: name,
                      media: media,
                      link: link,
                      size: bytes.length,
                    ),
                    format: previewFormatFor(name, null)!,
                    onLink: (url, label) => links?.add(url),
                  ),
                  child: const Text('otwórz'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('otwórz'));
  await tester.pumpAndSettle();
}

/// Klawisz z opcjonalnym Ctrl i Shiftem, potem ustalenie klatek.
Future<void> pressKey(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool control = false,
  bool shift = false,
}) async {
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}
