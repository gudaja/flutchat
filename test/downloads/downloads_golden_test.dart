@Tags(['golden'])
library;

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutchat/src/downloads/download_log.dart';
import 'package:flutchat/src/downloads/downloads_page.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';
import '../login/golden_frames.dart';

class _MockSessionCubit extends MockCubit<SessionState>
    implements SessionCubit {}

final class _Handle implements DownloadHandle {
  @override
  void cancel() {}
}

/// Stała chwila w czasie lokalnym: data na liście nie zależy od strefy maszyny.
final _when = DateTime(2026, 12, 24, 10, 30);

Account _account(Session session, DownloadLog log) {
  final api = MockRestApi();
  when(() => api.session).thenReturn(session);
  final realtime = MockRealtime();
  when(() => realtime.events).thenAnswer((_) => const Stream.empty());
  when(() => realtime.statusChanges).thenAnswer((_) => const Stream.empty());
  return testAccount(
    api: api,
    realtime: realtime,
    data: FakeAccountRepository(),
    mediaClient: FakeMediaClient(),
    downloads: log,
  );
}

/// Menedżer pobrań (SYS-09): dwa konta, trwające, gotowe, przerwane po restarcie,
/// nieudane i przerwane przez użytkownika.
void main() {
  setUpAll(loadGoldenFonts);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('lista pobrań: $id, ${profile.name}', (tester) async {
        // Wpis trwający przed „restartem” wraca jako przerwany.
        final store = MemoryDownloadRecordStore();
        DownloadLog(store: store, now: () => _when).started(
          handle: _Handle(),
          link: '/file-upload/A/zrzut-bazy.sql',
          name: 'zrzut-bazy.sql',
          size: 52000000,
        );
        final annaLog = DownloadLog(store: store, now: () => _when);
        await annaLog.load();
        final running = annaLog.started(
          handle: _Handle(),
          link: '/file-upload/A/raport-kwartalny.pdf',
          name: 'raport-kwartalny.pdf',
          size: 4200000,
        );
        annaLog.progress(running, 1300000, 4200000);
        final done = annaLog.started(
          handle: _Handle(),
          link: '/file-upload/A/notatki.md',
          name: 'notatki.md',
          size: 12400,
        );
        annaLog.finished(
          done,
          savedTo: Uri.parse('content://pobrane/notatki.md'),
        );
        final ewaLog = DownloadLog(now: () => _when);
        final failed = ewaLog.started(
          handle: _Handle(),
          link: '/file-upload/B/serwer.log',
          name: 'serwer.log',
        );
        ewaLog.failed(failed);
        final cancelled = ewaLog.started(
          handle: _Handle(),
          link: '/file-upload/B/film.mp4',
          name: 'film.mp4',
        );
        ewaLog.cancelled(cancelled);

        final anna = _account(testSession(userId: 'uAnna'), annaLog);
        final ewa = _account(
          testSession(
            userId: 'uEwa',
            username: 'ewa',
            baseUrl: Uri.parse('https://dom.example.org'),
          ),
          ewaLog,
        );
        addTearDown(anna.close);
        addTearDown(ewa.close);
        final cubit = _MockSessionCubit();
        final states = StreamController<SessionState>();
        addTearDown(states.close);
        whenListen(
          cubit,
          states.stream,
          initialState: SessionState(
            status: SessionStatus.loggedIn,
            account: anna,
            accounts: [
              for (final a in [anna, ewa])
                AccountEntry(a.session, AccountEntryStatus.open, account: a),
            ],
            activeKey: anna.session.accountKey,
          ),
        );
        final theme = RcThemes.byId(
          id,
          metrics: RcMetrics.forProfile(profile),
        )!;
        await expectGoldenFrames(
          tester,
          theme: theme,
          screens: [
            BlocProvider<SessionCubit>.value(
              value: cubit,
              child: DownloadsPage(desktop: profile == RcInputProfile.desktop),
            ),
          ],
          file: goldenPath('downloads', id, profile),
        );
      });
    }
  }
}
