import 'dart:convert';

import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/server/server_page.dart';
import 'package:flutchat/src/server/tls/certificate_dialog.dart';
import 'package:flutchat/src/server/tls/certificate_prompt.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutchat/src/server/tls/certificates_section.dart';
import 'package:flutchat/src/server/tls/server_certificates_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/entry_harness.dart';

CertificateDetails details({
  String host = 'chat.example.com',
  int port = 443,
  String sha = 'ab',
  String? subject,
}) => CertificateDetails(
  host: host,
  port: port,
  subject: subject ?? '/CN=$host',
  issuer: '/CN=Firma CA',
  notBefore: DateTime(2026),
  notAfter: DateTime(2099),
  sha256: sha * 32,
);

final _cancel = find.widgetWithText(RcButton, 'Anuluj');
final _trustButton = find.widgetWithText(RcButton, 'Zaufaj temu certyfikatowi');

bool _focused(Finder finder) => find
    .descendant(
      of: finder,
      matching: find.byElementPredicate(
        (element) => element == FocusManager.instance.primaryFocus?.context,
      ),
      matchRoot: true,
    )
    .evaluate()
    .isNotEmpty;

void main() {
  group('ekran serwera', () {
    late CertificateTrust trust;
    late EntryDeps deps;

    // W ciele testu (strefa testu widżetów), żeby odczyt zgód skończył się przy `pump`.
    void start() {
      trust = CertificateTrust();
      deps = EntryDeps(trust: trust);
      addTearDown(deps.close);
    }

    /// Serwer pokazuje [shown]; bez zgody `discover` kończy się błędem sieci jak w dio.
    void serverPresents(CertificateDetails shown) {
      start();
      when(() => deps.api.discover(any())).thenAnswer((_) async {
        if (!trust.accepts(shown)) {
          throw const RcNetworkException('GET /api/info: unknown');
        }
        return testServer;
      });
    }

    Future<void> submit(WidgetTester tester, String address) async {
      setView(tester, const Size(800, 900));
      await tester.pumpWidget(entryApp(deps, const ServerPage()));
      await tester.pump();
      tester.testTextInput.enterText(address);
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
    }

    testWidgets('niezaufany certyfikat: okno z adresem, wystawcą, ważnością i '
        'odciskiem, fokus na „Anuluj”; zgoda zapisuje i sprawdza ponownie', (
      tester,
    ) async {
      serverPresents(details());
      await submit(tester, 'chat.example.com');

      expect(find.text('Niezaufany certyfikat serwera'), findsOneWidget);
      expect(find.text('chat.example.com:443'), findsOneWidget);
      expect(find.text('/CN=Firma CA'), findsOneWidget);
      expect(find.text('od 1 sty 2026 do 1 sty 2099'), findsOneWidget);
      expect(
        find.text(formatFingerprint('ab' * 32, lines: true)),
        findsOneWidget,
      );
      expect(_focused(_cancel), isTrue);
      expect(
        find.text('Serwer ma certyfikat, któremu aplikacja nie ufa.'),
        findsOneWidget,
      );

      await tester.tap(_trustButton);
      await tester.pumpAndSettle();

      expect(trust.pinFor('chat.example.com:443')?.sha256, 'ab' * 32);
      verify(() => deps.api.discover('chat.example.com')).called(2);
      expect(deps.server.state.status, ServerStatus.ready);
    });

    testWidgets('Escape nie zapisuje zgody', (tester) async {
      serverPresents(details());
      await submit(tester, 'chat.example.com');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('Niezaufany certyfikat serwera'), findsNothing);
      expect(trust.pins, isEmpty);
      verify(() => deps.api.discover('chat.example.com')).called(1);
    });

    testWidgets('certyfikat innego hosta (np. po przekierowaniu) bez okna', (
      tester,
    ) async {
      serverPresents(details(host: 'cdn.example.net'));
      await submit(tester, 'chat.example.com');

      expect(find.text('Niezaufany certyfikat serwera'), findsNothing);
      expect(deps.server.state.certificate, isNull);
      expect(deps.server.state.status, ServerStatus.failed);
    });

    testWidgets('zmieniony certyfikat: okno mówi o zmianie i pokazuje oba '
        'odciski', (tester) async {
      serverPresents(details(sha: 'cd'));
      await trust.trust(details());
      await submit(tester, 'chat.example.com');

      expect(find.text('Certyfikat serwera się zmienił'), findsOneWidget);
      expect(
        find.text(formatFingerprint('cd' * 32, lines: true)),
        findsOneWidget,
      );
      expect(
        find.text(formatFingerprint('ab' * 32, lines: true)),
        findsOneWidget,
      );
      expect(_focused(_cancel), isTrue);
    });
  });

  group('pytanie dla zalogowanego konta', () {
    Future<CertificateTrust> pump(
      WidgetTester tester, {
      DateTime Function()? now,
    }) async {
      final trust = CertificateTrust(now: now);
      final home = GlobalKey();
      await tester.pumpWidget(
        testApp(
          CertificatePrompt(
            trust: trust,
            knownServers: () => {'chat.example.com:443'},
            dialogContext: () => home.currentContext,
            child: SizedBox(key: home),
          ),
        ),
      );
      return trust;
    }

    testWidgets('serwer konta: okno i zgoda', (tester) async {
      final trust = await pump(tester);
      trust.accepts(details());
      await tester.pumpAndSettle();
      expect(find.text('Niezaufany certyfikat serwera'), findsOneWidget);

      await tester.tap(_trustButton);
      await tester.pumpAndSettle();
      expect(trust.accepts(details()), isTrue);
    });

    testWidgets('podmiot z serwera: ciągi spacji nie udają osobnych wierszy, '
        'długi skrócony, żeby odcisk nie uciekał w dół okna', (tester) async {
      final trust = await pump(tester);
      final gap = ' ' * 30;
      final units = [for (var i = 0; i < 20; i++) '/OU=${'x' * 60}'].join();
      trust.accepts(
        details(subject: '/CN=a${gap}Odcisk SHA-256${gap}AB:CD$units'),
      );
      await tester.pumpAndSettle();

      final shown = tester
          .widgetList<SelectableText>(find.byType(SelectableText))
          .map((text) => text.data!)
          .firstWhere((text) => text.startsWith('/CN=a'));
      expect(shown, startsWith('/CN=a Odcisk SHA-256 AB:CD/OU=x'));
      expect(shown.length, lessThan(300));
      expect(shown, endsWith('…'));
      await tester.tap(_cancel);
      await tester.pumpAndSettle();
    });

    testWidgets('inny port hosta konta (np. obraz z wiadomości) bez okna', (
      tester,
    ) async {
      final trust = await pump(tester);
      trust.accepts(details(port: 8443));
      await tester.pumpAndSettle();
      expect(find.text('Niezaufany certyfikat serwera'), findsNothing);
    });

    testWidgets('obcy host bez okna; odmowa nie pyta drugi raz', (
      tester,
    ) async {
      final trust = await pump(tester);
      trust.accepts(details(host: 'obrazy.example.net'));
      await tester.pumpAndSettle();
      expect(find.text('Niezaufany certyfikat serwera'), findsNothing);

      trust.accepts(details());
      await tester.pumpAndSettle();
      await tester.tap(_cancel);
      await tester.pumpAndSettle();
      trust.accepts(details());
      await tester.pumpAndSettle();
      expect(find.text('Niezaufany certyfikat serwera'), findsNothing);
      expect(trust.pins, isEmpty);
    });

    testWidgets(
      'odmowa dotyczy całej pary host:port, także innego certyfikatu',
      (tester) async {
        final trust = await pump(tester);
        trust.accepts(details());
        await tester.pumpAndSettle();
        await tester.tap(_cancel);
        await tester.pumpAndSettle();
        expect(trust.isDeclined('chat.example.com:443'), isTrue);

        trust.accepts(details(sha: 'cd'));
        await tester.pumpAndSettle();
        expect(find.byType(CertificateDialog), findsNothing);
      },
    );

    testWidgets(
      'wygasły certyfikat ze zgodą: okno pyta jeszcze raz i mówi dlaczego',
      (tester) async {
        var now = DateTime(2098, 6);
        final trust = await pump(tester, now: () => now);
        await tester.runAsync(() => trust.trust(details()));
        now = DateTime(2099, 3);
        trust.accepts(details());
        await tester.pumpAndSettle();

        expect(find.text('Certyfikat serwera wygasł'), findsOneWidget);
        expect(find.textContaining('gdy był jeszcze ważny'), findsOneWidget);
        await tester.tap(_trustButton);
        await tester.pumpAndSettle();
        expect(trust.accepts(details()), isTrue);
      },
    );
  });

  group('ustawienia', () {
    Future<void> pump(
      WidgetTester tester,
      CertificateTrust trust, {
      bool supported = true,
      bool proxied = false,
    }) async {
      setView(tester, const Size(800, 900));
      await tester.pumpWidget(
        testApp(
          CertificateTrustScope(
            notifier: trust,
            child: SingleChildScrollView(
              child: CertificatesSection(
                supported: supported,
                usesProxy: (_) => proxied,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Certyfikaty serwerów'));
      await tester.pumpAndSettle();
    }

    testWidgets('lista zgód z usuwaniem', (tester) async {
      final trust = CertificateTrust();
      await trust.trust(details());
      await pump(tester, trust);

      expect(find.text('chat.example.com:443'), findsOneWidget);
      expect(
        find.text(formatFingerprint('ab' * 32, lines: true)),
        findsOneWidget,
      );
      await tester.tap(
        find.bySemanticsLabel('Usuń zgodę dla chat.example.com:443'),
      );
      await tester.pumpAndSettle();

      expect(trust.pins, isEmpty);
      expect(find.textContaining('Brak zapisanych zgód'), findsOneWidget);
    });

    testWidgets('pośrednik sieciowy: urząd i certyfikat klienta nie działają, '
        'ekran mówi to wprost', (tester) async {
      final trust = CertificateTrust();
      await trust.setAuthority(
        'chat.example.com:443',
        const CertificateAuthorityFile(pem: 'x', name: 'firma-ca.pem'),
      );
      await pump(tester, trust, proxied: true);
      expect(find.textContaining('te pliki nie są używane'), findsOneWidget);

      await tester.tap(
        find.bySemanticsLabel('Zmień certyfikaty dla chat.example.com:443'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('idą przez pośrednika sieciowego'),
        findsOneWidget,
      );
      expect(find.textContaining('NO_PROXY'), findsOneWidget);
    });

    testWidgets('odrzucony serwer: w ustawieniach można zmienić zdanie', (
      tester,
    ) async {
      final trust = CertificateTrust();
      trust
        ..accepts(details())
        ..decline('chat.example.com:443');
      await pump(tester, trust);

      expect(find.textContaining('Odrzucony do końca'), findsOneWidget);
      expect(find.textContaining('Brak zapisanych zgód'), findsNothing);
      await tester.tap(
        find.bySemanticsLabel(
          'Pokaż certyfikat chat.example.com:443 i zmień decyzję',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Niezaufany certyfikat serwera'), findsOneWidget);
      await tester.tap(_trustButton);
      await tester.pumpAndSettle();

      expect(trust.accepts(details()), isTrue);
      expect(trust.isDeclined('chat.example.com:443'), isFalse);
      expect(find.textContaining('Odrzucony do końca'), findsNothing);
    });

    testWidgets('w przeglądarce opis zamiast listy', (tester) async {
      await pump(tester, CertificateTrust(), supported: false);
      expect(
        find.textContaining('W przeglądarce certyfikatami zarządza'),
        findsOneWidget,
      );
    });

    testWidgets('okno wyboru pliku nie działa: komunikat o pliku, nie o '
        'certyfikacie', (tester) async {
      final trust = CertificateTrust();
      setView(tester, const Size(800, 900));
      await tester.pumpWidget(
        testApp(
          ServerCertificatesDialog(
            trust: trust,
            hostPort: 'chat.example.com:443',
            pick: (_) async => throw StateError('brak portalu'),
          ),
        ),
      );
      expect(find.text('chat.example.com:443'), findsOneWidget);
      await tester.tap(find.text('Wybierz plik…').first);
      await tester.pumpAndSettle();
      expect(
        find.text('Nie udało się otworzyć albo odczytać pliku.'),
        findsOneWidget,
      );
      expect(find.text('To nie jest poprawny plik certyfikatu.'), findsNothing);
    });

    testWidgets('zły plik urzędu i certyfikatu klienta: komunikat, nic nie '
        'zapisane', (tester) async {
      final trust = CertificateTrust();
      setView(tester, const Size(800, 900));
      await tester.pumpWidget(
        testApp(
          ServerCertificatesDialog(
            trust: trust,
            hostPort: 'chat.example.com:443',
            pick: (extensions) async => (
              name: 'zly.${extensions.first}',
              bytes: utf8.encode('to nie certyfikat'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Wybierz plik…').first);
      await tester.pumpAndSettle();
      expect(
        find.text('To nie jest poprawny plik certyfikatu.'),
        findsOneWidget,
      );
      expect(trust.authorityFor('chat.example.com:443'), isNull);

      await tester.tap(find.text('Wybierz plik…').last);
      await tester.pumpAndSettle();
      await tester.enterText(entryField('Hasło do pliku'), 'x');
      await tester.tap(find.text('Zapisz certyfikat'));
      await tester.pumpAndSettle();
      expect(
        find.text('To nie jest poprawny plik certyfikatu.'),
        findsNWidgets(2),
      );
      expect(trust.clientFor('chat.example.com:443'), isNull);
    });
  });
}
