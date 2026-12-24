import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/profile/own_account_cubit.dart';
import 'package:flutchat/src/profile/profile_cubit.dart';
import 'package:flutchat/src/profile/profile_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/profile_fakes.dart';
import 'account_harness.dart';
import '../helpers/focus_helpers.dart';

Finder _field(String label) =>
    find.byWidgetPredicate((w) => w is RcTextField && w.label == label);

Finder _input(String label) =>
    find.descendant(of: _field(label), matching: find.byType(EditableText));

void main() {
  late AccountDeps deps;

  setUp(() => deps = AccountDeps());
  tearDown(() => deps.dispose());

  Future<void> open(
    WidgetTester tester, {
    double scale = 1,
    bool allowDelete = true,
    MediaPicker? picker,
    Object? erasureType,
  }) async {
    await tester.pumpWidget(
      accountApp(
        profileScreen(
          deps,
          allowDelete: allowDelete,
          picker: picker,
          erasureType: erasureType,
        ),
        scale: scale,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('pola z profilu, zapis zmienionego imienia', (tester) async {
    await open(tester);

    expect(find.text('Anna Nowak'), findsOneWidget);
    expect(find.text('anna@example.com'), findsOneWidget);
    expect(find.text('Adres potwierdzony'), findsOneWidget);
    expect(find.text('Zapisz zmiany'), findsNothing);

    await tester.enterText(_input('Imię i nazwisko'), 'Anna Kowalska');
    await tester.pumpAndSettle();
    expect(deps.guard.attach(() => false), isNotNull);

    await tester.tap(find.text('Zapisz zmiany'));
    await tester.pumpAndSettle();

    expect(deps.rest.updates.single.value.name, 'Anna Kowalska');
    expect(find.text('Zapisano zmiany.'), findsOneWidget);
    expect(find.text('Zapisz zmiany'), findsNothing);
  });

  testWidgets('anulowanie przywraca wartości z profilu', (tester) async {
    await open(tester);
    await tester.enterText(_input('Pseudonim'), 'Ania');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();

    expect(find.text('Ania'), findsNothing);
    expect(deps.profile.state.isDirty, isFalse);
  });

  testWidgets('zmiana e-maila: hasło w jednym oknie, potem zapis', (
    tester,
  ) async {
    var asked = false;
    deps.rest.onUpdate = (change, code) {
      if (code == null) {
        asked = true;
        throw twoFactorRequired(TwoFactorMethod.password);
      }
      return applyChange(deps.rest.current, change);
    };
    await open(tester);

    await tester.enterText(_input('E-mail'), 'nowy@example.com');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zapisz zmiany'));
    await tester.pumpAndSettle();

    expect(asked, isTrue);
    expect(find.text('Potwierdź operację hasłem.'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(RcPasswordField),
        matching: find.byType(EditableText),
      ),
      'tajne-haslo',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.byType(RcModal), findsNothing);
    final last = deps.rest.updates.last;
    expect(last.value.email, 'nowy@example.com');
    expect(last.twoFactor?.method, TwoFactorMethod.password);
    expect(find.text('Zapisano zmiany.'), findsOneWidget);
  });

  testWidgets('zły kod w oknie drugiego składnika: pole puste i z fokusem', (
    tester,
  ) async {
    deps.rest.onUpdate = (change, code) {
      if (code?.code == '123456') {
        return applyChange(deps.rest.current, change);
      }
      throw twoFactorRequired(TwoFactorMethod.totp, invalid: code != null);
    };
    await open(tester);
    await tester.enterText(_input('E-mail'), 'nowy@example.com');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zapisz zmiany'));
    await tester.pumpAndSettle();

    final code = find.descendant(
      of: find.byType(RcModal),
      matching: find.byType(EditableText),
    );
    EditableText field() => tester.widget<EditableText>(code);
    // Enter zdejmuje fokus z pola; po każdym złym kodzie wraca do niego, a pole jest puste.
    for (final wrong in ['000000', '111111']) {
      await tester.enterText(code, wrong);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Nieprawidłowy kod. Spróbuj ponownie.'), findsOneWidget);
      expect(field().controller.text, isEmpty, reason: wrong);
      expect(field().focusNode.hasFocus, isTrue, reason: wrong);
    }

    await tester.enterText(code, '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(RcModal), findsNothing);
    expect(deps.rest.updates.last.value.email, 'nowy@example.com');
  });

  testWidgets('pola zablokowane przez serwer są wyłączone z opisem', (
    tester,
  ) async {
    deps.settings = ServerSettings({
      ...testProfileSettings.values,
      'Accounts_AllowRealNameChange': false,
      'Accounts_AllowUserAvatarChange': false,
    });
    await open(tester);

    final name = tester.widget<RcTextField>(_field('Imię i nazwisko'));
    expect(name.enabled, isFalse);
    expect(name.description, 'Serwer nie pozwala zmieniać tego pola.');
    expect(find.text('Serwer nie pozwala zmieniać awatara.'), findsOneWidget);
    expect(find.text('Wgraj zdjęcie'), findsNothing);
  });

  testWidgets('zajęta nazwa użytkownika: błąd pod polem, bez zapisu', (
    tester,
  ) async {
    deps.rest.usernames['zajeta'] = false;
    await open(tester);

    await tester.enterText(_input('Nazwa użytkownika'), 'zajeta');
    await tester.pumpAndSettle();

    expect(find.text('Ta nazwa jest zajęta.'), findsOneWidget);
    final save = tester.widget<RcButton>(
      find.widgetWithText(RcButton, 'Zapisz zmiany'),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('awatar z pliku: podgląd, zapis po „Zapisz”', (tester) async {
    await open(
      tester,
      picker: FakePicker([
        BytesMediaSource('ja.png', pngPixel, mimeType: 'image/png'),
      ]),
    );

    await tester.tap(find.text('Wgraj zdjęcie'));
    await tester.pumpAndSettle();

    expect(deps.profile.state.avatarDraft, isA<AvatarFileDraft>());
    expect(
      find.bySemanticsLabel('Nowe zdjęcie profilowe (podgląd)'),
      findsOneWidget,
    );
    expect(deps.rest.avatarCalls, isEmpty);

    await tester.tap(find.text('Zapisz zmiany'));
    await tester.pumpAndSettle();

    expect(deps.rest.avatarCalls, ['file:ja.png:${pngPixel.length}']);
    expect(deps.profile.state.avatarDraft, isNull);
  });

  testWidgets('awatar z pliku innego typu: komunikat, bez podglądu', (
    tester,
  ) async {
    await open(
      tester,
      picker: FakePicker([
        BytesMediaSource('ja.svg', pngPixel, mimeType: 'image/svg+xml'),
      ]),
    );

    await tester.tap(find.text('Wgraj zdjęcie'));
    await tester.pumpAndSettle();

    expect(deps.profile.state.avatarDraft, isNull);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('awatar z adresu: Enter w polu, zły adres to błąd', (
    tester,
  ) async {
    await open(tester);

    await tester.enterText(_input('Użyj adresu URL jako awatara'), 'ftp://x');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Nieprawidłowy adres obrazu.'), findsOneWidget);

    await tester.enterText(
      _input('Użyj adresu URL jako awatara'),
      'https://example.com/a.png',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(
      deps.profile.state.avatarDraft,
      isA<AvatarUrlDraft>().having(
        (d) => d.url.toString(),
        'url',
        'https://example.com/a.png',
      ),
    );
  });

  testWidgets('niepotwierdzony e-mail: ponowne wysłanie linku', (tester) async {
    deps = AccountDeps(
      profile: const UserProfile(
        id: 'u1',
        username: 'anna',
        emails: [UserEmail('anna@example.com')],
        hasPassword: true,
      ),
    );
    await open(tester);

    expect(find.text('Adres niepotwierdzony'), findsOneWidget);
    await tapVisible(tester, find.text('Wyślij ponownie link potwierdzający'));
    await tester.pumpAndSettle();

    expect(deps.own.calls, ['verify:anna@example.com']);
    expect(find.text('Wysłano link potwierdzający.'), findsOneWidget);
  });

  testWidgets('wylogowanie z innych miejsc', (tester) async {
    await open(tester);
    await tapVisible(tester, find.text('Wyloguj z innych miejsc'));
    await tester.pumpAndSettle();

    expect(deps.own.calls, ['logoutOthers']);
    expect(find.text('Wylogowano z innych miejsc.'), findsOneWidget);
  });

  testWidgets('usunięcia konta nie ma, gdy serwer nie pozwala', (tester) async {
    await open(tester, allowDelete: false);
    expect(find.text('Usuń moje konto'), findsNothing);
  });

  testWidgets(
    'usunięcie konta: złe hasło, potem jedyny właściciel i zgoda tym samym hasłem',
    (tester) async {
      deps.own.deleteResults.addAll([
        const RcApiException(
          'error-invalid-password',
          code: 'error-invalid-password',
        ),
        const RcLastOwnerException(
          'user-last-owner',
          changeOwner: ['zespol'],
          removed: ['pusty'],
        ),
        null,
      ]);
      await open(tester);

      await tapVisible(tester, find.text('Usuń moje konto'));
      await tester.pumpAndSettle();
      final password = find.descendant(
        of: find.byType(RcPasswordField),
        matching: find.byType(EditableText),
      );
      await tester.enterText(password, 'zle');
      await tester.pump();
      await tester.tap(find.widgetWithText(RcButton, 'Usuń konto'));
      await tester.pumpAndSettle();
      expect(find.text('Nieprawidłowe hasło.'), findsOneWidget);

      await tester.enterText(password, 'dobre');
      await tester.pump();
      await tester.tap(find.widgetWithText(RcButton, 'Usuń konto'));
      await tester.pumpAndSettle();

      expect(find.text('Jesteś jedynym właścicielem pokoi'), findsOneWidget);
      expect(focusedButtonText(), 'Anuluj');
      expect(find.textContaining('zespol'), findsOneWidget);
      expect(find.textContaining('pusty'), findsOneWidget);
      expect(deps.deletions, isEmpty);

      await tester.tap(find.widgetWithText(RcButton, 'Usuń konto'));
      await tester.pumpAndSettle();

      expect(deps.own.calls, ['delete:false', 'delete:false', 'delete:true']);
      expect(deps.own.deleteCredentials, ['zle', 'dobre', 'dobre']);
      expect(deps.deletions, ['wylogowanie']);
      expect(find.byType(RcModal), findsNothing);
    },
  );

  for (final (type, warning) in [
    (null, 'Konto i wszystkie Twoje wiadomości zostaną usunięte.'),
    ('Delete', 'Konto i wszystkie Twoje wiadomości zostaną usunięte.'),
    ('Keep', 'Twoje wiadomości pozostaną widoczne.'),
    ('Unlink', 'z Twoich wiadomości zniknie nazwa autora.'),
  ]) {
    testWidgets('ostrzeżenie przed usunięciem zależy od Message_ErasureType: '
        '$type', (tester) async {
      await open(tester, erasureType: type);
      await tapVisible(tester, find.text('Usuń moje konto'));
      await tester.pumpAndSettle();

      expect(find.textContaining(warning), findsOneWidget);
    });
  }

  testWidgets(
    'usunięcie konta w trakcie wylogowania: komunikat, okno zostaje',
    (tester) async {
      final busy = OwnAccountCubit(
        api: deps.own,
        runDeletion: (_) async => false,
      );
      addTearDown(busy.close);
      await tester.pumpWidget(
        accountApp(
          MultiBlocProvider(
            providers: [
              BlocProvider.value(value: deps.profile),
              BlocProvider.value(value: busy),
            ],
            child: ProfileView(
              ownAccount: true,
              allowDeleteAccount: true,
              leaveGuard: deps.guard,
              picker: FakePicker(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Usuń moje konto'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(RcPasswordField),
          matching: find.byType(EditableText),
        ),
        'dobre',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(RcButton, 'Usuń konto'));
      await tester.pumpAndSettle();

      expect(
        find.text('Trwa wylogowanie, więc konta nie usunięto.'),
        findsOneWidget,
      );
      expect(find.byType(RcModal), findsOneWidget);
    },
  );

  testWidgets('usunięcie konta: po złym haśle fokus wraca do pola', (
    tester,
  ) async {
    deps.own.deleteResults.add(
      const RcApiException(
        'error-invalid-password',
        code: 'error-invalid-password',
      ),
    );
    await open(tester);
    await tapVisible(tester, find.text('Usuń moje konto'));
    await tester.pumpAndSettle();
    final password = find.descendant(
      of: find.byType(RcPasswordField),
      matching: find.byType(EditableText),
    );

    await tester.enterText(password, 'zle');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Nieprawidłowe hasło.'), findsOneWidget);
    expect(tester.widget<EditableText>(password).focusNode.hasFocus, isTrue);
  });

  testWidgets('pole własne: etykieta serwera i odmowa przy polu (NAP-04)', (
    tester,
  ) async {
    deps.dispose();
    deps = AccountDeps(
      settings: ServerSettings({
        ...testProfileSettings.values,
        'Accounts_CustomFields':
            '{"pokoj":{"type":"text","label":"Numer pokoju","maxLength":9}}',
      }),
    );
    deps.rest.onUpdate = (change, code) => throw const RcApiException(
      'x',
      code: 'error-user-registration-custom-field',
      serverReason: 'Min length of field pokoj 3',
    );
    await open(tester);

    expect(_field('Numer pokoju'), findsOneWidget);
    expect(_field('pokoj'), findsNothing);
    await tester.enterText(_input('Numer pokoju'), '7');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.tap(find.text('Zapisz zmiany'));
    await tester.pumpAndSettle();

    expect(find.text('Serwer odrzucił pole „Numer pokoju”.'), findsOneWidget);
    expect(
      tester.widget<RcTextField>(_field('Numer pokoju')).errorText,
      'Co najmniej 3 znaków.',
    );
    expect(
      tester.widget<EditableText>(_input('Numer pokoju')).focusNode.hasFocus,
      isTrue,
    );

    await tester.enterText(_input('Numer pokoju'), '701');
    await tester.pumpAndSettle();
    expect(
      tester.widget<RcTextField>(_field('Numer pokoju')).errorText,
      isNull,
    );
  });

  testWidgets('niezapisane zmiany: pytanie przed wyjściem', (tester) async {
    await open(tester);
    final context = tester.element(find.byType(RcTextField).first);
    expect(await deps.guard.confirmLeave(context), isTrue);

    await tester.enterText(_input('Pseudonim'), 'Ania');
    await tester.pumpAndSettle();
    final leave = deps.guard.confirmLeave(context);
    await tester.pumpAndSettle();
    expect(find.text('Niezapisane zmiany'), findsOneWidget);
    expect(focusedButtonText(), 'Wróć do edycji');
    await tester.tap(find.text('Wróć do edycji'));
    await tester.pumpAndSettle();
    expect(await leave, isFalse);

    final discard = deps.guard.confirmLeave(context);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Odrzuć zmiany'));
    await tester.pumpAndSettle();
    expect(await discard, isTrue);
  });

  testWidgets('Tab przechodzi przez pola w kolejności formularza', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_input('Imię i nazwisko'));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      tester
          .widget<EditableText>(_input('Nazwa użytkownika'))
          .focusNode
          .hasFocus,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      tester.widget<EditableText>(_input('Pseudonim')).focusNode.hasFocus,
      isTrue,
    );
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('skala tekstu $scale i okno 320 bez przepełnień', (
      tester,
    ) async {
      setWindow(tester, 320, 640);
      await open(tester, scale: scale);
      await tester.enterText(_input('Imię i nazwisko'), 'Anna K.');
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Zapisz zmiany'), findsOneWidget);
      await tester.ensureVisible(find.text('Usuń moje konto'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('semantyka: nagłówek strony i etykiety pól', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);

    expect(
      tester.getSemantics(find.text('Profil').first),
      matchesSemantics(label: 'Profil', isHeader: true),
    );
    expect(find.bySemanticsLabel('Zdjęcie profilowe'), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('Nazwa użytkownika')), findsWidgets);
    semantics.dispose();
  });
}
