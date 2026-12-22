@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'ikony.dart';

/// Okno „Utwórz kanał” jak na zrzucie 13: pola, przełącznik, przyciski.
Widget _createChannel(BuildContext context, {required FocusNode name}) {
  final m = RcMetrics.of(context);
  final t = RcTypography.of(context);
  final c = RcColors.of(context);
  final gap = SizedBox(height: m.spacing(24));
  return RcModal(
    title: 'Create channel',
    closeLabel: 'Close',
    actions: [
      RcButton(
        variant: RcButtonVariant.secondary,
        onPressed: () {},
        child: const Text('Cancel'),
      ),
      RcButton(onPressed: () {}, child: const Text('Create')),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RcTextField(
          focusNode: name,
          label: 'Name',
          isRequired: true,
          description: 'No spaces or special characters',
          trailing: const Icon(RcIcons.hashtag),
        ),
        gap,
        const RcTextField(
          label: 'Topic',
          description: 'Displayed next to name',
        ),
        gap,
        const RcTextField(
          label: 'Members',
          placeholder: 'Add people',
          readOnly: true,
          trailing: Icon(RcIcons.chevronDown),
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Private',
                    style: t.p2m.copyWith(color: c.fontTitlesLabels),
                  ),
                  Text(
                    'People can only join by being invited',
                    style: t.c1.copyWith(color: c.fontSecondaryInfo),
                  ),
                ],
              ),
            ),
            RcToggle(value: true, semanticLabel: 'Private', onChanged: (_) {}),
          ],
        ),
      ],
    ),
  );
}

/// Otwiera okno w motywie [theme] na ekranie [size] i porównuje cały ekran.
Future<void> _expectScreen(
  WidgetTester tester, {
  required RcThemeBundle theme,
  required Size size,
  required String file,
}) async {
  useFixedView(tester, size: size);
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  final name = FocusNode();
  addTearDown(name.dispose);
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('ekran'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildThemeData(theme),
        themeAnimationDuration: Duration.zero,
        home: Builder(
          builder: (context) => ColoredBox(
            color: RcColors.of(context).surfaceTint,
            child: Center(
              child: RcButton(
                onPressed: () => showRcModal<void>(
                  context: context,
                  builder: (context) => _createChannel(context, name: name),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  name.requestFocus();
  // Zmiana fokusu dochodzi w mikrozadaniu; przebudowa w drugiej klatce.
  await tester.pump();
  await tester.pump();
  await expectLater(
    find.byKey(const ValueKey('ekran')),
    matchesGoldenFile(file),
  );
}

void main() {
  setUpAll(loadMaterialIcons);

  // Desktop: okno na szerokim ekranie; dotyk: telefon, okno na cały ekran.
  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('RcModal: $id, ${profile.name}', (tester) async {
        await _expectScreen(
          tester,
          theme: goldenTheme(id, profile),
          size: profile == RcInputProfile.desktop
              ? const Size(700, 640)
              : const Size(390, 720),
          file: '../goldens/rc_modal/${id}_${profile.name}.png',
        );
      });
    }
  }

  // Wycinek modal (660×700): okno 608 z zasłoną dookoła; wycinek obejmuje
  // 26 px zasłony z każdej strony.
  for (final id in ['light', 'dark']) {
    testWidgets('RcModal: wycinek wzorca, $id', (tester) async {
      await _expectScreen(
        tester,
        theme: RcThemes.byId(id)!,
        size: const Size(660, 701),
        file: '../goldens/rc_modal/wzorzec_$id.png',
      );
    });
  }
}
