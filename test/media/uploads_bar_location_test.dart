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
}
