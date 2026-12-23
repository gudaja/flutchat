@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'uikit_rows.dart';

/// Formularz okna aplikacji z błędami pól od aplikacji.
final _form = blocks([
  {
    'type': 'input',
    'blockId': 'b1',
    'label': plain('Tytuł'),
    'element': {
      'type': 'plain_text_input',
      'actionId': 'title',
      'initialValue': 'Awaria',
    },
  },
  {
    'type': 'input',
    'blockId': 'b2',
    'label': plain('Rodzaj'),
    'hint': plain('Pomaga w przydziale'),
    'element': {
      'type': 'static_select',
      'actionId': 'kind',
      'placeholder': plain('Wybierz rodzaj'),
      'options': [
        {'text': plain('Błąd'), 'value': 'bug'},
      ],
    },
  },
]);

Widget _formRow(BuildContext context, {required bool busy}) => SizedBox(
  width: 420,
  child: RcUiKitBlocks(
    blocks: _form,
    scope: RcUiKitScope(
      labels: labels,
      text: (context, t, style) => Text(t.text, style: style),
      plain: (t) => t.text,
      image: (_) => testScope(context).image(Uri()),
      onAction: (_, _) {},
      onChanged: (_, _) {},
      busy: busy,
      errors: const {'title': 'Tytuł jest za krótki', 'kind': 'Wybierz rodzaj'},
    ),
  ),
);

Widget _avatar(BuildContext context) =>
    RcAvatar(name: 'anna', size: RcMetrics.of(context).videoConfPopupAvatar);

final _rows = [
  for (final variant in RcBannerVariant.values)
    GoldenRow(
      'baner ${variant.name}',
      (state, focusNode) => SizedBox(
        width: 480,
        child: RcUiKitBanner(
          title: 'Przerwa techniczna',
          mark: const RcUiKitAppMark(label: 'Od aplikacji'),
          variant: variant,
          closeLabel: 'Zamknij',
          onClose: () {},
          child: const Text('Serwer będzie niedostępny dziś o 22:00.'),
        ),
      ),
    ),
  GoldenRow(
    'formularz z błędami',
    (state, focusNode) => Builder(
      builder: (context) =>
          _formRow(context, busy: state == GoldenState.disabled),
    ),
  ),
];

final _callRows = [
  GoldenRow(
    'rozpoczęcie',
    (state, focusNode) => Builder(
      builder: (context) => RcVideoConfPopup(
        title: 'Rozpocznij rozmowę',
        semanticLabel: 'Rozpocznij rozmowę: anna',
        avatar: _avatar(context),
        name: 'anna',
        controls: [
          RcIconButton(
            icon: RcIcons.mic,
            semanticLabel: 'Mikrofon',
            active: true,
            onPressed: state == GoldenState.disabled ? null : () {},
          ),
          RcIconButton(
            icon: RcIcons.videoOff,
            semanticLabel: 'Kamera',
            onPressed: state == GoldenState.disabled ? null : () {},
          ),
        ],
        actions: [
          RcButton(
            onPressed: state == GoldenState.disabled ? null : () {},
            child: const Text('Zadzwoń'),
          ),
          RcButton(
            variant: RcButtonVariant.secondary,
            onPressed: () {},
            child: const Text('Anuluj'),
          ),
        ],
      ),
    ),
  ),
  GoldenRow(
    'przychodzące',
    (state, focusNode) => Builder(
      builder: (context) => RcVideoConfPopup(
        title: 'Połączenie przychodzące od',
        semanticLabel: 'Połączenie przychodzące od anna',
        avatar: _avatar(context),
        name: 'Anna Nowak z bardzo długim nazwiskiem do zawinięcia',
        busy: state == GoldenState.disabled,
        controls: [
          RcIconButton(
            icon: RcIcons.cross,
            semanticLabel: 'Wycisz i schowaj',
            onPressed: () {},
          ),
        ],
        actions: [
          RcButton(onPressed: () {}, child: const Text('Odbierz')),
          RcButton(
            variant: RcButtonVariant.secondaryDanger,
            onPressed: () {},
            child: const Text('Odrzuć'),
          ),
        ],
      ),
    ),
  ),
];

final _messageRows = [
  GoldenRow(
    'wiadomość: zakończona',
    (state, focusNode) => RcVideoConfMessage(
      status: RcVideoConfStatus.ended,
      text: 'Rozmowa zakończona',
      footer: [
        RcButton(
          size: RcButtonSize.small,
          variant: RcButtonVariant.secondary,
          onPressed: state == GoldenState.disabled ? null : () {},
          child: const Text('Oddzwoń'),
        ),
        const Text('Nikt nie odebrał'),
      ],
    ),
  ),
  GoldenRow(
    'wiadomość: dzwoni',
    (state, focusNode) => const RcVideoConfMessage(
      status: RcVideoConfStatus.calling,
      text: 'Dzwonię',
      footer: [Text('Czekam na odebranie')],
    ),
  ),
  GoldenRow(
    'wiadomość: trwa',
    (state, focusNode) => Builder(
      builder: (context) => RcVideoConfMessage(
        status: RcVideoConfStatus.ongoing,
        text: 'Trwa rozmowa',
        footer: [
          RcButton(
            size: RcButtonSize.small,
            onPressed: state == GoldenState.disabled ? null : () {},
            child: const Text('Dołącz'),
          ),
          for (final name in ['anna', 'bartek'])
            RcAvatar(name: name, size: RcMetrics.of(context).videoConfIcon),
          const Text('dołączyli'),
        ],
      ),
    ),
  ),
];

void main() {
  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('okna aplikacji: $id, ${profile.name}', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_uikit_surfaces',
          theme: goldenTheme(id, profile),
          rows: _rows,
          states: const [GoldenState.normal, GoldenState.disabled],
        );
      });
      testWidgets('rozmowy wideo: $id, ${profile.name}', (tester) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_video_conf',
          theme: goldenTheme(id, profile),
          rows: _callRows,
          states: const [GoldenState.normal, GoldenState.disabled],
        );
      });
      testWidgets('wiadomości o rozmowie: $id, ${profile.name}', (
        tester,
      ) async {
        await expectGoldenMatrix(
          tester,
          component: 'rc_video_conf_message',
          theme: goldenTheme(id, profile),
          rows: _messageRows,
          states: const [GoldenState.normal, GoldenState.disabled],
        );
      });
    }
  }
}
