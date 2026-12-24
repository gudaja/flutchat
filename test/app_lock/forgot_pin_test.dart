import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/theme.dart';
import 'package:flutchat/src/app_lock/forgot_pin.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fakes.dart';

void main() {
  test(
    '„Nie pamiętam kodu” nie kasuje kodu, gdy któreś konto zostało',
    () async {
      final anna = testSession();
      final bartek = testSession(userId: 'u2', username: 'bartek');
      final slow = Completer<void>();
      final accounts = FakeAccounts()
        ..stubApi = (api) {
          // Wylogowanie Anny trwa (wolna sieć), zanim ktoś wybierze „Nie pamiętam kodu”.
          if (api.session.userId == anna.userId) {
            when(api.logout).thenAnswer((_) => slow.future);
          }
        };
      final session = SessionCubit(
        store: MemorySessionStore([anna, bartek]),
        accountFactory: accounts.call,
      );
      addTearDown(session.close);
      await session.restore();
      unawaited(session.logOutAccount(anna.accountKey));
      await pumpEventQueue();

      var reset = false;
      await ForgotPinActions.forSession(
        session,
        afterLogout: () async => reset = true,
      ).logOutAll();
      expect(session.state.accounts.map((e) => e.key), [anna.accountKey]);
      expect(reset, isFalse, reason: 'konto Anny dalej otwarte, kod zostaje');
      slow.complete();
    },
  );
  test(
    'nieskasowana sesja: „Nie pamiętam kodu” zgłasza błąd i kod zostaje',
    () async {
      final anna = testSession();
      final store = _UndeletableStore([anna]);
      final session = SessionCubit(
        store: store,
        accountFactory: FakeAccounts().call,
      );
      addTearDown(session.close);
      await session.restore();

      var reset = false;
      final actions = ForgotPinActions.forSession(
        session,
        afterLogout: () async => reset = true,
        sessions: store,
      );
      await expectLater(actions.logOutAll(), throwsA(isA<ForgetIncomplete>()));
      expect(session.state.accounts, isEmpty, reason: 'konto wylogowane');
      expect(reset, isFalse, reason: 'sesja wróciłaby po restarcie bez kodu');
      expect(await store.readAll(), [anna]);

      store.failing = false;
      await actions.logOutAll();
      expect(reset, isTrue);
      expect(await store.readAll(), isEmpty);
    },
  );

  testWidgets('okno mówi o nieskasowanej sesji i pozwala spróbować ponownie', (
    tester,
  ) async {
    var attempts = 0;
    final actions = ForgotPinActions(
      summary: () async => const ForgetSummary(accounts: 1),
      logOutAll: () async {
        attempts++;
        if (attempts == 1) throw const ForgetIncomplete();
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: themesFor(AppThemeMode.light).theme,
        locale: const Locale('pl'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showForgotPinDialog(context, actions),
              child: const Text('otwórz'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('otwórz'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wyloguj konto'));
    await tester.pumpAndSettle();

    expect(find.text('Nie udało się usunąć sesji'), findsOneWidget);
    expect(find.textContaining('Kod PIN zostaje'), findsOneWidget);
    await tester.tap(find.text('Spróbuj ponownie'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Nie udało się usunąć sesji'), findsNothing);
  });
}

/// Magazyn sesji, który nie potrafi skasować wpisu (zablokowany pęk kluczy).
final class _UndeletableStore extends MemorySessionStore
    implements DeletionAware {
  _UndeletableStore(super.sessions);

  bool failing = true;
  final _undeleted = <String>{};

  @override
  Set<String> get undeleted => _undeleted;

  @override
  Future<void> delete(String accountKey) async {
    if (failing) {
      _undeleted.add(accountKey);
      throw const SessionDeleteFailed();
    }
    _undeleted.remove(accountKey);
    await super.delete(accountKey);
  }

  @override
  Future<bool> retryDeletes() async {
    for (final key in _undeleted.toList()) {
      try {
        await delete(key);
      } on SessionDeleteFailed {
        // zostaje
      }
    }
    return _undeleted.isEmpty;
  }
}
