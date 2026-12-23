import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  testWidgets('wiersz przełącznika: nazwa czytana raz, z opisem i stanem', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.light()),
        home: Scaffold(
          body: Column(
            children: [
              ToggleRow(
                label: 'Wycisz @all i @here',
                value: true,
                onChanged: (_) {},
              ),
              ToggleRow(
                label: 'Wycisz',
                description: 'Bez powiadomień',
                value: false,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(ToggleRow).first),
      matchesSemantics(
        label: 'Wycisz @all i @here',
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.byType(ToggleRow).last).label,
      'Wycisz\nBez powiadomień',
    );
    handle.dispose();
  });

  testWidgets('pole wyboru: nazwa i wartość czytane raz', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.light()),
        home: Scaffold(
          body: SelectField<String>(
            label: 'Dźwięk',
            value: 'd',
            options: const [('d', 'Domyślnie'), ('n', 'Brak')],
            onChanged: (_) {},
          ),
        ),
      ),
    );
    final button = find.byWidgetPredicate((w) => w is RcTapTarget);
    expect(tester.getSemantics(button).label, 'Dźwięk: Domyślnie');
    handle.dispose();
  });
}
