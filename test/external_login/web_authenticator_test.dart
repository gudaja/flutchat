import 'dart:async';

import 'package:flutchat/src/external_login/web_authenticator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// [FlutterWebAuthenticator] na atrapach kanałów wtyczek (przegląd f7): `flutter_web_auth_2`
/// (domyślna implementacja w testach to kanał metod) i `desktop_webview_window` (okno WebKitGTK
/// na Linuksie).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const auth = MethodChannel('flutter_web_auth_2');
  const webview = MethodChannel('desktop_webview_window');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> webviewCalls;
  late FutureOr<Object?> Function() authResult;

  setUp(() {
    webviewCalls = [];
    authResult = () => 'rocketchat://auth?host=https://chat.firma.pl&token=TOKEN12345&userId=u1';
    messenger
      ..setMockMethodCallHandler(auth, (call) async {
        if (call.method != 'authenticate') return null;
        final result = await authResult();
        if (result is Exception) throw result;
        return result;
      })
      ..setMockMethodCallHandler(webview, (call) async {
        webviewCalls.add(call.method);
        return null;
      });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(auth, null)
        ..setMockMethodCallHandler(webview, null);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  Future<Uri> authenticate() => const FlutterWebAuthenticator(
    clearAgainAfter: Duration(milliseconds: 20),
  ).authenticate(Uri.parse('https://chat.firma.pl/home?loginClient=desktop'));

  test('Linux: po powrocie dane WebKit okna logowania są czyszczone', () async {
    // Profil WebKitGTK jest trwały: localStorage strony serwera (Meteor.loginToken, ten sam
    // token, którego używa aplikacja) zostawał jawnie na dysku, a następne logowanie przez
    // stronę serwera od razu oddawało tamtą sesję (sprawdzenie linux_web_auth_check.sh).
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final uri = await authenticate();
    expect(uri.host, 'auth');
    expect(webviewCalls, ['clearAll']);
    // Drugi raz po chwili: WebKit dopisuje pamięć podręczną HTTP z opóźnieniem.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(webviewCalls, ['clearAll', 'clearAll']);
  });

  test(
    'Linux: także po zamknięciu okna (CANCELED → WebAuthCancelled)',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      authResult = () => PlatformException(code: 'CANCELED');
      await expectLater(authenticate(), throwsA(isA<WebAuthCancelled>()));
      expect(webviewCalls, ['clearAll']);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(webviewCalls, ['clearAll', 'clearAll']);
    },
  );

  test('Linux: czyszczenie nie zamyka okna następnej próby', () async {
    // Natywne `clearAll` najpierw zamyka wszystkie okna logowania. Spóźnione czyszczenie po
    // przerwanej próbie zamykało okno próby rozpoczętej zaraz po niej.
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    authResult = () => PlatformException(code: 'CANCELED');
    await expectLater(authenticate(), throwsA(isA<WebAuthCancelled>()));
    expect(webviewCalls, ['clearAll']);

    final window = Completer<Object?>();
    authResult = () => window.future;
    final second = authenticate();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(webviewCalls, ['clearAll'], reason: 'okno drugiej próby otwarte');

    window.complete('rocketchat://auth?host=x&token=TOKEN12345&userId=u1');
    expect((await second).host, 'auth');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(webviewCalls, ['clearAll', 'clearAll', 'clearAll']);
  });

  test('inny błąd wtyczki: WebAuthUnavailable bez adresu', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    authResult = () => PlatformException(
      code: 'create_failed',
      message: 'https://chat.firma.pl/home?token=x',
    );
    await expectLater(
      authenticate(),
      throwsA(
        isA<WebAuthUnavailable>().having(
          (e) => e.toString(),
          'toString',
          isNot(contains('chat.firma.pl')),
        ),
      ),
    );
  });

  test('Linux bez wtyczki WebView: czyszczenie nie psuje logowania', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    messenger.setMockMethodCallHandler(webview, null);
    expect((await authenticate()).host, 'auth');
  });

  test('Android: bez czyszczenia (Custom Tab, nie WebView wtyczki)', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await authenticate();
    expect(webviewCalls, isEmpty);
  });
}
