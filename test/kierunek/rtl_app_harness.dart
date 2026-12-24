// Cała aplikacja na atrapach do prób układu od prawej do lewej: dwa konta
// (pasek serwerów), lista pokoi i rozmowa.
import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/debug_direction.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/external_login_fakes.dart';
import '../helpers/fakes.dart';

const rtlNarrow = Size(400, 800);
const rtlWide = Size(1200, 800);

final rtlFirma = testSession();
final rtlDom = testSession(
  userId: 'u2',
  username: 'ania',
  baseUrl: Uri.parse('https://dom.example.org'),
);

/// Uruchamia aplikację z dwoma kontami w kierunku [direction] (przez ukryty
/// przełącznik trybu debug) i motywie [theme].
Future<void> pumpRtlApp(
  WidgetTester tester, {
  Size size = rtlWide,
  String theme = 'light',
  TextDirection direction = TextDirection.rtl,
  String initialLocation = Routes.rooms,
  void Function(MockRestApi api)? stubApi,
  void Function(MockServerApi api)? stubServer,
  List<Session>? sessions,
  void Function(FakeAccounts accounts)? configure,
  AppLockController? appLock,
  DatabaseEncryption? databaseEncryption,
}) async {
  final api = MockServerApi();
  when(() => api.publicSettings(any()))
      .thenAnswer((_) async => const ServerSettings({'Site_Name': 'Firma'}));
  stubServer?.call(api);
  final accounts = FakeAccounts()
    ..rooms.current = [
      testRoom('r1', 'general'),
      testRoom('r2', 'lodz', friendlyName: 'Łódź'),
      testRoom('r3', 'nowosci', unread: 2),
      testRoom('d1', 'ewa', type: RoomType.direct),
    ]
    ..stubApi = stubApi;
  configure?.call(accounts);
  SharedPreferences.setMockInitialValues({'jezyk': 'pl', 'motyw': theme});
  final shared = await SharedPreferences.getInstance();
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Zmiany sieci z systemu (ReconnectNudge): w testach nie ma wtyczki.
  // Atrapa zostaje do końca pliku: zdjęta przy sprzątaniu ginęła, zanim aplikacja się
  // od niej odłączyła.
  const network = EventChannel('dev.fluttercommunity.plus/connectivity_status');
  tester.binding.defaultBinaryMessenger.setMockStreamHandler(
    network,
    MockStreamHandler.inline(onListen: (_, _) {}),
  );
  debugTextDirection.value = direction;
  addTearDown(() => debugTextDirection.value = null);
  await tester.pumpWidget(
    FlutchatApp(
      initialLocation: initialLocation,
      externalLogin: ExternalLoginFactory(
        api: FakeExternalAuthApi(),
        authenticator: FakeWebAuthenticator(),
      ),
      dependencies: AppDependencies(
        serverApi: api,
        sessionStore: MemorySessionStore(sessions ?? [rtlFirma, rtlDom]),
        settingsStore: SettingsStore(shared),
        accountFactory: accounts.call,
        autoAway: false,
        appLock: appLock,
        databaseEncryption: databaseEncryption,
      ),
    ),
  );
  await tester.pumpAndSettle();
}
