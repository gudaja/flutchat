// Wiersze siatek golden kafelka wiadomości, paska akcji i separatorów
// (też dla testów kanarka).
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

import '../support/golden_matrix.dart';
import 'golden_rows.dart' show goldenEmoji;
import 'support.dart';

/// Szerokość kafelka w siatce: trzy stany mieszczą się w widoku 1200.
const tileGoldenWidth = 320.0;

/// Miejsce nad kafelkiem na pasek akcji (24 nad wierszem i margines).
const toolbarRoom = 28.0;

/// Kafelek we własnym `Overlay`: pasek akcji trafia do obrazu komórki.
Widget tileHost(Widget tile, {double width = tileGoldenWidth}) => SizedBox(
  width: width,
  child: Overlay.wrap(
    alwaysSizeToContent: true,
    child: Padding(
      padding: const EdgeInsets.only(top: toolbarRoom),
      child: tile,
    ),
  ),
);

/// Treść z jednego akapitu.
RcMessageBody textBody(String text) => RcMessageBody(
  blocks: [
    MdParagraph([MdText(text)]),
  ],
  options: testOptions(),
);

/// Cztery akcje paska jak w oryginale (reakcja, cytat, wątek, przekazanie).
List<RcMessageAction> testActions([void Function(String)? log]) => [
  for (final (icon, label) in [
    (RcIcons.emojiPlus, 'Dodaj reakcję'),
    (RcIcons.quote, 'Cytuj'),
    (RcIcons.thread, 'Odpowiedz w wątku'),
    (RcIcons.arrowForward, 'Przekaż'),
  ])
    RcMessageAction(
      icon: icon,
      label: label,
      onPressed: () => log?.call(label),
    ),
];

/// Awatar wiadomości z motywu.
Widget testAvatar(String name) => Builder(
  builder: (context) =>
      RcAvatar(name: name, size: RcMetrics.of(context).messageAvatar),
);

/// Kafelek z typowymi danymi; pozostałe parametry nadpisują wartości.
RcMessageTile testTile({
  FocusNode? focusNode,
  bool sequential = false,
  String name = 'alice',
  String? username,
  List<String> roles = const ['Owner'],
  String text = 'Cześć Bob!',
  Widget? body,
  String? editedLabel,
  String? pinnedLabel,
  String? starredLabel,
  String? encryptedLabel,
  bool highlighted = false,
  bool editing = false,
  bool pending = false,
  RcMessageFailure? failure,
  Widget? attachments,
  Widget? linkPreview,
  Widget? reactions,
  Widget? thread,
  List<RcMessageAction>? actions,
  RcMessageMenuCallback? onMenu,
  bool menuOpen = false,
}) => RcMessageTile(
  semanticLabel: '$name, 9:39 PM. $text',
  sequential: sequential,
  avatar: testAvatar(name),
  name: name,
  username: username,
  roles: roles,
  time: '9:39 PM',
  timeTooltip: '22 grudnia 2026 21:39',
  editedLabel: editedLabel,
  pinnedLabel: pinnedLabel,
  starredLabel: starredLabel,
  encryptedLabel: encryptedLabel,
  highlighted: highlighted,
  editing: editing,
  pending: pending,
  failure: failure,
  attachments: attachments,
  linkPreview: linkPreview,
  reactions: reactions,
  thread: thread,
  actions: actions ?? testActions(),
  menuLabel: 'Więcej',
  onMenu: onMenu ?? (_, _) {},
  menuOpen: menuOpen,
  focusNode: focusNode,
  body: body ?? textBody(text),
);

RcMessageFailure testFailure({VoidCallback? onRetry, VoidCallback? onDelete}) =>
    RcMessageFailure(
      label: 'Nie wysłano',
      retryLabel: 'Ponów',
      onRetry: onRetry ?? () {},
      deleteLabel: 'Usuń',
      onDelete: onDelete ?? () {},
    );

GoldenRow _tileRow(String label, RcMessageTile Function(FocusNode) build) =>
    GoldenRow(label, (s, node) => tileHost(build(node)));

