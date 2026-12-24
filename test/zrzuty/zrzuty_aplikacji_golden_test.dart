// Zrzuty do README (`docs/zrzuty-aplikacji/`): sama aplikacja na zmyślonych danych
// (osoby, pokoje i serwery `example.com` nie istnieją). Bramka `--golden` pilnuje, żeby
// zrzuty odpowiadały wyglądowi aplikacji; po zmianie wyglądu: `flutter test --update-goldens
// --tags golden test/zrzuty`.
@Tags(['golden'])
library;

import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/share_in/share_inbox.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';
import '../login/golden_frames.dart';
import '../share_in/share_fakes.dart';

const _zofia = UserRef(
  id: 'uZof1',
  username: 'zofia',
  name: 'Zofia Przykładowa',
);
const _marek = UserRef(id: 'uMar2', username: 'marek', name: 'Marek Testowy');
const _ja = UserRef(id: 'uAbC123', username: 'anna', name: 'Anna Nowak');

final _start = DateTime.utc(2026, 12, 22, 9);

Message _message(String id, UserRef author, int minutes, String text) =>
    Message(
      id: id,
      rid: 'r1',
      text: text,
      ts: _start.add(Duration(minutes: minutes)),
      updatedAt: _start.add(Duration(minutes: minutes)),
      author: author,
    );

/// Rozmowa w pokoju `projekt`.
class _Conversation extends EmptyMessageRepository {
  final _messages = [
    _message(
      'm1',
      _zofia,
      0,
      'Dzień dobry! Wersja testowa jest gotowa do sprawdzenia.',
    ),
    _message(
      'm2',
      _zofia,
      1,
      'Lista zmian jest w wątku, a instrukcja w **README**.',
    ),
    _message('m3', _marek, 6, 'Super, sprawdzę na telefonie i na komputerze.'),
    _message('m4', _marek, 7, 'Do zbudowania wystarczy `flutter build linux`.'),
    _message('m5', _ja, 12, 'Działa u mnie, także w trybie ciemnym.'),
    _message(
      'm6',
      _zofia,
      15,
      'Dzięki! Spotkanie o 14:00, szczegóły: https://example.com/spotkanie',
    ),
  ];

  @override
  // Od najnowszej, jak w kontrakcie repozytorium.
  Stream<List<Message>> watchTimeline(String rid) =>
      Stream.value(rid == 'r1' ? _messages.reversed.toList() : const []);
}

void _goldenSetup() {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  WidgetsApp.debugAllowBannerOverride = false;
  addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
}

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  required String theme,
  String initialLocation = Routes.rooms,
  ShareInbox? shareInbox,
}) async {
  final api = MockServerApi();
  when(() => api.publicSettings(any())).thenAnswer(
    (_) async => const ServerSettings({'Site_Name': 'Przykładowa firma'}),
  );
  final accounts = FakeAccounts()
    ..rooms.current = [
      testRoom('r1', 'projekt'),
      testRoom('r2', 'ogloszenia', friendlyName: 'Ogłoszenia', unread: 3),
      testRoom('r3', 'kuchnia'),
      testRoom('d1', 'zofia', type: RoomType.direct, unread: 1),
      testRoom('d2', 'marek', type: RoomType.direct),
    ]
    ..messages = _Conversation();
  SharedPreferences.setMockInitialValues({'jezyk': 'pl', 'motyw': theme});
  final shared = await SharedPreferences.getInstance();
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  const network = EventChannel('dev.fluttercommunity.plus/connectivity_status');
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
  await tester.pumpWidget(
    FlutchatApp(
      initialLocation: initialLocation,
      shareInbox: shareInbox,
      externalLogin: ExternalLoginFactory(
        api: FakeExternalAuthApi(),
        authenticator: FakeWebAuthenticator(),
      ),
      dependencies: AppDependencies(
        serverApi: api,
        sessionStore: MemorySessionStore([testSession()]),
        settingsStore: SettingsStore(shared),
        accountFactory: accounts.call,
        autoAway: false,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

const _dir = '../../docs/zrzuty-aplikacji';

void main() {
  setUpAll(() async {
    registerFallbackValue(Uri());
    await loadGoldenFonts();
  });

  testWidgets('komputer: lista pokoi i rozmowa, motyw jasny', (tester) async {
    _goldenSetup();
    await _pump(
      tester,
      size: const Size(1100, 700),
      theme: 'light',
      initialLocation: Routes.room('r1'),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_dir/komputer-rozmowa-jasny.png'),
    );
  });

  testWidgets('telefon: rozmowa, motyw ciemny', (tester) async {
    _goldenSetup();
    await _pump(
      tester,
      size: const Size(400, 780),
      theme: 'dark',
      initialLocation: Routes.room('r1'),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_dir/telefon-rozmowa-ciemny.png'),
    );
  });

  testWidgets('telefon: udostępnianie odnośnika z innej aplikacji', (
    tester,
  ) async {
    _goldenSetup();
    final source = FakeShareSource();
    final files = MemoryShareFiles();
    source.offer(
      files.batch(
        DateTime.now().toUtc(),
        [],
        text: 'https://example.com/artykul',
      ),
    );
    final inbox = ShareInbox(source: source, files: files);
    addTearDown(inbox.dispose);
    await _pump(
      tester,
      size: const Size(400, 780),
      theme: 'light',
      shareInbox: inbox,
    );
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(RcTextField, 'Osoba albo pokój'),
        matching: find.byType(TextField),
      ),
      'pro',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    // Podpowiedź zostaje na ekranie: wybrany pokój ma w etykiecie znak „✕”, którego nie ma
    // w czcionkach testów (w aplikacji dobiera go czcionka systemu).
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('$_dir/telefon-udostepnianie.png'),
    );
  });
}
