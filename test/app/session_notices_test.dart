import 'package:bloc_test/bloc_test.dart';
import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/app/widgets.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';

class _MockSessionCubit extends MockCubit<SessionState>
    implements SessionCubit {}

void main() {
  final active = testSession();
  final background = testSession(
    userId: 'u2',
    baseUrl: Uri.parse('https://dom.example.org'),
  );

  Future<_MockSessionCubit> pump(
    WidgetTester tester, {
    required bool keysReset,
  }) async {
    final cubit = _MockSessionCubit();
    when(() => cubit.state).thenReturn(
      SessionState(
        status: SessionStatus.tokenRejected,
        rejected: active,
        accounts: [
          AccountEntry(active, AccountEntryStatus.rejected),
          AccountEntry(
            background,
            AccountEntryStatus.rejected,
            keysReset: keysReset,
          ),
        ],
        activeKey: active.accountKey,
      ),
    );
    when(() => cubit.activate(any())).thenAnswer((_) async {});
    await tester.pumpWidget(
      MaterialApp(
        theme: themesFor(
          AppThemeMode.light,
          platform: TargetPlatform.linux,
        ).theme,
        locale: const Locale('pl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: BlocProvider<SessionCubit>.value(
            value: cubit,
            child: const SessionNotices(),
          ),
        ),
      ),
    );
    return cubit;
  }

  testWidgets(
    'konto w tle po resecie kluczy: komunikat o resecie, nie o wygaśnięciu',
    (tester) async {
      await pump(tester, keysReset: true);

      expect(
        find.textContaining('Klucze szyfrowania na dom.example.org'),
        findsOneWidget,
      );
      expect(find.textContaining('Sesja na dom.example.org'), findsNothing);
      final bar = tester.widget<NoticeBar>(
        find.ancestor(
          of: find.textContaining('dom.example.org'),
          matching: find.byType(NoticeBar),
        ),
      );
      expect(bar.icon, RcIcons.key);
    },
  );

  testWidgets(
    'konto w tle z wygasłą sesją: przycisk prowadzi do jego logowania',
    (tester) async {
      final cubit = await pump(tester, keysReset: false);

      expect(find.textContaining('Sesja na dom.example.org wygasła'), findsOne);
      await tester.tap(find.widgetWithText(RcButton, 'Zaloguj się'));
      verify(() => cubit.activate(background.accountKey)).called(1);
    },
  );
}
