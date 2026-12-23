import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/server_support/server_support_banner.dart';
import 'package:flutchat/src/server_support/server_support_cubit.dart';
import 'package:flutchat/src/server_support/supported_versions.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';
import '../login/entry_harness.dart';

const _message = SupportMessage(
  remainingDays: 15,
  title: 'message_title',
  subtitle: 'message_subtitle',
  description: 'brak_tlumaczenia',
  link: 'https://docs.example.com/aktualizacja',
);

const _i18n = {
  'en': {
    'message_title': 'Update {{instance_domain}}',
    'message_subtitle':
        'Version {{instance_version}} ends in {{remaining_days}} days',
  },
  'pl': {
    'message_title': 'Zaktualizuj {{instance_domain}}',
    'message_subtitle':
        'Wersja {{instance_version}} kończy się za {{remaining_days}} dni',
  },
};

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  late List<String> events;
  setUp(() => events = []);

  Future<void> pumpNotice(
    WidgetTester tester,
    VersionSupport support, {
    Size size = const Size(800, 400),
    double textScale = 1,
  }) async {
    setView(tester, size, textScale: textScale);
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Column(
            children: [
              ServerSupportNotice(
                support: support,
                domain: 'chat.example.com',
                onDismiss: () => events.add('zamknij'),
                onOpenLink: (url) => events.add('link $url'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  group('treść', () {
    testWidgets('kończy się za N dni (własny tekst)', (tester) async {
      await pumpNotice(
        tester,
        const VersionSupport(
          status: VersionSupportStatus.ending,
          remainingDays: 12,
        ),
      );
      expect(
        find.text('Wsparcie tej wersji serwera kończy się za 12 dni.'),
        findsOneWidget,
      );
      expect(find.text('Więcej informacji'), findsNothing);
    });

    testWidgets('dzisiaj i bez liczby dni', (tester) async {
      await pumpNotice(
        tester,
        const VersionSupport(
          status: VersionSupportStatus.ending,
          remainingDays: 0,
        ),
      );
      expect(
        find.text('Wsparcie tej wersji serwera kończy się dzisiaj.'),
        findsOneWidget,
      );
      await pumpNotice(
        tester,
        const VersionSupport(status: VersionSupportStatus.ending),
      );
      expect(
        find.text('Wsparcie tej wersji serwera wkrótce się skończy.'),
        findsOneWidget,
      );
    });

    testWidgets('niewspierana', (tester) async {
      await pumpNotice(
        tester,
        const VersionSupport(status: VersionSupportStatus.unsupported),
      );
      expect(
        find.text(
          'Ta wersja serwera nie jest już wspierana. Poproś administratora o '
          'aktualizację.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('tekst z listy w języku aplikacji z podstawieniami', (
      tester,
    ) async {
      await pumpNotice(
        tester,
        const VersionSupport(
          status: VersionSupportStatus.ending,
          remainingDays: 15,
          message: _message,
          i18n: _i18n,
          serverVersion: '7.4.1',
        ),
      );
      expect(find.text('Zaktualizuj chat.example.com'), findsOneWidget);
      expect(find.text('Wersja 7.4.1 kończy się za 15 dni'), findsOneWidget);
      // Klucz bez tłumaczenia nie trafia na ekran.
      expect(find.text('brak_tlumaczenia'), findsNothing);
      await tester.tap(find.text('Więcej informacji'));
      expect(events, ['link https://docs.example.com/aktualizacja']);
    });

    testWidgets('tytuł bez tłumaczenia: własny tekst', (tester) async {
      await pumpNotice(
        tester,
        const VersionSupport(
          status: VersionSupportStatus.ending,
          remainingDays: 3,
          message: SupportMessage(
            remainingDays: 3,
            title: 'nieznany_klucz',
            subtitle: '',
            description: '',
          ),
        ),
      );
      expect(
        find.text('Wsparcie tej wersji serwera kończy się za 3 dni.'),
        findsOneWidget,
      );
    });

    for (final link in [
      'javascript:alert(1)',
      'rocketchat://auth?host=x',
      'file:///etc/passwd',
      'https://',
    ]) {
      testWidgets('link tylko http/https: $link pominięty', (tester) async {
        await pumpNotice(
          tester,
          VersionSupport(
            status: VersionSupportStatus.unsupported,
            message: SupportMessage(
              remainingDays: 0,
              title: 'Aktualizacja',
              subtitle: '',
              description: '',
              link: link,
            ),
          ),
        );
        expect(find.text('Więcej informacji'), findsNothing);
      });
    }

    testWidgets('zamykane przyciskiem z etykietą', (tester) async {
      await pumpNotice(
        tester,
        const VersionSupport(status: VersionSupportStatus.unsupported),
      );
      await tester.tap(find.bySemanticsLabel('Zamknij ostrzeżenie'));
      expect(events, ['zamknij']);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('wąsko 320, tekst ×$scale: bez przepełnień', (tester) async {
        await pumpNotice(
          tester,
          const VersionSupport(
            status: VersionSupportStatus.ending,
            remainingDays: 15,
            message: _message,
            i18n: _i18n,
            serverVersion: '7.4.1',
          ),
          size: const Size(320, 640),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('sprawdzanie', () {
    // Prawdziwa odpowiedź /api/info serwera testowego (lista podpisana przez Rocket.Chat).
    final info = jsonDecode(
      File('test/fixtures/rest/info.json').readAsStringSync(),
    ) as Json;
    late FakeAccounts accounts;
    setUp(() => accounts = FakeAccounts());

    Future<Account> account(WidgetTester tester, [Uri? baseUrl]) async =>
        (await tester.runAsync(
          () => accounts.call(
            testSession(baseUrl: baseUrl),
            onTokenRejected: () {},
          ),
        ))!;

    ServerSupportChecker checker(DateTime now) => ServerSupportChecker(
      api: FakeExternalAuthApi()..info = info,
      clock: () => now,
    );

    Future<void> pumpBanner(
      WidgetTester tester,
      Account account,
      ServerSupportChecker checker, {
      SupportNoticeMemory? memory,
      DateTime Function()? clock,
    }) async {
      setView(tester, const Size(800, 400));
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Column(
              children: [
                ServerSupportBanner(
                  account: account,
                  checker: checker,
                  memory: memory,
                  clock: clock,
                ),
              ],
            ),
          ),
        ),
      );
      // Podpis sprawdza prawdziwa kryptografia (poza sztucznym czasem testu).
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('wspierana: nic nie widać', (tester) async {
      await pumpBanner(
        tester,
        await account(tester),
        checker(DateTime.utc(2026, 12, 23)),
      );
      expect(find.byType(ServerSupportNotice), findsNothing);
    });

    testWidgets('po końcu wsparcia: ostrzeżenie, zamknięte znika', (
      tester,
    ) async {
      final check = checker(DateTime.utc(2027, 8));
      final first = await account(tester);
      await pumpBanner(tester, first, check);
      expect(find.byType(ServerSupportNotice), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Zamknij ostrzeżenie'));
      await tester.pump();
      expect(find.byType(ServerSupportNotice), findsNothing);

      // Inne konto: sprawdzenie od nowa i ostrzeżenie wraca.
      final second = await account(
        tester,
        Uri.parse('https://inny.example.com'),
      );
      await pumpBanner(tester, second, check);
      expect(find.byType(ServerSupportNotice), findsOneWidget);
    });

    testWidgets(
      'zamknięte zostaje ukryte po ponownym starcie, do następnej doby',
      (tester) async {
        final memory = MemorySupportNoticeMemory();
        var now = DateTime.utc(2027, 8, 1, 9);
        final check = checker(DateTime.utc(2027, 8));
        final first = await account(tester);
        await pumpBanner(
          tester,
          first,
          check,
          memory: memory,
          clock: () => now,
        );
        await tester.tap(find.bySemanticsLabel('Zamknij ostrzeżenie'));
        await tester.pump();

        // Nowy ekran (ponowne uruchomienie) kilka godzin później: nadal ukryte.
        await tester.pumpWidget(const SizedBox());
        now = now.add(const Duration(hours: 5));
        await pumpBanner(
          tester,
          first,
          check,
          memory: memory,
          clock: () => now,
        );
        expect(find.byType(ServerSupportNotice), findsNothing);

        // Po dobie ostrzeżenie wraca.
        await tester.pumpWidget(const SizedBox());
        now = now.add(const Duration(hours: 20));
        await pumpBanner(
          tester,
          first,
          check,
          memory: memory,
          clock: () => now,
        );
        expect(find.byType(ServerSupportNotice), findsOneWidget);
      },
    );

    testWidgets('aplikacja otwarta dłużej niż dobę: sprawdzenie od nowa', (
      tester,
    ) async {
      final api = FakeExternalAuthApi()..info = info;
      var checks = 0;
      final counting = ServerSupportChecker(
        api: _CountingApi(api, () => checks++),
        clock: () => DateTime.utc(2026, 12, 23),
      );
      await pumpBanner(tester, await account(tester), counting);
      expect(checks, 1);
      await tester.pump(const Duration(hours: 25));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      expect(checks, 2);
    });
  });
}

class _CountingApi extends FakeExternalAuthApi {
  _CountingApi(this._inner, this._onCall);

  final FakeExternalAuthApi _inner;
  final void Function() _onCall;

  @override
  Future<Json> serverInfo(Uri baseUrl) {
    _onCall();
    return _inner.serverInfo(baseUrl);
  }
}
