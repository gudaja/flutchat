import 'dart:async';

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

  /// Zamyka otwarte okno logowania (rezygnacja w aplikacji, zmiana serwera), żeby nie dało
  /// się go dokończyć po fakcie; [authenticate] kończy się wtedy [WebAuthCancelled]. Tam,
  /// gdzie system nie pozwala zamknąć okna, nic nie robi.
  Future<void> cancel();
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
///   WebView2), które samo przechwytuje przekierowanie na `rocketchat://`. Na Linuksie po
///   każdej próbie dane stron okna są czyszczone ([_clearDesktopWebview]);
/// * web: nieobsługiwane. Strona serwera przekazuje sesję tylko linkiem `rocketchat://` albo
///   `postMessage` do własnego originu, więc aplikacja z innego originu jej nie odbierze.
class FlutterWebAuthenticator implements WebAuthenticator {
  const FlutterWebAuthenticator({
    this.clearAgainAfter = const Duration(seconds: 3),
  });

  /// Linux: po tylu sekundach dane okna logowania są czyszczone drugi raz, bo WebKit zapisuje
  /// pamięć podręczną HTTP z opóźnieniem (adres `/home?resumeToken=…` po 2FA zostałby na dysku).
  final Duration clearAgainAfter;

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
    _running++;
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
    } finally {
      _running--;
      await _clearDesktopWebviewTwice();
    }
    final uri = Uri.tryParse(result);
    if (uri == null) {
      throw const WebAuthUnavailable('nieczytelny adres powrotu');
    }
    return uri;
  }

  /// Linux: `clearAll` zamyka okna WebKitGTK (wtyczka zgłasza wtedy CANCELED) i czyści ich
  /// dane. Inne platformy: wtyczka nie daje sposobu zamknięcia karty ani sesji systemowej
  /// (Android Custom Tab, `ASWebAuthenticationSession`), Windows zamknąłby okno, ale nie
  /// sprawdzaliśmy tego, więc tylko Linux.
  @override
  Future<void> cancel() => _clearDesktopWebview(force: true);

  /// Kanał wtyczki `desktop_webview_window` (zależność `flutter_web_auth_2`, nie nasza
  /// bezpośrednia, więc bez importu jej klas): metoda `clearAll` zamyka okna i czyści wszystkie
  /// dane stron domyślnego profilu WebKitGTK.
  static const _desktopWebview = MethodChannel('desktop_webview_window');

  /// Trwające próby logowania. `clearAll` zamyka wszystkie okna, więc czyszczenie po jednej
  /// próbie zamknęłoby okno następnej; czyści dopiero ostatnia kończąca się próba.
  static int _running = 0;

  /// Linux: profil WebKitGTK okna logowania jest trwały (katalog danych aplikacji), a klient web
  /// Rocket.Chat trzyma w `localStorage` token sesji, ten sam, który aplikacja dostaje w linku
  /// powrotu. Bez czyszczenia token zostawał jawnie na dysku (poza bezpiecznym magazynem), a
  /// następne logowanie przez stronę serwera od razu oddawało tamtą sesję, bez formularza.
  ///
  /// Windows: natywne `clearAll` tylko zamyka okna, a profil WebView2 leży w katalogu
  /// tymczasowym; tego tu nie da się wyczyścić (patrz raport f7-przeglad).
  Future<void> _clearDesktopWebviewTwice() async {
    await _clearDesktopWebview();
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.linux) return;
    unawaited(Future<void>.delayed(clearAgainAfter, _clearDesktopWebview));
  }

  static Future<void> _clearDesktopWebview({bool force = false}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.linux) return;
    if (_running > 0 && !force) return;
    try {
      await _desktopWebview.invokeMethod<void>('clearAll');
    } on PlatformException {
      // Czyszczenie to tylko porządek po logowaniu: nie może zepsuć jego wyniku.
    } on MissingPluginException {
      // Jak wyżej (wtyczka WebView zastąpiona zaślepką).
    }
  }
}
