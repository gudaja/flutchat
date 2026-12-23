import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

/// Otwiera stronę logowania i czeka na przekierowanie na schemat aplikacji. Implementacja:
/// [FlutterWebAuthenticator]; testy podają atrapę.
abstract interface class WebAuthenticator {
  /// Czy logowanie zewnętrzne działa na tej platformie.
  bool get isSupported;

  /// Adres powrotu (np. `rocketchat://auth?…`). Rzuca [WebAuthCancelled], gdy użytkownik
  /// zamknął okno, i [WebAuthUnavailable], gdy nie da się otworzyć przeglądarki.
  Future<Uri> authenticate(Uri url, {required String callbackScheme});
}

/// Użytkownik zamknął okno logowania.
final class WebAuthCancelled implements Exception {
  const WebAuthCancelled();

  @override
  String toString() => 'WebAuthCancelled';
}

/// Nie da się otworzyć okna logowania (brak WebView, błąd przeglądarki).
final class WebAuthUnavailable implements Exception {
  const WebAuthUnavailable(this.reason);

  /// Opis techniczny, bez adresów i tokenów.
  final String reason;

  @override
  String toString() => 'WebAuthUnavailable($reason)';
}

/// [WebAuthenticator] na `flutter_web_auth_2`:
/// * Android: Chrome Auth Tab / Custom Tab, powrót przez `CallbackActivity` dla
///   `rocketchat://auth` (manifest);
/// * iOS i macOS: `ASWebAuthenticationSession` (bez rejestracji schematu);
/// * Linux i Windows: okno WebView biblioteki (`desktop_webview_window`: WebKitGTK 4.1,
///   WebView2), które samo przechwytuje przekierowanie na `rocketchat://`;
/// * web: nieobsługiwane. Strona serwera przekazuje sesję tylko linkiem `rocketchat://` albo
///   `postMessage` do własnego originu, więc aplikacja z innego originu jej nie odbierze.
class FlutterWebAuthenticator implements WebAuthenticator {
  const FlutterWebAuthenticator();

  @override
  bool get isSupported => !kIsWeb;

  @override
  Future<Uri> authenticate(
    Uri url, {
    String callbackScheme = deepLinkScheme,
  }) async {
    if (!isSupported) {
      throw const WebAuthUnavailable(
        'web: logowanie zewnętrzne nieobsługiwane',
      );
    }
    final String result;
    try {
      result = await FlutterWebAuth2.authenticate(
        url: url.toString(),
        callbackUrlScheme: callbackScheme,
      );
    } on PlatformException catch (error) {
      if (error.code == 'CANCELED' || error.code == 'CANCELLED') {
        throw const WebAuthCancelled();
      }
      throw WebAuthUnavailable('PlatformException ${error.code}');
      // Wtyczka WebView na Linuksie i Windowsie zgłasza brak WebView przez StateError.
      // ignore: avoid_catching_errors
    } on StateError catch (_) {
      throw const WebAuthUnavailable('brak WebView');
    } on MissingPluginException catch (_) {
      throw const WebAuthUnavailable('brak wtyczki');
    }
    final uri = Uri.tryParse(result);
    if (uri == null) {
      throw const WebAuthUnavailable('nieczytelny adres powrotu');
    }
    return uri;
  }
}