/// Układ: pełna, z loginem i znacznikami, sekwencyjna.
final tileGoldenRows = [
  _tileRow('pełna', (n) => testTile(focusNode: n)),
  _tileRow(
    'login, znaczniki',
    (n) => testTile(
      focusNode: n,
      name: 'Alice Kowalska',
      username: '@alice',
      roles: const ['Owner', 'Moderator'],
      editedLabel: 'Edytowano dzisiaj o 21:40',
      pinnedLabel: 'Przypięta',
      starredLabel: 'Oznaczona gwiazdką',
    ),
  ),
  _tileRow(
    'sekwencyjna',
    (n) => testTile(focusNode: n, sequential: true, text: 'Druga wiadomość'),
  ),
  _tileRow(
    'sekw., znaczniki',
    (n) => testTile(
      focusNode: n,
      sequential: true,
      text: 'Poprawiona',
      editedLabel: 'Edytowano',
      starredLabel: 'Oznaczona gwiazdką',
    ),
  ),
  _tileRow(
    'długa treść',
    (n) => testTile(
      focusNode: n,
      text:
          'Długa wiadomość, która zawija się w kilku liniach, żeby było '
          'widać wyrównanie awatara do pierwszej linii.',
    ),
  ),
];

/// Stany: podświetlenie, edycja, oczekiwanie, błąd, miejsca i otwarte menu.
final tileStateGoldenRows = [
  _tileRow('podświetlona', (n) => testTile(focusNode: n, highlighted: true)),
  _tileRow('edytowana', (n) => testTile(focusNode: n, editing: true)),
  _tileRow('oczekująca', (n) => testTile(focusNode: n, pending: true)),
  _tileRow('błąd', (n) => testTile(focusNode: n, failure: testFailure())),
  _tileRow(
    'reakcje, wątek',
    (n) => testTile(
      focusNode: n,
      reactions: RcReactionBar(
        reactions: const [
          RcReaction(shortCode: ':thumbsup:', count: 2, label: 'bob, carol'),
          RcReaction(shortCode: ':tada:', count: 1, label: 'ja', mine: true),
        ],
        emojiResolver: goldenEmoji,
        onToggle: (_) {},
      ),
      thread: RcThreadSummaryRow(
        openLabel: 'View thread',
        onOpen: () {},
        repliesLabel: '1 replies, 9:39 PM',
      ),
    ),
  ),
  _tileRow('menu otwarte', (n) => testTile(focusNode: n, menuOpen: true)),
];

/// Wiadomości systemowe.
final systemTileGoldenRows = [
  for (final (label, text, highlighted, archived) in [
    ('zwykła', 'alice dołącza do kanału', false, false),
    (
      'długa',
      'alice zmienia temat pokoju na: Plan wydania 1.2 i lista zadań',
      false,
      false,
    ),
    ('podświetlona', 'bob opuszcza kanał', true, false),
    ('tylko na urządzeniu', 'alice dołącza do kanału', false, true),
  ])
    GoldenRow(
      label,
      (s, node) => SizedBox(
        width: tileGoldenWidth,
        child: Builder(
          builder: (context) => RcSystemMessageTile(
            focusNode: node,
            text: text,
            time: '9:39 PM',
            archivedLabel: archived ? 'Tylko na tym urządzeniu' : null,
            highlighted: highlighted,
            avatar: RcAvatar(
              name: text,
              size: RcMetrics.of(context).systemMessageAvatar,
            ),
          ),
        ),
      ),
    ),
];

/// Pasek akcji samodzielnie.
final toolbarGoldenRows = [
  GoldenRow(
    'pięć przycisków',
    (s, node) => RcMessageHoverToolbar(
      actions: testActions(),
      menuLabel: 'Więcej',
      onMenu: (_) {},
    ),
  ),
  GoldenRow(
    'menu otwarte',
    (s, node) => RcMessageHoverToolbar(
      actions: testActions(),
      menuLabel: 'Więcej',
      onMenu: (_) {},
      menuOpen: true,
    ),
  ),
  GoldenRow(
    'tylko menu',
    (s, node) => RcMessageHoverToolbar(
      actions: const [],
      menuLabel: 'Więcej',
      onMenu: (_) {},
    ),
  ),
];

/// Separatory dnia i nieprzeczytanych.
final dividerGoldenRows = [
  for (final (label, child) in [
    ('dzień', const RcDayDivider(label: 'December 22nd, 2026')),
    (
      'dzień, długi',
      const RcDayDivider(label: 'Poniedziałek, 22 grudnia 2026'),
    ),
    ('nieprzeczytane', const RcUnreadDivider(label: 'unread messages')),
  ])
    GoldenRow(
      label,
      (s, node) => SizedBox(width: tileGoldenWidth, child: child),
    ),
];
