@Tags(['golden'])
library;

import 'package:flutchat/src/local_search/archive_files.dart';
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

/// Cubit z podanym stanem; przywracanie od razu pyta o duże pliki.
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

  @override
  Future<void> restore(
    PickedArchive file,
    String password, {
    Future<bool?> Function(LargeFiles large)? onLarge,
  }) async {
    await onLarge?.call((count: 3, bytes: 734003200, limit: 104857600));
  }
}

/// Kopie plików większe niż limit (ARC-11): wynik przywrócenia z pominiętymi kopiami
/// (także z opuszczonych pokoi szyfrowanych, ARC-12), a obok pytanie przed zapisem.
void main() {
  setUpAll(loadGoldenFonts);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('duże pliki w archiwum: $id, ${profile.name}', (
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
        final picker = FakeArchiveFiles()
          ..toPick = (name: 'flutchat-2026-12-24.flutarch', bytes: const [1]);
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
                        picker: picker,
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
                      files: 34,
                      skipped: 3,
                      locked: 2,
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
        await tester.tap(find.text('Przywróć z pliku').last);
        await tester.pumpAndSettle();
        await tester.enterText(entryField('Hasło do pliku'), 'długie hasło');
        await tester.pump();
        await tester.tap(find.text('Przywróć'));
        await tester.pumpAndSettle();
        expect(find.text('Duże pliki w archiwum'), findsOneWidget);
        await expectLater(
          find.byKey(_key),
          matchesGoldenFile(
            'goldens/archive_transfer_large_${id}_${profile.name}.png',
          ),
        );
      });
    }
  }
}
