import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/panels/lists/discussions_panel.dart';
import 'package:flutchat/src/room/panels/lists/files_panel.dart';
import 'package:flutchat/src/room/panels/lists/mentions_panel.dart';
import 'package:flutchat/src/room/panels/lists/pinned_panel.dart';
import 'package:flutchat/src/room/panels/lists/search_panel.dart';
import 'package:flutchat/src/room/panels/lists/starred_panel.dart';
import 'package:flutchat/src/room/panels/lists/thread_panel.dart';
import 'package:flutchat/src/room/panels/lists/threads_panel.dart';
import 'package:flutchat/src/room/panels/room/add_members_panel.dart';
import 'package:flutchat/src/room/panels/room/edit_panel.dart';
import 'package:flutchat/src/room/panels/room/info_panel.dart';
import 'package:flutchat/src/room/panels/room/members_panel.dart';
import 'package:flutchat/src/room/panels/room/notifications_panel.dart';
import 'package:flutchat/src/room/panels/room/team_channels_panel.dart';
import 'package:flutchat/src/room/panels/room/user_panel.dart';
import 'package:flutchat/src/room/panels/room_panel.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/uikit/uikit_view_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

export 'package:flutchat/src/room/panels/room_panel.dart';

/// Identyfikatory paneli (człony adresu), do otwierania z innych miejsc.
abstract final class RoomPanelIds {
  static const thread = 'watek';
  static const threads = 'watki';
  static const discussions = 'dyskusje';
  static const mentions = 'wzmianki';
  static const starred = 'gwiazdki';
  static const pinned = 'przypiete';
  static const files = 'pliki';
  static const search = 'szukaj';
  static const info = 'informacje';
  static const edit = 'edycja';
  static const members = 'czlonkowie';
  static const addMembers = 'dodaj-czlonkow';
  static const user = 'uzytkownik';
  static const notifications = 'powiadomienia-pokoju';
  static const app = 'aplikacja';
  static const teamChannels = 'kanaly-zespolu';
}

RoomType? _type(RoomRules rules) => rules.entry?.type;

bool _groupLike(RoomRules rules) =>
    _type(rules) == RoomType.channel || _type(rules) == RoomType.privateGroup;

/// Rozmowa bezpośrednia z jedną osobą (`direct` w oryginale, nie `direct_multiple`).
bool _directWithOne(RoomRules rules) {
  final entry = rules.entry;
  return entry != null && directPeerId(entry, rules.me.id) != null;
}

RoomAdminRules _admin(RoomRules rules) => RoomAdminRules(
  me: rules.me,
  entry: rules.entry,
  permissions: rules.permissions,
);

/// Nieprzeczytane wątki jak w oryginale (`useThreadRoomAction`): wzmianka czerwona,
/// wzmianka grupowa żółta, pozostałe niebieskie.
Widget? _unreadThreads(BuildContext context, RoomRules rules) {
  final subscription = rules.entry?.subscription;
  final count = subscription?.unreadThreads.length ?? 0;
  if (subscription == null || count == 0) return null;
  return RcBadge(
    label: count > 99 ? '99+' : '$count',
    variant: subscription.unreadThreadMentions.isNotEmpty
        ? RcBadgeVariant.danger
        : subscription.unreadThreadGroupMentions.isNotEmpty
        ? RcBadgeVariant.warning
        : RcBadgeVariant.primary,
    semanticLabel: context.l10n.roomPanelThreadsUnread(count),
  );
}

