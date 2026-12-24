// ARC-04: zapis historii do pliku i przywrócenie na stronie „Historia na tym urządzeniu”.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/archive_transfer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import '../helpers/local_search_fakes.dart';
import '../helpers/media_fakes.dart';
import '../login/entry_harness.dart' show entryField, setView;
import 'local_search_harness.dart';

const _password = 'hasło pliku';

Json _row(String id) => {
  'id': id,
  'rid': 'r1',
  'ts': 1000,
  'json': jsonEncode({
    '_id': id,
    'rid': 'r1',
    'msg': 'treść $id',
    'ts': '2026-01-01T00:00:00.000Z',
    'u': {'_id': 'u1', 'username': 'ala'},
  }),
};

final _batches = [
  ArchiveBatch(messages: [_row('m1'), _row('m2')]),
];

/// Plik archiwum tego konta (albo innego użytkownika).
Future<Uint8List> _archiveFile({String? userId}) async {
  final out = BytesBuilder();
  final session = testSession();
  await ArchiveTransfer(
    archive: FakeArchive()..exported = _batches,
    server: session.baseUrl,
    userId: userId ?? session.userId,
  ).export(_password).forEach(out.add);
  return out.takeBytes();
}

void main() {
  Future<LocalSearchDeps> open(
    WidgetTester tester, {
    Size size = const Size(900, 1600),
    double textScale = 1,
    bool web = false,
  }) async {
    final deps = LocalSearchDeps();
    deps.accounts.mediaCache = KeptMemoryCache(MemoryKeptFiles());
    deps.archive
      ..enabled = true
      ..exported = _batches;
    await deps.start();
    setView(tester, size, textScale: textScale);
    await tester.pumpWidget(deps.app(location: Routes.deviceHistory, web: web));
    await tester.pumpAndSettle();
    return deps;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  // Szyfrowanie i PBKDF2 idą poza zegarem testu.
  Future<void> settleWork(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Finder status(String text) => find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        (w.properties.liveRegion ?? false) &&
        w.child is Text &&
        ((w.child! as Text).data ?? '').startsWith(text),
  );

  testWidgets(
    'zapis: hasło co najmniej 8 znaków, powtórzone, z kopiami plików; '
    'plik zaszyfrowany i wynik ogłoszony',
    (tester) async {
      final deps = await open(tester);
      await tap(tester, find.text('Zapisz do pliku'));
      expect(find.text('Zapis historii do pliku'), findsOneWidget);

      await tester.tap(find.text('Zapisz'));
      await tester.pumpAndSettle();
      expect(
        find.text('Hasło musi mieć co najmniej 8 znaków.'),
        findsOneWidget,
      );

      await tester.enterText(entryField('Hasło do pliku'), _password);
      await tester.enterText(entryField('Powtórz hasło'), 'inne hasło');
      await tester.pumpAndSettle();
      expect(find.text('Hasło musi mieć co najmniej 8 znaków.'), findsNothing);
      expect(find.text('Hasła się różnią.'), findsOneWidget);
      await tester.enterText(entryField('Powtórz hasło'), _password);
      await tester.tap(
        find.text(
          'Dołącz kopie plików (z pokoi szyfrowanych otworzą się tylko z kluczem pokoju)',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zapisz'));
      await tester.pumpAndSettle();
      expect(find.text('Zapis historii do pliku'), findsNothing);
      await settleWork(tester);

      final saved = deps.files.saved!;
      expect(
        deps.files.saves.single,
        matches(RegExp(r'^flutchat-.*\.flutarch$')),
      );
      expect(String.fromCharCodes(saved.sublist(0, 8)), 'FLUTARCH');
      expect(latin1.decode(saved), isNot(contains('treść')));
      expect(status('Zapisano plik. Wiadomości w pliku: 2.'), findsOneWidget);
    },
  );

  testWidgets('przywrócenie: złe hasło bez zmian, potem właściwe', (
    tester,
  ) async {
    final file = (await tester.runAsync(_archiveFile))!;
    final deps = await open(tester);
    deps.files.toPick = (name: 'historia.flutarch', bytes: file);

    await tap(tester, find.text('Przywróć z pliku'));
    expect(find.textContaining('Plik: historia.flutarch.'), findsOneWidget);
    await tester.enterText(entryField('Hasło do pliku'), 'złe hasło');
    await tester.pump();
    await tester.tap(find.text('Przywróć'));
    await tester.pumpAndSettle();
    await settleWork(tester);
    expect(status('Złe hasło. Nic nie zmieniono.'), findsOneWidget);
    expect(deps.archive.restored, isEmpty);
    // Kopia wybranego pliku (Android trzyma ją w pamięci podręcznej) znika po każdej próbie.
    expect(deps.files.released, 1);

    await tap(tester, find.text('Przywróć z pliku'));
    await tester.enterText(entryField('Hasło do pliku'), _password);
    await tester.pump();
    await tester.tap(find.text('Przywróć'));
    await tester.pumpAndSettle();
    await settleWork(tester);
    expect(
      status('Przywrócono. Nowe wiadomości: 2, kopie plików: 0.'),
      findsOneWidget,
    );
    expect(deps.archive.restoredIds, {'m1', 'm2'});
    expect(deps.files.released, 2);

    // Rezygnacja w oknie hasła też zwalnia kopię.
    await tap(tester, find.text('Przywróć z pliku'));
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();
    expect(deps.files.released, 3);
  });

  testWidgets('obcy plik i archiwum innego konta: komunikat, bez zmian', (
    tester,
  ) async {
    final other = (await tester.runAsync(() => _archiveFile(userId: 'ktoś')))!;
    final deps = await open(tester);

    Future<void> restore(List<int> bytes) async {
      deps.files.toPick = (name: 'plik.bin', bytes: bytes);
      await tap(tester, find.text('Przywróć z pliku'));
      await tester.enterText(entryField('Hasło do pliku'), _password);
      await tester.pump();
      await tester.tap(find.text('Przywróć'));
      await tester.pumpAndSettle();
      await settleWork(tester);
    }

    await restore(utf8.encode('zwykły tekst, nie archiwum'));
    expect(
      status('To nie jest plik z historią. Nic nie zmieniono.'),
      findsOneWidget,
    );
    await restore(other);
    expect(
      status('To historia innego konta albo serwera. Nic nie zmieniono.'),
      findsOneWidget,
    );
    final own = (await tester.runAsync(_archiveFile))!;
    await restore(own.sublist(0, own.length - 3));
    expect(
      status('Plik jest uszkodzony albo niepełny. Nic nie zmieniono.'),
      findsOneWidget,
    );
    expect(deps.archive.restored, isEmpty);
  });

  testWidgets('klawiatura: przycisk, pola hasła i zatwierdzenie bez myszy', (
    tester,
  ) async {
    final deps = await open(tester);
    final button = find.text('Zapisz do pliku');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    // Fokus na przycisku jak po Tab, potem Enter.
    final focus = Focus.of(tester.element(button));
    focus.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Zapis historii do pliku'), findsOneWidget);

    // Pole hasła ma fokus od razu; „dalej” przenosi do powtórzenia, „gotowe” zapisuje.
    tester.testTextInput.enterText(_password);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    tester.testTextInput.enterText(_password);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Zapis historii do pliku'), findsNothing);
    await settleWork(tester);
    expect(deps.files.saved, isNotNull);

    // Escape zamyka okno bez zapisu.
    await tap(tester, button);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Zapis historii do pliku'), findsNothing);
    expect(deps.files.saves, hasLength(1));
  });

  testWidgets(
    'czytnik ekranu: nagłówek sekcji, przyciski i pola z etykietami',
    (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(
        tester.getSemantics(find.text('Przeniesienie na inne urządzenie')),
        matchesSemantics(
          label: 'Przeniesienie na inne urządzenie',
          isHeader: true,
        ),
      );
      for (final label in ['Zapisz do pliku', 'Przywróć z pliku']) {
        expect(
          tester.getSemantics(find.text(label)),
          isSemantics(label: label, isButton: true, isEnabled: true),
        );
      }
      await tap(tester, find.text('Zapisz do pliku'));
      expect(
        tester.getSemantics(entryField('Hasło do pliku')),
        isSemantics(isTextField: true, isObscured: true, isFocused: true),
      );
      expect(
        tester.getSemantics(
          find.text(
            'Dołącz kopie plików (z pokoi szyfrowanych otworzą się tylko z kluczem pokoju)',
          ),
        ),
        isSemantics(
          label: 'Dołącz kopie plików (z pokoi szyfrowanych otworzą się tylko z kluczem pokoju)',
          hasCheckedState: true,
          isChecked: false,
        ),
      );
      handle.dispose();
    },
  );

  testWidgets('w przeglądarce bez kopii plików w pliku', (tester) async {
    await open(tester, web: true);
    await tap(tester, find.text('Zapisz do pliku'));
    expect(find.textContaining('Dołącz kopie plików'), findsNothing);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('320 px, tekst ×$scale: sekcja i okna bez przepełnienia', (
      tester,
    ) async {
      final deps = await open(
        tester,
        size: const Size(320, 900),
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Zapisz do pliku'));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Zapisz'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      deps.files.toPick = (name: 'historia-z-telefonu.flutarch', bytes: [1]);
      await tap(tester, find.text('Przywróć z pliku'));
      expect(tester.takeException(), isNull);
      await tester.enterText(entryField('Hasło do pliku'), _password);
      await tester.pump();
      await tester.tap(find.text('Przywróć'));
      await tester.pumpAndSettle();
      await settleWork(tester);
      expect(tester.takeException(), isNull);
      expect(
        status('To nie jest plik z historią. Nic nie zmieniono.'),
        findsOneWidget,
      );
    });
  }
}
