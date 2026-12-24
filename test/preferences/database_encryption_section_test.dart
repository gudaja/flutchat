// F-09: przełącznik szyfrowania bazy w preferencjach i ekran braku klucza.
import 'dart:io';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/storage/account_database.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutchat/src/storage/database_key_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import '../kierunek/rtl_app_harness.dart';
import '../storage/database_cipher_support.dart';

const _section = 'Szyfrowanie bazy na urządzeniu';
const _toggle = 'Szyfruj bazę wiadomości';

Future<void> _openSection(WidgetTester tester) async {
  final header = find.text(_section);
  await tester.ensureVisible(header);
  await tester.pumpAndSettle();
  await tester.tap(header);
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

RcToggle _switch(WidgetTester tester) => tester.widget<RcToggle>(
  find.descendant(
    of: find.ancestor(
      of: find.text(_toggle),
      matching: find.byType(MergeSemantics),
    ),
    matching: find.byType(RcToggle),
  ),
);

void main() {
  late Directory dir;
  late MemoryDatabaseKeyStore keys;
  late MemoryDatabaseEncryptionPreference preference;

  setUpAll(() => registerFallbackValue(Uri()));

  setUp(() {
    dir = Directory.systemTemp.createTempSync('f42_ui');
    keys = MemoryDatabaseKeyStore();
    preference = MemoryDatabaseEncryptionPreference();
  });

  tearDown(() => dir.deleteSync(recursive: true));

  DatabaseEncryption create() {
    final encryption = DatabaseEncryption(
      keys: keys,
      preference: preference,
      directory: () => dir.path,
      cipherAvailable: () async => true,
      supported: true,
    );
    addTearDown(encryption.dispose);
    return encryption;
  }

  testWidgets('włączenie i wyłączenie (z potwierdzeniem); opis zakresu', (
    tester,
  ) async {
    final encryption = create();
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      initialLocation: Routes.preferences,
      databaseEncryption: encryption,
    );
    await _openSection(tester);
    // Jedno zdanie przy przełączniku: co obejmuje, a czego nie (pliki).
    expect(
      find.textContaining('pamięć podręczna obrazów nie są szyfrowane'),
      findsOneWidget,
    );
    expect(_switch(tester).value, isFalse);

    await _tapVisible(tester, find.text(_toggle));
    expect(encryption.enabled, isTrue);
    expect(preference.value, isTrue);
    expect(_switch(tester).value, isTrue);

    await _tapVisible(tester, find.text(_toggle));
    expect(find.text('Wyłączyć szyfrowanie bazy?'), findsOneWidget);
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();
    expect(encryption.enabled, isTrue);

    await _tapVisible(tester, find.text(_toggle));
    await tester.tap(find.text('Wyłącz'));
    await tester.pumpAndSettle();
    expect(encryption.enabled, isFalse);
    expect(preference.value, isFalse);
  });

  testWidgets('bez magazynu haseł przełącznik jest nieaktywny z wyjaśnieniem', (
    tester,
  ) async {
    keys.isAvailable = false;
    final encryption = create();
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      initialLocation: Routes.preferences,
      databaseEncryption: encryption,
    );
    await _openSection(tester);
    expect(find.textContaining('GNOME Keyring albo KWallet'), findsOneWidget);
    expect(_switch(tester).onChanged, isNull);
  });

  testWidgets('bez szyfrowania w drzewie (przeglądarka) sekcji nie ma', (
    tester,
  ) async {
    await pumpRtlApp(
      tester,
      direction: TextDirection.ltr,
      initialLocation: Routes.preferences,
    );
    expect(find.text(_section), findsNothing);
  });

  testWidgets('błąd przełączenia trafia do obszaru na żywo; okno 320 px', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    preference.value = true;
    keys.failing = true;
    final encryption = create();
    await pumpRtlApp(
      tester,
      size: const Size(320, 640),
      direction: TextDirection.ltr,
      initialLocation: Routes.preferences,
      databaseEncryption: encryption,
    );
    // Nowa baza przy magazynie, który nie zapisuje klucza: zostaje jawna z komunikatem.
    await tester.runAsync(() => encryption.prepare(rtlFirma));
    await _openSection(tester);
    final notice = find.textContaining('nie jest zaszyfrowana');
    await tester.ensureVisible(notice);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSemantics(notice).flagsCollection.isLiveRegion, isTrue);
    semantics.dispose();
  });

  group('brak klucza', () {
    /// Zaszyfrowana baza konta [rtlFirma] i klucz, którego magazyn już nie ma.
    Future<void> lostKey(WidgetTester tester, DatabaseEncryption encryption) =>
        tester.runAsync(() async {
          final path =
              '${dir.path}/${accountDatabaseName(rtlFirma.accountKey)}.sqlite';
          await createSampleDatabase(path);
          final files = DatabaseFiles(
            dir.path,
            accountDatabaseName(rtlFirma.accountKey),
          );
          await convertDatabase(
            files,
            fromKey: null,
            toKey: generateDatabaseKey(),
          );
          await expectLater(
            encryption.prepare(rtlFirma),
            throwsA(isA<DatabaseKeyException>()),
          );
        });

    testWidgets('utrata: „Zacznij od nowa” dopiero po potwierdzeniu', (
      tester,
    ) async {
      final encryption = create();
      await pumpRtlApp(
        tester,
        direction: TextDirection.ltr,
        databaseEncryption: encryption,
      );
      await lostKey(tester, encryption);
      await tester.pumpAndSettle();
      final path =
          '${dir.path}/${accountDatabaseName(rtlFirma.accountKey)}.sqlite';

      expect(
        find.text('Nie da się odczytać lokalnej historii'),
        findsOneWidget,
      );
      expect(find.textContaining('anna (chat.example.com)'), findsOneWidget);
      await tester.tap(find.text('Zacznij od nowa'));
      await tester.pumpAndSettle();
      // Nic jeszcze nie zniknęło: najpierw ostrzeżenie.
      expect(File(path).existsSync(), isTrue);
      expect(find.textContaining('Tego nie da się cofnąć'), findsOneWidget);
      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();
      expect(File(path).existsSync(), isTrue);

      await tester.tap(find.text('Zacznij od nowa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usuń i zacznij od nowa'));
      await tester.pumpAndSettle();
      expect(File(path).existsSync(), isFalse);
      expect(encryption.problems, isEmpty);
      expect(find.text('Nie da się odczytać lokalnej historii'), findsNothing);
    });

    testWidgets('„Nie teraz” chowa ekran; preferencje pozwalają wrócić', (
      tester,
    ) async {
      final encryption = create();
      await pumpRtlApp(
        tester,
        direction: TextDirection.ltr,
        initialLocation: Routes.preferences,
        databaseEncryption: encryption,
      );
      await lostKey(tester, encryption);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Nie teraz'));
      await tester.pumpAndSettle();
      expect(find.text('Nie da się odczytać lokalnej historii'), findsNothing);
      await _openSection(tester);
      expect(
        find.text('Bazy jednego konta nie da się teraz otworzyć.'),
        findsOneWidget,
      );
      await _tapVisible(tester, find.text('Pokaż'));
      expect(
        find.text('Nie da się odczytać lokalnej historii'),
        findsOneWidget,
      );
    });

    testWidgets('chwilowy brak: tylko „Spróbuj ponownie”, bez usuwania', (
      tester,
    ) async {
      final encryption = create();
      await pumpRtlApp(
        tester,
        direction: TextDirection.ltr,
        databaseEncryption: encryption,
      );
      await tester.runAsync(() async {
        preference.value = true;
        final path =
            '${dir.path}/${accountDatabaseName(rtlFirma.accountKey)}.sqlite';
        await createSampleDatabase(path);
        final key = generateDatabaseKey();
        await convertDatabase(
          DatabaseFiles(dir.path, accountDatabaseName(rtlFirma.accountKey)),
          fromKey: null,
          toKey: key,
        );
        keys.keys[rtlFirma.accountKey] = key;
        keys.failing = true;
        await expectLater(
          encryption.prepare(rtlFirma),
          throwsA(isA<DatabaseKeyException>()),
        );
      });
      await tester.pumpAndSettle();

      expect(find.text('Baza konta jest teraz niedostępna'), findsOneWidget);
      expect(find.text('Zacznij od nowa'), findsNothing);
      keys.failing = false;
      await tester.tap(find.text('Spróbuj ponownie'));
      await tester.pumpAndSettle();
      expect(keys.refreshes, 1);
    });
  });
}
