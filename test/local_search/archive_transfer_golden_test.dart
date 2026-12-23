@Tags(['golden'])
library;

import 'package:flutchat/src/local_search/archive_transfer.dart';
import 'package:flutchat/src/local_search/archive_transfer_cubit.dart';
import 'package:flutchat/src/local_search/archive_transfer_section.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/local_search_fakes.dart';
import '../login/entry_harness.dart' show entryField, testApp;
import '../login/golden_frames.dart';

const _key = ValueKey('ekrany');

/// Cubit z podanym stanem (wynik przywrócenia).
class _ShownCubit extends ArchiveTransferCubit {
  _ShownCubit(ArchiveTransferState shown)
    : super(
        ArchiveTransfer(
          archive: FakeArchive(),
          server: Uri.parse('https://chat.example.com'),
          userId: 'u1',
        ),
        FakeArchiveFiles(),
      ) {
    emit(shown);
  }
}

/// Przeniesienie historii (ARC-04): sekcja z wynikiem przywrócenia, a obok okno zapisu
/// z błędem powtórzonego hasła i zaznaczonymi kopiami plików.
void main() {
  setUpAll(loadGoldenFonts);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('przeniesienie historii: $id, ${profile.name}', (
        tester,
      ) async {
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        final frame = goldenFrame(profile);
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(frame.width * 2, frame.height);
        addTearDown(tester.view.reset);
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        Widget screen(ArchiveTransferState state) => SizedBox.fromSize(
          size: frame,
          child: ClipRect(
            child: MediaQuery(
              data: MediaQueryData(size: frame),
              child: testApp(
                theme: theme,
                Scaffold(
                  body: SingleChildScrollView(
                    padding: EdgeInsets.all(theme.metrics.spacing(24)),
                    child: BlocProvider<ArchiveTransferCubit>(
                      create: (_) => _ShownCubit(state),
                      child: ArchiveTransferSection(
                        files: true,
                        picker: FakeArchiveFiles(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: _key,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  screen(
                    const ArchiveTransferState(
                      messages: 12480,
                      files: 37,
                      outcome: TransferOutcome.restored,
                    ),
                  ),
                  screen(const ArchiveTransferState()),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Zapisz do pliku').last);
        await tester.pumpAndSettle();
        await tester.enterText(entryField('Hasło do pliku'), 'długie hasło');
        await tester.enterText(entryField('Powtórz hasło'), 'długie hasł');
        await tester.tap(
          find.text(
            'Dołącz kopie plików (z pokoi szyfrowanych otworzą się tylko z kluczem pokoju)',
          ),
        );
        await tester.tap(find.text('Zapisz'));
        await tester.pumpAndSettle();
        // Bez migającego kursora w obrazie.
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await expectLater(
          find.byKey(_key),
          matchesGoldenFile(
            'goldens/archive_transfer_${id}_${profile.name}.png',
          ),
        );
      });
    }
  }
}
