// ARC-04: zapis historii do pliku i przywrócenie na stronie „Historia na tym urządzeniu”.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/local_search/archive_transfer.dart';
import 'package:flutchat/src/media/kept_files.dart';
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

KeptFile _kept(String key, String messageId) =>
    KeptFile(key: key, messageId: messageId, rid: 'r1', ts: DateTime.utc(2026));

/// Plik archiwum tego konta (albo innego użytkownika), z kopiami [files].
Future<Uint8List> _archiveFile({String? userId, MemoryKeptFiles? files}) async {
  final out = BytesBuilder();
  final session = testSession();
  await ArchiveTransfer(
    archive: FakeArchive()..exported = _batches,
    server: session.baseUrl,
    userId: userId ?? session.userId,
    kept: files,
  ).export(_password, files: files != null).forEach(out.add);
  return out.takeBytes();
}

/// Plik z dwiema kopiami: małą (10 B) i dużą (5000 B).
Future<Uint8List> _fileWithLargeCopy() => _archiveFile(
  files: MemoryKeptFiles()
    ..put(_kept('/file-upload/a/maly.png', 'm1'), List.filled(10, 1))
    ..put(_kept('/file-upload/b/duzy.mp4', 'm2'), List.filled(5000, 2)),
);

void main() {
  Future<LocalSearchDeps> open(
    WidgetTester tester, {
    Size size = const Size(900, 1600),
    double textScale = 1,
    bool web = false,
    MemoryKeptFiles? kept,
  }) async {
    final deps = LocalSearchDeps();
    deps.accounts.mediaCache = KeptMemoryCache(kept ?? MemoryKeptFiles());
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

  testWidgets('zapis: kopie z opuszczonych pokoi szyfrowanych pominięte i '
      'wynik o tym mówi', (tester) async {
    final kept = MemoryKeptFiles()
      ..put(_kept('/file-upload/a/obraz.png', 'm1'), [1, 2, 3])
      ..put(_kept('/file-upload/b/tajny.pdf', 'm2'), [4, 5, 6]);
    final deps = await open(tester, kept: kept);
    deps.archive.locked = {'m2'};
    await tap(tester, find.text('Zapisz do pliku'));
    await tester.enterText(entryField('Hasło do pliku'), _password);
    await tester.enterText(entryField('Powtórz hasło'), _password);
    await tester.tap(find.textContaining('Dołącz kopie plików'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
    await settleWork(tester);
    expect(
      status(
        'Zapisano plik. Wiadomości w pliku: 2. Pominięte kopie plików z '
        'opuszczonych pokoi szyfrowanych: 1.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('przywrócenie: kopie z pokoi szyfrowanych, które trafiają tu do '
      'opuszczonych, pominięte i policzone w wyniku', (tester) async {
    final file = (await tester.runAsync(_fileWithLargeCopy))!;
    final kept = MemoryKeptFiles();
    final deps = await open(tester, kept: kept);
    deps.archive.locked = {'m2'};
    deps.files.toPick = (name: 'historia.flutarch', bytes: file);
    await tap(tester, find.text('Przywróć z pliku'));
    await tester.enterText(entryField('Hasło do pliku'), _password);
    await tester.pump();
    await tester.tap(find.text('Przywróć'));
    await tester.pumpAndSettle();
    await settleWork(tester);
    const text =
        'Przywrócono. Nowe wiadomości: 2, kopie plików: 1. Pominięte kopie '
        'plików z opuszczonych pokoi szyfrowanych: 1. Bez klucza pokoju nie '
        'dałoby się ich otworzyć.';
    expect(status(text), findsOneWidget);
    expect(kept.has('/file-upload/b/duzy.mp4'), isFalse);
    expect(kept.has('/file-upload/a/maly.png'), isTrue);
  });

  group('przywrócenie kopii większych niż limit jednego pliku', () {
    Future<(LocalSearchDeps, MemoryKeptFiles)> openWithLimit(
      WidgetTester tester, {
      Size size = const Size(900, 1600),
      double textScale = 1,
    }) async {
      final file = (await tester.runAsync(_fileWithLargeCopy))!;
      final kept = MemoryKeptFiles();
      final deps = await open(
        tester,
        kept: kept,
        size: size,
        textScale: textScale,
      );
      deps.archive.files = const KeptFilesSettings(
        mode: KeptFilesMode.all,
        maxBytes: null,
        maxFileBytes: 1024,
      );
      deps.files.toPick = (name: 'historia.flutarch', bytes: file);
      return (deps, kept);
    }

    Future<void> startRestore(WidgetTester tester) async {
      await tap(tester, find.text('Przywróć z pliku'));
      await tester.enterText(entryField('Hasło do pliku'), _password);
      await tester.pump();
      await tester.tap(find.text('Przywróć'));
      await tester.pumpAndSettle();
      await settleWork(tester);
    }

    const body =
        'Kopie plików większe niż limit jednego pliku na tym urządzeniu '
        '(1 KB): 1, razem 4,9 KB. Przywrócić je mimo limitu? Limit miejsca '
        'na wszystkie kopie nadal obowiązuje.';

    testWidgets('pytanie przed zapisem; pominięcie liczone w wyniku', (
      tester,
    ) async {
      final (deps, kept) = await openWithLimit(tester);
      await startRestore(tester);
      expect(find.text('Duże pliki w archiwum'), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      expect(deps.archive.restored, isEmpty);

      await tester.tap(find.text('Pomiń duże pliki'));
      await tester.pumpAndSettle();
      await settleWork(tester);
      expect(
        status(
          'Przywrócono. Nowe wiadomości: 2, kopie plików: 1. Pominięte kopie '
          'plików, które nie mieszczą się w limitach miejsca: 1.',
        ),
        findsOneWidget,
      );
      expect(kept.has('/file-upload/b/duzy.mp4'), isFalse);
      expect(kept.has('/file-upload/a/maly.png'), isTrue);
    });

    testWidgets('przywrócenie mimo limitu zapisuje duży plik', (tester) async {
      final (_, kept) = await openWithLimit(tester);
      await startRestore(tester);
      await tester.tap(find.text('Przywróć mimo limitu'));
      await tester.pumpAndSettle();
      await settleWork(tester);
      expect(
        status('Przywrócono. Nowe wiadomości: 2, kopie plików: 2.'),
        findsOneWidget,
      );
      expect(kept.has('/file-upload/b/duzy.mp4'), isTrue);
    });

    testWidgets('Escape zamyka pytanie: przywracanie przerwane bez zmian', (
      tester,
    ) async {
      final (deps, kept) = await openWithLimit(tester);
      await startRestore(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await settleWork(tester);
      expect(find.text('Duże pliki w archiwum'), findsNothing);
      expect(deps.archive.restored, isEmpty);
      expect(kept.entries, isEmpty);
      expect(status('Przywrócono'), findsNothing);
      // Przyciski znów dostępne.
      expect(
        tester.getSemantics(find.text('Przywróć z pliku')),
        isSemantics(isButton: true, isEnabled: true),
      );
    });

    testWidgets('czytnik ekranu i klawiatura: tytuł, treść, przyciski', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final (_, kept) = await openWithLimit(tester);
      await startRestore(tester);
      expect(find.text(body), findsOneWidget);
      for (final label in ['Pomiń duże pliki', 'Przywróć mimo limitu']) {
        expect(
          tester.getSemantics(find.text(label)),
          isSemantics(label: label, isButton: true, isEnabled: true),
        );
      }
      final restore = find.text('Przywróć mimo limitu');
      Focus.of(tester.element(restore)).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await settleWork(tester);
      expect(kept.has('/file-upload/b/duzy.mp4'), isTrue);
      handle.dispose();
    });

    for (final scale in [1.5, 2.0]) {
      testWidgets('320 px, tekst ×$scale: pytanie bez przepełnienia', (
        tester,
      ) async {
        await openWithLimit(
          tester,
          size: const Size(320, 900),
          textScale: scale,
        );
        await startRestore(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Duże pliki w archiwum'), findsOneWidget);
        await tester.tap(find.text('Pomiń duże pliki'));
        await tester.pumpAndSettle();
        await settleWork(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('po przywróceniu liczby miejsca na urządzeniu od razu '
      'aktualne', (tester) async {
    final file = (await tester.runAsync(_archiveFile))!;
    final deps = await open(tester);
    expect(find.textContaining('Wiadomości: 0,'), findsOneWidget);
    deps.archive.usageValue = const LocalStorageUsage(
      messages: 2,
      archived: 0,
      bytes: 0,
    );
    deps.files.toPick = (name: 'historia.flutarch', bytes: file);
    await tap(tester, find.text('Przywróć z pliku'));
    await tester.enterText(entryField('Hasło do pliku'), _password);
    await tester.pump();
    await tester.tap(find.text('Przywróć'));
    await tester.pumpAndSettle();
    await settleWork(tester);
    expect(find.textContaining('Wiadomości: 2,'), findsOneWidget);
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
