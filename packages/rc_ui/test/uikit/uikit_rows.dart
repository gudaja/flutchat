import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../message/golden_rows.dart' show previewImage;

Map<String, Object?> plain(String text) => {'type': 'plain_text', 'text': text};

const labels = RcUiKitLabels(
  selectPlaceholder: 'Wybierz',
  datePlaceholder: 'Wybierz datę',
  more: 'Więcej',
  videoConference: 'Rozmowa wideo',
  timePlaceholder: 'Wybierz godzinę',
  showMore: 'Pokaż więcej',
);

/// Zakres bloków z tekstem bez markdownu i obrazem z próbki.
RcUiKitScope testScope(
  BuildContext context, {
  bool busy = false,
  void Function(UiKitElement element, Object? value)? onAction,
  Future<String?> Function(BuildContext context, String? initial)? pickDate,
  Future<String?> Function(BuildContext context, String? initial)? pickTime,
  ImageProvider Function(Uri url)? image,
  Map<String, String> errors = const {},
}) {
  final colors = RcColors.of(context);
  String text(UiKitText t) => t.text;
  return RcUiKitScope(
    labels: labels,
    text: (context, t, style) => Text(text(t), style: style),
    plain: text,
    image: image ?? (_) => previewImage(colors),
    onAction: onAction ?? (_, _) {},
    busy: busy,
    pickDate: pickDate,
    pickTime: pickTime,
    errors: errors,
  );
}

/// Bloki z JSON-a jak w wiadomości.
List<UiKitBlock> blocks(List<Object?> json) => parseUiKitBlocks(json);

final sectionBlocks = blocks([
  {
    'type': 'section',
    'text': {'type': 'mrkdwn', 'text': 'Ankieta: który dzień?'},
    'accessory': {
      'type': 'button',
      'actionId': 'vote',
      'text': plain('Głosuj'),
    },
  },
  {
    'type': 'section',
    'fields': [plain('Pole 1'), plain('Pole 2'), plain('Pole 3')],
  },
  {'type': 'divider'},
  {
    'type': 'context',
    'elements': [
      {
        'type': 'image',
        'imageUrl': 'https://example.com/a.png',
        'altText': 'logo',
      },
      plain('Aplikacja testowa'),
    ],
  },
]);

final actionBlocks = blocks([
  {
    'type': 'actions',
    'elements': [
      {
        'type': 'button',
        'actionId': 'ok',
        'style': 'primary',
        'text': plain('Tak'),
      },
      {
        'type': 'button',
        'actionId': 'no',
        'style': 'danger',
        'text': plain('Usuń'),
      },
      {'type': 'button', 'actionId': 'later', 'text': plain('Później')},
      {
        'type': 'static_select',
        'actionId': 'pick',
        'placeholder': plain('Wybierz opcję'),
        'options': [
          {'text': plain('Jeden'), 'value': '1'},
          {'text': plain('Dwa'), 'value': '2'},
        ],
      },
      {
        'type': 'overflow',
        'actionId': 'more',
        'options': [
          {'text': plain('Edytuj'), 'value': 'edit'},
          {'text': plain('Usuń'), 'value': 'del'},
        ],
      },
    ],
  },
  // Osobny blok: szósty element w jednym bloku schowałby się za „Pokaż więcej”.
  {
    'type': 'actions',
    'elements': [
      {'type': 'datepicker', 'actionId': 'date', 'initialDate': '2026-12-24'},
    ],
  },
]);

final otherBlocks = blocks([
  {
    'type': 'input',
    'label': plain('Opis'),
    'hint': plain('Najwyżej 100 znaków'),
    'element': {
      'type': 'plain_text_input',
      'actionId': 'desc',
      'placeholder': plain('Wpisz opis'),
    },
  },
  {
    'type': 'actions',
    'elements': [
      {
        'type': 'toggle_switch',
        'actionId': 'sw',
        'options': [
          {'text': plain('Powiadomienia'), 'value': 'n'},
        ],
      },
      {
        'type': 'checkbox',
        'actionId': 'cb',
        'options': [
          {'text': plain('Zgoda'), 'value': 'z'},
        ],
      },
    ],
  },
  {
    'type': 'preview',
    'title': [plain('Tytuł podglądu')],
    'description': [plain('Opis strony z aplikacji')],
    'thumb': {'url': 'https://example.com/t.png'},
    'externalUrl': 'https://example.com',
  },
  {'type': 'video_conf', 'callId': 'c1', 'appId': 'videoconf-core'},
]);

/// Bloki NAP-31: `callout`, `time_picker`, `linear_scale`, `conditional` i „Pokaż więcej”.
final nap31Json = <Object?>[
  {
    'type': 'callout',
    'variant': 'warning',
    'title': plain('Uwaga: dane osobowe'),
    'text': plain('Formularz wysyła imię i adres e-mail do aplikacji.'),
    'accessory': {
      'type': 'button',
      'actionId': 'more',
      'text': plain('Szczegóły'),
    },
  },
  {
    'type': 'callout',
    'variant': 'info',
    'text': plain('Ankieta potrwa minutę.'),
  },
  {
    'type': 'conditional',
    'when': {
      'engine': ['rocket.chat'],
    },
    'render': [
      {
        'type': 'actions',
        'elements': [
          {
            'type': 'linear_scale',
            'actionId': 'nps',
            'initialValue': 7,
            'preLabel': plain('Wcale'),
            'postLabel': plain('Bardzo chętnie'),
          },
        ],
      },
    ],
  },
  {
    'type': 'actions',
    'elements': [
      {'type': 'datepicker', 'actionId': 'date', 'initialDate': '2026-12-24'},
      {
        'type': 'time_picker',
        'actionId': 'time',
        'initialTime': '14:30',
        'timezone': 'Europe/Warsaw',
      },
      for (final (id, text) in [
        ('a', 'Tak'),
        ('b', 'Nie'),
        ('c', 'Może'),
        ('d', 'Później'),
        ('e', 'Nigdy'),
      ])
        {'type': 'button', 'actionId': id, 'text': plain(text)},
    ],
  },
];
