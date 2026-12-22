@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';
import 'rc_menu_test.dart' show rcMenuGoldenRows;
import 'wzorzec.dart';

void main() {
  setUpAll(loadMaterialIcons);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('RcMenu: $id, ${profile.name}', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_menu',
          theme: goldenTheme(id, profile),
          rows: rcMenuGoldenRows,
        );
      });
    }
  }

  // Wycinek menu-utworz (165×188): menu „Create new” otwarte z paska
  // nawigacji; wycinek zaczyna się 8 px pod górną krawędzią menu. Pasek
  // nawigacji z lewej (5 px) pomijamy: porównujemy samo menu.
  for (final id in ['light', 'dark']) {
    testWidgets('RcMenu: wycinek wzorca, $id', (tester) async {
      await expectWzorzecGolden(
        tester,
        component: 'rc_menu',
        id: id,
        size: const Size(165, 188),
        builder: (context) => ColoredBox(
          color: RcColors.of(context).surfaceTint,
          child: Stack(
            children: [
              Positioned(
                left: 5,
                top: -8,
                child: RcMenuPanel<String>(
                  autofocus: false,
                  onSelected: (_) {},
                  sections: const [
                    RcMenuSection(
                      title: 'Create new',
                      items: [
                        RcMenuItem(
                          value: 'dm',
                          label: 'Direct message',
                          icon: Icons.chat_bubble_outline,
                        ),
                        RcMenuItem(
                          value: 'discussion',
                          label: 'Discussion',
                          icon: Icons.forum_outlined,
                        ),
                        RcMenuItem(
                          value: 'channel',
                          label: 'Channel',
                          icon: Icons.tag,
                        ),
                        RcMenuItem(
                          value: 'team',
                          label: 'Team',
                          icon: Icons.groups_outlined,
                        ),
                      ],
                    ),
                    RcMenuSection(
                      items: [
                        RcMenuItem(
                          value: 'category',
                          label: 'Category',
                          icon: Icons.folder_outlined,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}
