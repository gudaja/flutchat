import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';

/// Golden w układzie wycinka `docs/design/wzorce/<nazwa>` (tło i położenie
/// jak we wzorcu), do porównania kolorów skryptem
/// `tool/design/porownaj_wzorzec.py`.
///
/// [builder] dostaje kontekst z motywem; zapis do
/// `../goldens/<component>/<prefix>_<motyw>.png`.
Future<void> expectWzorzecGolden(
  WidgetTester tester, {
  required String component,
  required String id,
  required Size size,
  required WidgetBuilder builder,
  String prefix = 'wzorzec',
  Future<void> Function()? interact,
}) async {
  useFixedView(tester);
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(RcThemes.byId(id)!),
      themeAnimationDuration: Duration.zero,
      home: Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(
          key: const ValueKey('wzorzec'),
          child: SizedBox.fromSize(
            size: size,
            child: Builder(builder: builder),
          ),
        ),
      ),
    ),
  );
  await interact?.call();
  await expectLater(
    find.byKey(const ValueKey('wzorzec')),
    matchesGoldenFile('../goldens/$component/${prefix}_$id.png'),
  );
}
