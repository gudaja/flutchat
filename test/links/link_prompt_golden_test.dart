@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/links/system_links.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../login/entry_harness.dart' show setView;
import '../login/golden_frames.dart';

class _Source implements LinkSource {
  final controller = StreamController<Uri>.broadcast();

  @override
  Stream<Uri> get links => controller.stream;
}

/// Okno zgody linku (SYS-04): obcy serwer i logowanie z linku, z długim adresem punycode
/// z portem i podścieżką (adres docelowy nie może się uciąć ani zawinąć w środku hosta).
void main() {
  setUpAll(loadGoldenFonts);

  const host = 'xn--czat-dugi-adres-firmowy-9kc.example.org:8443/rocket/chat';
  const links = {
    'serwer': 'rocketchat://room?host=$host&path=channel/ogolny',
    'logowanie': 'rocketchat://auth?host=$host&token=tokentoken&userId=u1',
  };

  Future<void> pump(
    WidgetTester tester, {
    required RcThemeBundle theme,
    required Size size,
    required String link,
    double textScale = 1,
  }) async {
    setView(tester, size, textScale: textScale);
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    final source = _Source();
    final hub = LinkHub(source: source);
    final store = MemorySessionStore();
    final session = SessionCubit(
      store: store,
      accountFactory: FakeAccounts().call,
    );
    final server = ServerCubit(MockServerApi());
    final flow = InviteFlow(api: MockServerApi());
    final router = GoRouter(
      initialLocation: Routes.rooms,
      routes: [
        GoRoute(
          path: Routes.rooms,
          builder: (_, _) => const Scaffold(body: SizedBox.expand()),
        ),
      ],
    );
    addTearDown(() async {
      router.dispose();
      await hub.close();
      await flow.close();
      await server.close();
      await session.close();
    });
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: session),
          BlocProvider.value(value: server),
          BlocProvider.value(value: flow),
        ],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: buildThemeData(theme),
          themeAnimationDuration: Duration.zero,
          locale: const Locale('pl'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          routerConfig: router,
          builder: (context, child) => SystemLinks(
            hub: hub,
            router: router,
            sessionStore: store,
            child: child!,
          ),
        ),
      ),
    );
    await session.restore();
    await tester.pumpAndSettle();
    source.controller.add(Uri.parse(link));
    await tester.pumpAndSettle();
  }

  for (final id in ['light', 'dark']) {
    for (final profile in RcInputProfile.values) {
      for (final MapEntry(key: name, value: link) in links.entries) {
        testWidgets('okno zgody ($name): $id, ${profile.name}', (tester) async {
          await pump(
            tester,
            theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
            size: goldenFrame(profile),
            link: link,
          );
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              'goldens/okno-zgody/${name}_${id}_${profile.name}.png',
            ),
          );
        });
      }
    }
  }

  testWidgets('okno zgody (logowanie): 320 px, tekst 200%', (tester) async {
    await pump(
      tester,
      theme: RcThemes.light(),
      size: const Size(320, 640),
      link: links['logowanie']!,
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/okno-zgody/logowanie_320_tekst200.png'),
    );
  });
}
