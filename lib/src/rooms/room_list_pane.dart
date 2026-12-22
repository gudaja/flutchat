import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app/widgets.dart';
import 'package:flutchat/src/rooms/room_list_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/settings_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Lista pokoi z wyszukiwaniem, sekcją nieprzeczytanych i menu konta.
class RoomListPane extends StatefulWidget {
  const RoomListPane({required this.selectedRid, super.key});

  final String? selectedRid;

  @override
  State<RoomListPane> createState() => _RoomListPaneState();
}

class _RoomListPaneState extends State<RoomListPane> {
  late final _query = TextEditingController(
    text: context.read<RoomListCubit>().state.query,
  );
  final _searchFocus = FocusNode();

  @override
  void dispose() {
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _confirmLogout() async {
    final l10n = context.l10n;
    final session = context.read<SessionCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.logoutConfirmTitle),
        content: Text(l10n.logoutConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.logout),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await session.logOut();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final metrics = RcMetrics.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _searchFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _searchFocus.requestFocus,
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.roomsTitle),
          actions: [
            IconButton(
              tooltip: l10n.settingsTitle,
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => showSettingsDialog(context),
            ),
            IconButton(
              tooltip: l10n.logout,
              icon: const Icon(Icons.logout),
              onPressed: _confirmLogout,
            ),
          ],
        ),
        body: Column(
          children: [
            const SessionNotices(),
            Padding(
              padding: EdgeInsets.fromLTRB(
                metrics.spacing(12),
                metrics.spacing(8),
                metrics.spacing(12),
                metrics.spacing(4),
              ),
              child: TextField(
                controller: _query,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l10n.roomsSearch,
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: context.read<RoomListCubit>().search,
              ),
            ),
            Expanded(child: _RoomList(selectedRid: widget.selectedRid)),
          ],
        ),
      ),
    );
  }
}

class _RoomList extends StatelessWidget {
  const _RoomList({required this.selectedRid});

  final String? selectedRid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<RoomListCubit>().state;
    switch (state.status) {
      case RoomListStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case RoomListStatus.failed:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ErrorText(l10n.roomsLoadFailed),
              TextButton(
                onPressed: context.read<RoomListCubit>().retry,
                child: Text(l10n.retry),
              ),
            ],
          ),
        );
      case RoomListStatus.ready:
        break;
    }
    if (state.rooms.isEmpty) return Center(child: Text(l10n.roomsEmpty));
    final unread = state.unread;
    final others = state.others;
    if (unread.isEmpty && others.isEmpty) {
      return Center(child: Text(l10n.roomsNoMatches(state.query.trim())));
    }
    final rows = <Widget>[
      if (unread.isNotEmpty) ...[
        _SectionHeader(l10n.roomsSectionUnread),
        for (final entry in unread) _tile(state, entry),
        if (others.isNotEmpty) _SectionHeader(l10n.roomsSectionOther),
      ],
      for (final entry in others) _tile(state, entry),
    ];
    return ListView(children: rows);
  }

  Widget _tile(RoomListState state, RoomEntry entry) => _RoomTile(
    key: ValueKey(entry.rid),
    entry: entry,
    title: state.titleOf(entry),
    selected: entry.rid == selectedRid,
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = RcMetrics.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          metrics.spacing(16),
          metrics.spacing(12),
          metrics.spacing(16),
          metrics.spacing(4),
        ),
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({
    required this.entry,
    required this.title,
    required this.selected,
    super.key,
  });

  final RoomEntry entry;
  final String title;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final subscription = entry.subscription;
    final unread = entry.hasUnread;
    final mention = entry.hasMention;
    final count = subscription.unread;
    final status = [
      if (mention) l10n.roomMention,
      if (unread && count > 0) l10n.roomUnread(count),
      if (unread && count == 0) l10n.roomNewMessages,
    ].join(', ');
    return ListTile(
      selected: selected,
      leading: Icon(_icon(entry.type)),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: unread || mention
            ? const TextStyle(fontWeight: FontWeight.bold)
            : null,
      ),
      subtitle: status.isEmpty ? null : Text(status, maxLines: 1),
      trailing: mention || count > 0
          ? ExcludeSemantics(
              child: Badge(
                label: Text(mention ? '@' : '$count'),
                backgroundColor: mention ? scheme.error : scheme.primary,
                textColor: mention ? scheme.onError : scheme.onPrimary,
              ),
            )
          : null,
      onTap: () => context.go(Routes.room(entry.rid)),
    );
  }

  static IconData _icon(RoomType type) => switch (type) {
    RoomType.channel => Icons.tag,
    RoomType.privateGroup => Icons.lock_outline,
    RoomType.direct => Icons.alternate_email,
    RoomType.omnichannel => Icons.support_agent,
    RoomType.unknown => Icons.forum_outlined,
  };
}