/// Panele boczne pokoju; akcje nagłówka w kolejności [RoomPanel.order], jak w oryginale
/// (`client/hooks/roomActions`). Treść każdego panelu jest w osobnym pliku w `lists/`
/// albo `room/`.
final roomPanels = <RoomPanel>[
  RoomPanel(
    id: RoomPanelIds.info,
    icon: RcIcons.infoCircled,
    label: (l10n) => l10n.roomPanelInfo,
    order: 1,
    visible: _groupLike,
    builder: infoPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.user,
    icon: RcIcons.user,
    label: (l10n) => l10n.roomPanelUser,
    order: 1,
    visible: _directWithOne,
    builder: userPanel,
  ),
  // Główny pokój zespołu (`useTeamChannelsRoomAction`): przed wątkami, jak w oryginale.
  RoomPanel(
    id: RoomPanelIds.teamChannels,
    icon: RcIcons.hash,
    label: (l10n) => l10n.roomPanelTeamChannels,
    order: 2,
    visible: (rules) =>
        (rules.entry?.room?.teamMain ?? false) &&
        rules.entry?.room?.teamId != null,
    builder: teamChannelsPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.threads,
    icon: RcIcons.thread,
    label: (l10n) => l10n.roomPanelThreads,
    order: 2,
    visible: (rules) => rules.settings.threadsEnabled,
    badge: _unreadThreads,
    builder: threadsPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.discussions,
    icon: RcIcons.discussion,
    label: (l10n) => l10n.roomPanelDiscussions,
    order: 3,
    visible: (rules) =>
        rules.settings.discussionEnabled &&
        rules.entry?.room?.parentRoomId == null,
    builder: discussionsPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.search,
    icon: RcIcons.magnifier,
    label: (l10n) => l10n.roomPanelSearch,
    order: 5,
    local: true,
    builder: searchPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.mentions,
    icon: RcIcons.at,
    label: (l10n) => l10n.roomPanelMentions,
    order: 6,
    section: RoomPanelSection.organization,
    visible: _groupLike,
    builder: mentionsPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.members,
    icon: RcIcons.members,
    label: (l10n) => l10n.roomPanelMembers,
    order: 7,
    // Rozmowa z kilkoma osobami ma listę członków zamiast informacji o rozmówcy.
    visible: (rules) =>
        (_groupLike(rules) ||
            (_type(rules) == RoomType.direct && !_directWithOne(rules))) &&
        _admin(rules).canViewMembers,
    builder: membersPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.files,
    icon: RcIcons.clip,
    label: (l10n) => l10n.roomPanelFiles,
    order: 9,
    section: RoomPanelSection.organization,
    builder: filesPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.pinned,
    icon: RcIcons.pin,
    label: (l10n) => l10n.roomPanelPinned,
    order: 10,
    section: RoomPanelSection.organization,
    visible: (rules) => rules.settings.allowPinning,
    builder: pinnedPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.starred,
    icon: RcIcons.star,
    label: (l10n) => l10n.roomPanelStarred,
    order: 11,
    section: RoomPanelSection.organization,
    builder: starredPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.notifications,
    icon: RcIcons.bell,
    label: (l10n) => l10n.roomPanelNotifications,
    order: 12,
    section: RoomPanelSection.customization,
    visible: (rules) => _admin(rules).canEditNotifications,
    builder: notificationsPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.thread,
    icon: RcIcons.thread,
    label: (l10n) => l10n.roomPanelThread,
    visible: (rules) => rules.settings.threadsEnabled,
    local: true,
    builder: threadPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.edit,
    icon: RcIcons.edit,
    label: (l10n) => l10n.roomPanelEdit,
    visible: (rules) => _admin(rules).canEdit,
    builder: editPanel,
  ),
  // Karta dowolnego użytkownika (`uzytkownik/<login>`, np. z awatara) w każdym pokoju;
  // w nagłówku tylko rozmówca rozmowy bezpośredniej (wpis wyżej).
  RoomPanel(
    id: RoomPanelIds.user,
    icon: RcIcons.user,
    label: (l10n) => l10n.roomPanelUser,
    builder: userPanel,
  ),
  RoomPanel(
    id: RoomPanelIds.addMembers,
    icon: RcIcons.userPlus,
    label: (l10n) => l10n.roomPanelAddMembers,
    visible: (rules) => _admin(rules).canAddMembers,
    builder: addMembersPanel,
  ),
  // Panel otwierany przez aplikację (`contextual_bar.open`, `aplikacja/<viewId>`).
  RoomPanel(
    id: RoomPanelIds.app,
    icon: RcIcons.cube,
    label: (l10n) => l10n.uiKitAppPanel,
    takesFocus: false,
    builder: (context, args) => UiKitAppPanel(
      account: RoomScope.of(context).account,
      viewId: args.param,
      rid: args.rid,
      close: args.close,
    ),
  ),
];

/// Panel [id] dostępny w pokoju; null, gdy go nie ma, jest ukryty albo bez treści.
RoomPanel? availableRoomPanel(
  List<RoomPanel> panels,
  String? id,
  RoomRules rules,
) => panels
    .where((panel) => panel.id == id && panel.availableIn(rules))
    .firstOrNull;

/// Akcje nagłówka pokoju: dostępne panele z miejscem w nagłówku, po kolei.
List<RoomPanel> headerRoomPanels(List<RoomPanel> panels, RoomRules rules) => [
  for (final panel in panels)
    if (panel.order != null && panel.availableIn(rules)) panel,
]..sort((a, b) => a.order!.compareTo(b.order!));
