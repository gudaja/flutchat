import 'package:flutchat/src/profile/account_nav.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'account_harness.dart';

void main() {
  Future<List<AccountPage>> pumpNav(
    WidgetTester tester, {
    RcThemeBundle? theme,
  }) async {
    final opened = <AccountPage>[];
    await tester.pumpWidget(
      accountApp(
        // Jak w powłoce: panel leży w miejscu listy pokoi, w palecie nawigacji.
        Builder(
          builder: (context) => RcNavScope(
            child: AccountNav(
              current: AccountPage.profile,
              settings: const ServerSettings({}),
              theme: Theme.of(context),
              onOpen: opened.add,
              onClose: () {},
            ),
          ),
        ),
        theme: theme,
      ),
    );
    return opened;
  }

  Color tileColor(WidgetTester tester, String label) {
    final box = tester.widget<Container>(
      find
          .ancestor(of: find.text(label), matching: find.byType(Container))
          .first,
    );
    return (box.decoration! as BoxDecoration).color!;
  }

  testWidgets('jasny motyw: panel konta jasny jak w oryginale', (tester) async {
    final opened = await pumpNav(tester);
    final light = RcThemes.light().colors;

    // `Sidebar` stron konta w oryginale ma paletę treści, nie ciemną paletę nawigacji.
    expect(tileColor(tester, 'Profil'), light.surfaceSelected);
    expect(
      tester.widget<Text>(find.text('Profil')).style?.color,
      light.fontTitlesLabels,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == light.surfaceSidebar,
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Bezpieczeństwo'));
    expect(opened, [AccountPage.security]);
  });

  testWidgets('ciemny motyw: kolory panelu z ciemnej palety', (tester) async {
    await pumpNav(tester, theme: RcThemes.dark());
    final dark = RcThemes.dark().colors;

    expect(tileColor(tester, 'Profil'), dark.surfaceSelected);
    expect(
      find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == dark.surfaceSidebar,
      ),
      findsOneWidget,
    );
  });
}
