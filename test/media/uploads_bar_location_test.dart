import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/media/location_scrubber.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/media/uploads_cubit.dart';
import 'package:flutchat/src/room/composer/uploads.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/media_fakes.dart';

final class _Scrubber implements LocationScrubber {
  Completer<void>? gate;

  @override
  Future<LocationScrubResult> scrub(MediaSource source) async {
    await gate?.future;
    return const LocationNotRemoved('test');
  }
}

/// Wiersz wysyłki nad polem wiadomości: przygotowanie i plik, z którego nie dało się
/// usunąć położenia.
void main() {
  testWidgets('„Usuwanie położenia…”, potem komunikat i świadome wysłanie', (
    tester,
  ) async {
    final api = FakeUploadApi();
    final scrubber = _Scrubber()..gate = Completer();
    final manager = UploadManager(
      api: api,
      settings: () => const ServerSettings({
        'FileUpload_Enabled': true,
        'FileUpload_MaxFileSize': 1000,
      }),
      scrubber: scrubber,
      stripLocation: () async => true,
    );
    final uploads = UploadsCubit(manager, 'r');
    addTearDown(() async {
      await uploads.close();
      await manager.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.light()),
        locale: const Locale('pl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(body: UploadsBar(uploads: uploads, maxFileSize: 1000)),
      ),
    );
    uploads.add([BytesMediaSource('mapa.jpg', Uint8List(10))]);
    await tester.pump();
    await tester.pump();
    expect(find.text('Usuwanie położenia…'), findsOneWidget);
    scrubber.gate!.complete();
    await tester.pump();
    await tester.pump();
    expect(
      find.text(
        'Nie udało się usunąć położenia z tego pliku, więc nie został wysłany.',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Ponów wysyłanie mapa.jpg'), findsNothing);
    expect(api.calls, isEmpty);
    await tester.tap(find.text('Wyślij z położeniem'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(api.calls, ['upload r mapa.jpg', 'confirm r F1']);
    expect(find.text('Wyślij z położeniem'), findsNothing);
  });

  testWidgets(
    'kilka plików naraz w oknie 320 przy tekście 2×: każdy z przyciskiem, '
    'bez przepełnienia, z nazwą pliku dla czytnika ekranu',
    (tester) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      final api = FakeUploadApi();
      final manager = UploadManager(
        api: api,
        settings: () => const ServerSettings({
          'FileUpload_Enabled': true,
          'FileUpload_MaxFileSize': 1000,
        }),
        scrubber: _Scrubber(),
        stripLocation: () async => true,
      );
      final uploads = UploadsCubit(manager, 'r');
      addTearDown(() async {
        await uploads.close();
        await manager.close();
      });
      for (final locale in const [Locale('pl'), Locale('en')]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildThemeData(RcThemes.light()),
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: UploadsBar(uploads: uploads, maxFileSize: 1000),
              ),
            ),
          ),
        );
        if (locale.languageCode == 'pl') {
          uploads.add([
            for (final name in ['wakacje_na_plazy_2026.jpg', 'b.mov', 'c.heic'])
              BytesMediaSource(name, Uint8List(10)),
          ]);
        }
        for (var i = 0; i < 10; i++) {
          await tester.pump();
        }
        expect(tester.takeException(), isNull);
        final named = locale.languageCode == 'pl'
            ? 'Wyślij b.mov z położeniem'
            : 'Send b.mov with location';
        expect(find.bySemanticsLabel(named), findsOneWidget);
        expect(
          find.text(
            locale.languageCode == 'pl'
                ? 'Wyślij z położeniem'
                : 'Send with location',
          ),
          findsNWidgets(3),
        );
      }
      semantics.dispose();
    },
  );
}
