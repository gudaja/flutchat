import 'dart:async';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/connection_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';

void main() {
  late StreamController<RealtimeStatus> statuses;
  late MockRealtime realtime;

  setUp(() {
    statuses = StreamController<RealtimeStatus>.broadcast();
    realtime = MockRealtime();
    when(() => realtime.statusChanges).thenAnswer((_) => statuses.stream);
  });

  // Bez czekania: nasłuch powstał w udawanym czasie testu widżetów.
  tearDown(() => unawaited(statuses.close()));

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      theme: buildThemeData(RcThemes.light()),
      locale: const Locale('pl'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: RoomListConnectionBar(realtime: realtime),
    ),
  );

  Future<void> status(WidgetTester tester, RealtimeStatus value) async {
    statuses.add(value);
    await tester.pump();
    await tester.pump();
  }

  testWidgets(
    'brak połączenia widać po sekundzie, a po powrocie znika od razu',
    (tester) async {
      await pump(tester);
      await status(tester, RealtimeStatus.connected);
      expect(find.byType(ConnectionBar), findsNothing);

      await status(tester, RealtimeStatus.connecting);
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.byType(ConnectionBar), findsNothing);
      // Przejście między stanami bez połączenia nie liczy sekundy od nowa.
      await status(tester, RealtimeStatus.waiting);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Brak połączenia z serwerem.'), findsOneWidget);
      await status(tester, RealtimeStatus.connecting);
      expect(find.text('Łączenie…'), findsOneWidget);

      await status(tester, RealtimeStatus.connected);
      expect(find.byType(ConnectionBar), findsNothing);
    },
  );

  testWidgets('krótkie łączenie i wylogowanie nie pokazują paska', (
    tester,
  ) async {
    await pump(tester);
    await status(tester, RealtimeStatus.connecting);
    await tester.pump(const Duration(milliseconds: 500));
    await status(tester, RealtimeStatus.connected);
    await status(tester, RealtimeStatus.unauthorized);
    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(ConnectionBar), findsNothing);
  });
}
