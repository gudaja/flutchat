import 'dart:async';

import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/room/composer/uploads.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/share_in/share_in.dart';
import 'package:flutchat/src/share_in/share_inbox.dart';
import 'package:flutchat/src/share_in/share_sheet.dart';
import 'package:flutchat/src/share_in/shared_content.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';
import 'share_fakes.dart';

/// Wiadomości, które zapisują wysłane teksty (`rid: tekst`).
class _SentMessages extends EmptyMessageRepository {
  final sent = <String>[];

  @override
  Future<String> send(
    String rid,
    String text, {
    String? threadId,
    bool showInChannel = false,
  }) async {
    sent.add('$rid: $text');
    return 'm${sent.length}';
  }
}

/// Konta z osobnymi pokojami i wiadomościami.
class _Accounts extends FakeAccounts {
  final roomsByKey = <String, List<RoomEntry>>{};
  final sentByKey = <String, _SentMessages>{};
  final byKey = <String, Account>{};

  @override
  Future<Account> call(
    Session session, {
    required void Function() onTokenRejected,
  }) async {
    final key = session.accountKey;
    rooms = FakeRoomRepository()..current = roomsByKey[key] ?? const [];
    messages = sentByKey[key] ??= _SentMessages();
    final account = await super.call(session, onTokenRejected: onTokenRejected);
    return byKey[key] = account;
  }
}

void main() {
  late MockServerApi api;
  late MemorySessionStore store;
  late _Accounts accounts;
  late FakeShareSource source;
  late MemoryShareFiles files;
  late List<({List<String> names, bool direct})> chooserCalls;
  late List<UploadChoice>? Function(List<MediaSource>) choose;

  final firma = testSession();
  final dom = testSession(
    userId: 'u2',
    username: 'ania',
    baseUrl: Uri.parse('https://dom.example.org'),
  );
  final now = DateTime.now().toUtc();

  setUpAll(() => registerFallbackValue(Uri()));

  setUp(() {
    api = MockServerApi();
    when(() => api.publicSettings(any()))
        .thenAnswer((_) async => const ServerSettings({}));
    store = MemorySessionStore([firma]);
    accounts = _Accounts()
      ..roomsByKey[firma.accountKey] = [
        testRoom('r1', 'general'),
        testRoom('r2', 'random'),
      ]
      ..roomsByKey[dom.accountKey] = [testRoom('r5', 'ogrod')];
    source = FakeShareSource();
    files = MemoryShareFiles();
    chooserCalls = [];
    choose = (sources) => [
      for (final (i, s) in sources.indexed)
        (source: s, description: i == 0 ? 'opis' : ''),
    ];
  });

  Future<ShareInbox> pumpApp(
    WidgetTester tester, {
    AppLockController? lock,
  }) async {
    SharedPreferences.setMockInitialValues({'jezyk': 'pl'});
    final shared = await SharedPreferences.getInstance();
    tester.view
      ..physicalSize = const Size(1200, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Zmiany sieci z systemu (ReconnectNudge): w testach nie ma wtyczki.
    const network = EventChannel(
      'dev.fluttercommunity.plus/connectivity_status',
    );
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
      network,
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockStreamHandler(
        network,
        null,
      ),
    );
    final inbox = ShareInbox(source: source, lock: lock, files: files);
    addTearDown(inbox.dispose);
    await tester.pumpWidget(
      FlutchatApp(
        shareInbox: inbox,
        externalLogin: ExternalLoginFactory(
          api: FakeExternalAuthApi(),
          authenticator: FakeWebAuthenticator(),
        ),
        dependencies: AppDependencies(
          serverApi: api,
          sessionStore: store,
          settingsStore: SettingsStore(shared),
          accountFactory: accounts.call,
          autoAway: false,
          appLock: lock,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return inbox;
  }

  Finder field(String label) => find.descendant(
    of: find.widgetWithText(RcTextField, label),
    matching: find.byType(TextField),
  );

  Future<void> pickRecipient(
    WidgetTester tester,
    String query,
    String choice,
  ) async {
    await tester.enterText(field('Osoba albo pokój'), query);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Dodaj $choice').last);
    await tester.pumpAndSettle();
  }

  String? snackbar(WidgetTester tester) => find
      .descendant(of: find.byType(SnackBar), matching: find.byType(Text))
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .firstOrNull;

  BuildContext appContext(WidgetTester tester) =>
      tester.element(find.byType(ShareIn));
  SessionCubit session(WidgetTester tester) =>
      appContext(tester).read<SessionCubit>();
  String location(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(RcAppTopBar).first))
          .routerDelegate
          .currentConfiguration
          .uri
          .toString();

  Finder button(String text) => find.widgetWithText(RcButton, text);

  testWidgets(
    'odnośnik: wybór pokoju, podgląd tekstu, wysyłka kolejką i pokój',
    (tester) async {
      source.offer(files.batch(now, [], text: 'https://example.com/artykul'));
      await pumpApp(tester);
      expect(find.byType(ShareSheet), findsOneWidget);
      expect(find.text('Udostępnij'), findsOneWidget);
      // Jedno konto: bez wyboru konta.
      expect(find.text('Konto'), findsNothing);
      final text = tester.widget<TextField>(field('Wiadomość'));
      expect(text.controller!.text, 'https://example.com/artykul');
      expect(tester.widget<RcButton>(button('Wyślij')).onPressed, isNull);

      await pickRecipient(tester, 'gen', 'general');
      await tester.enterText(
        field('Wiadomość'),
        'Zobacz: https://example.com/artykul',
      );
      await tester.tap(button('Wyślij'));
      await tester.pumpAndSettle();

      expect(find.byType(ShareSheet), findsNothing);
      expect(accounts.sentByKey[firma.accountKey]!.sent, [
        'r1: Zobacz: https://example.com/artykul',
      ]);
      expect(snackbar(tester), 'Udostępniono.');
      expect(location(tester), Routes.room('r1'));
      expect(files.dirs, isEmpty);
    },
  );

  testWidgets('rezygnacja: nic nie idzie, kopie plików znikają', (
    tester,
  ) async {
    source.offer(files.batch(now, ['a.jpg'], text: 'x'));
    await pumpApp(tester);
    expect(find.byType(ShareSheet), findsOneWidget);
    await tester.tap(button('Anuluj'));
    await tester.pumpAndSettle();
    expect(find.byType(ShareSheet), findsNothing);
    expect(accounts.sentByKey[firma.accountKey]!.sent, isEmpty);
    expect(files.dirs, isEmpty);
    expect(files.files, isEmpty);
  });

  testWidgets(
    'pliki: podgląd z opisem, kolejka wysyłek konta, tekst przed plikami',
    (tester) async {
      // Wysyłka trwa, dopóki test jej nie przerwie.
      accounts.stubApi = (api) => when(
        () => api.uploadMedia(
          any(),
          fileName: any(named: 'fileName'),
          length: any(named: 'length'),
          read: any(named: 'read'),
          mimeType: any(named: 'mimeType'),
          onProgress: any(named: 'onProgress'),
          cancel: any(named: 'cancel'),
        ),
      ).thenAnswer((_) => Completer<UploadedFile>().future);
      final account = await accounts.call(firma, onTokenRejected: () {});
      final inbox = ShareInbox(source: source, files: files);
      addTearDown(inbox.dispose);
      final batch = files.batch(now, [
        '../../zdjęcie.jpg',
        'notatka.txt',
      ], text: 'Dla was');
      final shared = batch.copyWith(
        skipped: const [
          SkippedFile(
            ShareSkipReason.tooLarge,
            name: 'film.mp4',
            size: 3 << 30,
          ),
          SkippedFile(ShareSkipReason.forbidden),
        ],
      );
      final opened = <String>[];
      ShareOutcome? outcome;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildThemeData(RcThemes.light()),
          locale: const Locale('pl'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => outcome = await showShareSheet(
                  context,
                  batch: shared,
                  accounts: [account],
                  initial: account,
                  inbox: inbox,
                  openFile: (path, {mimeType}) async {
                    opened.add(path);
                    return BytesMediaSource(
                      batch.files.firstWhere((f) => f.path == path).name,
                      Uint8List(10),
                    );
                  },
                  chooseUploads:
                      (
                        context, {
                        required files,
                        required rules,
                        required direct,
                      }) async {
                        chooserCalls.add((
                          names: [for (final f in files) f.name],
                          direct: direct,
                        ));
                        return choose(files);
                      },
                ),
                child: const Text('otwórz'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('otwórz'));
      await tester.pumpAndSettle();
      expect(find.text('2 pliki'), findsOneWidget);
      expect(find.text('zdjęcie.jpg'), findsOneWidget);
      expect(
        find.text('film.mp4: za duży, żeby go przygotować do wysłania (3 GB).'),
        findsOneWidget,
      );
      expect(find.textContaining('plik bez nazwy: pominięty'), findsOneWidget);
      expect(find.text('Dalej'), findsOneWidget);
      await pickRecipient(tester, 'gen', 'general');
      await tester.tap(button('Dalej'));
      await tester.pumpAndSettle();

      expect(chooserCalls.single.names, ['zdjęcie.jpg', 'notatka.txt']);
      expect(chooserCalls.single.direct, isFalse);
      expect(opened, [for (final f in batch.files) f.path]);
      expect(outcome?.rids, ['r1']);
      expect(accounts.sentByKey[firma.accountKey]!.sent, ['r1: Dla was']);
      final tasks = account.media.uploads.tasks;
      expect(tasks.map((t) => (t.rid, t.fileName, t.description)), [
        ('r1', 'zdjęcie.jpg', 'opis'),
        ('r1', 'notatka.txt', null),
      ]);
      // Kopie zostają, póki wysyłki trwają albo czekają na ponowienie.
      await tester.pump();
      expect(files.dirs, contains(batch.dir));
      for (final task in tasks) {
        account.media.uploads.cancel(task.id);
        account.media.uploads.dismiss(task.id);
      }
      await tester.pumpAndSettle();
      expect(files.dirs, isNot(contains(batch.dir)));
    },
  );

  testWidgets(
    'rezygnacja w podglądzie plików wraca do okna, nic nie wysyłając',
    (tester) async {
      final account = await accounts.call(firma, onTokenRejected: () {});
      final inbox = ShareInbox(source: source, files: files);
      addTearDown(inbox.dispose);
      final batch = files.batch(now, ['a.jpg']);
      choose = (_) => null;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildThemeData(RcThemes.light()),
          locale: const Locale('pl'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: ShareSheet(
              batch: batch,
              accounts: [account],
              initial: account,
              inbox: inbox,
              openFile: (path, {mimeType}) async =>
                  BytesMediaSource('a.jpg', Uint8List(10)),
              chooseUploads:
                  (
                    context, {
                    required files,
                    required rules,
                    required direct,
                  }) async {
                    chooserCalls.add((
                      names: [for (final f in files) f.name],
                      direct: direct,
                    ));
                    return choose(files);
                  },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await pickRecipient(tester, 'gen', 'general');
      await tester.tap(button('Dalej'));
      await tester.pumpAndSettle();
      expect(chooserCalls, hasLength(1));
      expect(find.byType(ShareSheet), findsOneWidget);
      expect(account.media.uploads.tasks, isEmpty);
      expect(accounts.sentByKey[firma.accountKey]?.sent ?? const [], isEmpty);
      expect(tester.widget<RcButton>(button('Dalej')).onPressed, isNotNull);
    },
  );

  testWidgets('kilka kont: wybór konta zmienia pokoje i konto wysyłki', (
    tester,
  ) async {
    store = MemorySessionStore([firma, dom]);
    source.offer(files.batch(now, [], text: 'Cześć'));
    await pumpApp(tester);
    expect(find.text('Konto'), findsOneWidget);
    expect(find.text('anna · chat.example.com'), findsOneWidget);
    await tester.tap(button('ania · dom.example.org'));
    await tester.pumpAndSettle();
    // Pokoje drugiego konta.
    await tester.enterText(field('Osoba albo pokój'), 'gen');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Dodaj general'), findsNothing);
    await pickRecipient(tester, 'ogr', 'ogrod');
    await tester.tap(button('Wyślij'));
    await tester.pumpAndSettle();
    expect(accounts.sentByKey[dom.accountKey]!.sent, ['r5: Cześć']);
    expect(accounts.sentByKey[firma.accountKey]!.sent, isEmpty);
    // Pokój otwiera się na koncie, na które poszło.
    expect(session(tester).state.activeKey, dom.accountKey);
    expect(location(tester), contains(Routes.room('r5')));
  });

  testWidgets('dostępność: nazwy celów, wybrane konto i rozmiar celów', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    store = MemorySessionStore([firma, dom]);
    source.offer(files.batch(now, ['a.jpg'], text: 'Cześć'));
    await pumpApp(tester);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    expect(
      tester.getSemantics(
        find.widgetWithText(RcButton, 'anna · chat.example.com'),
      ),
      isSemantics(isSelected: true, isInMutuallyExclusiveGroup: true),
    );
    expect(
      tester.getSemantics(
        find.widgetWithText(RcButton, 'ania · dom.example.org'),
      ),
      isSemantics(isSelected: false, isInMutuallyExclusiveGroup: true),
    );
    semantics.dispose();
  });

  testWidgets('bez konta: prośba o zalogowanie, okno po zalogowaniu', (
    tester,
  ) async {
    store = MemorySessionStore();
    source.offer(files.batch(now, [], text: 'Cześć'));
    await pumpApp(tester);
    expect(find.byType(ShareSheet), findsNothing);
    expect(
      snackbar(tester),
      'Zaloguj się, żeby wysłać to, co udostępniono z innej aplikacji.',
    );
    await session(tester).signIn(firma);
    await tester.pumpAndSettle();
    expect(find.byType(ShareSheet), findsOneWidget);
  });

  testWidgets('blokada kodem PIN: okno dopiero po odblokowaniu', (
    tester,
  ) async {
    final pin = await tester.runAsync(
      () => PinHash.create('123456', iterations: 10),
    );
    final lock = AppLockController(
      store: MemoryAppLockStore(AppLockRecord(pin: pin!)),
      iterations: 10,
    );
    addTearDown(lock.dispose);
    await lock.load();
    source.offer(files.batch(now, [], text: 'tajne'));
    await pumpApp(tester, lock: lock);
    expect(find.byType(ShareSheet), findsNothing);
    expect(find.text('tajne'), findsNothing);
    await tester.runAsync(() => lock.unlock('123456'));
    await tester.pumpAndSettle();
    expect(find.byType(ShareSheet), findsOneWidget);
  });
}
