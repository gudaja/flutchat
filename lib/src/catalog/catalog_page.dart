import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/catalog/catalog_cubit.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/text/date_texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_ui/rc_ui.dart';

/// Katalog (`/katalog`, SRCH-03, `DirectoryPage` oryginału): zakładki kanałów,
/// użytkowników i zespołów, wyszukiwanie, sortowanie nagłówkiem kolumny i doczytywanie
/// przy końcu listy. Kanał otwiera pokój (bez członkostwa: podgląd z „Dołącz”), osoba
/// rozmowę bezpośrednią. Dodatkowa zakładka „Moje zespoły” (TEAM-06, `teams.list`): web
/// 9.1.2 nie ma osobnego widoku zespołów użytkownika (tylko grupę „Zespoły” na liście
/// pokoi i zakładkę zespołów w katalogu, z publicznymi zespołami serwera).
class CatalogPage extends StatelessWidget {
  const CatalogPage({this.toLocal = deviceLocalTime, super.key});

  final LocalTime toLocal;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    if (account == null) return const SizedBox.shrink();
    return BlocProvider(
      key: ValueKey(account),
      create: (_) => CatalogCubit(
        rest: account.api,
        permissions: account.permissions,
        userRoles: account.session.me.roles,
        teams: account.teams,
        // Domyślna zakładka z ustawień zapamiętanych przy otwarciu konta.
        settings: switch (account.data) {
          final SyncedAccount data => data.settings,
          _ => null,
        },
      ),
      child: _CatalogView(account: account, toLocal: toLocal),
    );
  }
}

class _CatalogView extends StatefulWidget {
  const _CatalogView({required this.account, required this.toLocal});

  final Account account;
  final LocalTime toLocal;

  @override
  State<_CatalogView> createState() => _CatalogViewState();
}

class _CatalogViewState extends State<_CatalogView> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setType(DirectoryType type) {
    _search.clear();
    final cubit = context.read<CatalogCubit>()..setType(type);
    if (cubit.state.text.isNotEmpty) cubit.setText('');
  }

  void _showMyTeams() {
    _search.clear();
    final cubit = context.read<CatalogCubit>()..showMyTeams();
    if (cubit.state.text.isNotEmpty) cubit.setText('');
  }

  Future<void> _open(DirectoryEntry entry) async {
    switch (entry) {
      case DirectoryRoom(:final id):
        context.go(Routes.room(id));
      case DirectoryUser(:final username):
        try {
          final rid = await widget.account.data.rooms.openDirectMessage([
            username,
          ]);
          if (mounted) context.go(Routes.room(rid));
        } on RcException catch (error) {
          if (mounted) showActionFailure(context, error);
        }
    }
  }

  bool _onScroll(ScrollNotification notification) {
    final cubit = context.read<CatalogCubit>();
    final state = cubit.state;
    // Następna strona, gdy do końca listy zostało mniej niż jeden ekran.
    if (notification.metrics.extentAfter <
            notification.metrics.viewportDimension &&
        state.hasMore &&
        !state.loading &&
        !state.loadingMore &&
        state.failure == null) {
      unawaited(cubit.loadMore());
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final state = context.watch<CatalogCubit>().state;
    final cubit = context.read<CatalogCubit>();
    return ColoredBox(
      color: c.surfaceRoom,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Na wąskim oknie tylko kolumna nazwy, reszta pod nią.
          final compact = constraints.maxWidth < m.sidebarWidth * 2;
          final columns = _columns(state, compact: compact);
          final padding = EdgeInsets.symmetric(
            horizontal: m.roomHeaderPaddingH,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                constraints: BoxConstraints(minHeight: m.roomHeaderHeight),
                padding: padding,
                alignment: AlignmentDirectional.centerStart,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: c.strokeExtraLight,
                      width: m.borderDefault,
                    ),
                  ),
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.catalogTitle,
                    style: t.h4.copyWith(color: c.fontTitlesLabels),
                  ),
                ),
              ),
              Padding(
                padding: padding.copyWith(top: m.spacing(16)),
                child: _Tabs(
                  selected: state.type,
                  myTeams: state.myTeams,
                  onSelect: _setType,
                  onMyTeams: cubit.canListMyTeams ? _showMyTeams : null,
                ),
              ),
              Padding(
                padding: padding.copyWith(
                  top: m.spacing(16),
                  bottom: m.spacing(8),
                ),
                child: RcSearchField(
                  controller: _search,
                  placeholder: l10n.catalogSearchHint,
                  label: l10n.catalogSearchHint,
                  clearLabel: l10n.catalogSearchClear,
                  onChanged: cubit.setText,
                ),
              ),
              Padding(
                padding: padding,
                child: _HeaderRow(
                  columns: columns,
                  sort: state.sort,
                  onSort: cubit.toggleSort,
                ),
              ),
              Expanded(child: _results(context, state, columns, padding)),
            ],
          );
        },
      ),
    );
  }

  Widget _results(
    BuildContext context,
    CatalogState state,
    List<_Column> columns,
    EdgeInsets padding,
  ) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    if (state.loading && state.entries.isEmpty) {
      return Center(child: RcLoadingIndicator(label: context.l10n.loading));
    }
    final failure = state.failure;
    if (state.entries.isEmpty) {
      return Center(
        child: Padding(
          padding: padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                failure != null
                    ? failureMessage(l10n, failure)
                    : state.myTeams && state.text.trim().isEmpty
                    ? l10n.catalogMyTeamsEmpty
                    : l10n.catalogEmpty,
                textAlign: TextAlign.center,
                style: t.p2.copyWith(color: c.fontSecondaryInfo),
              ),
              if (failure != null) ...[
                SizedBox(height: m.spacing(16)),
                RcButton(
                  variant: RcButtonVariant.secondary,
                  size: RcButtonSize.medium,
                  onPressed: context.read<CatalogCubit>().retry,
                  child: Text(l10n.retry),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final footer = state.loadingMore || failure != null;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ListView.builder(
        padding: padding.copyWith(bottom: m.spacing(16)),
        itemCount: state.entries.length + (footer ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == state.entries.length) {
            return Padding(
              padding: EdgeInsets.all(m.spacing(16)),
              child: Center(
                child: failure == null
                    ? RcLoadingIndicator(label: context.l10n.loading)
                    : RcButton(
                        variant: RcButtonVariant.secondary,
                        size: RcButtonSize.medium,
                        onPressed: context.read<CatalogCubit>().retry,
                        child: Text(l10n.retry),
                      ),
              ),
            );
          }
          final entry = state.entries[index];
          return _EntryRow(
            entry: entry,
            columns: columns,
            account: widget.account,
            toLocal: widget.toLocal,
            onOpen: () => unawaited(_open(entry)),
          );
        },
      ),
    );
  }

  List<_Column> _columns(CatalogState state, {required bool compact}) {
    const _Column name = (_ColumnKind.name, DirectorySortField.name);
    if (compact) return [name];
    final sortable = state.sortFields;
    _Column column(_ColumnKind kind, [DirectorySortField? field]) =>
        (kind, sortable.contains(field) ? field : null);
    return switch (state.type) {
      DirectoryType.channels => [
        name,
        column(_ColumnKind.members, DirectorySortField.usersCount),
        column(_ColumnKind.created, DirectorySortField.createdAt),
        column(_ColumnKind.lastMessage, DirectorySortField.lastMessage),
        column(_ColumnKind.belongsTo),
      ],
      DirectoryType.teams => [
        name,
        column(_ColumnKind.channels),
        column(_ColumnKind.members, DirectorySortField.usersCount),
        column(_ColumnKind.created, DirectorySortField.createdAt),
      ],
      DirectoryType.users => [
        name,
        column(_ColumnKind.username, DirectorySortField.username),
        if (state.canSeeEmails)
          column(_ColumnKind.email, DirectorySortField.email),
        column(_ColumnKind.joined, DirectorySortField.createdAt),
      ],
    };
  }
}

enum _ColumnKind {
  name,
  members,
  channels,
  created,
  lastMessage,
  belongsTo,
  username,
  email,
  joined;

  String label(AppLocalizations l10n) => switch (this) {
    name => l10n.catalogColName,
    members => l10n.catalogColMembers,
    channels => l10n.catalogColChannels,
    created => l10n.catalogColCreated,
    lastMessage => l10n.catalogColLastMessage,
    belongsTo => l10n.catalogColBelongsTo,
    username => l10n.catalogColUsername,
    email => l10n.catalogColEmail,
    joined => l10n.catalogColJoined,
  };

  /// Nazwa jest szersza od pozostałych kolumn.
  int get flex => this == name ? 3 : 1;
}

/// Kolumna tabeli i pole sortowania; null, gdy serwer nie sortuje po niej.
typedef _Column = (_ColumnKind kind, DirectorySortField? sort);

/// Zakładki rodzaju katalogu (`Tabs` oryginału): podkreślona wybrana. Ostatnia, „Moje
/// zespoły”, tylko gdy jest [onMyTeams].
class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.selected,
    required this.myTeams,
    required this.onSelect,
    this.onMyTeams,
  });

  final DirectoryType selected;
  final bool myTeams;
  final ValueChanged<DirectoryType> onSelect;
  final VoidCallback? onMyTeams;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: c.strokeExtraLight, width: m.borderDefault),
        ),
      ),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Wrap(
          children: [
            for (final type in DirectoryType.values)
              _Tab(
                label: _typeLabel(l10n, type),
                active: !myTeams && type == selected,
                onTap: () => onSelect(type),
              ),
            if (onMyTeams case final onMyTeams?)
              _Tab(
                label: l10n.catalogMyTeams,
                active: myTeams,
                onTap: onMyTeams,
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return RcTapTarget(
      onTap: onTap,
      selected: active,
      semanticLabel: label,
      excludeVisualSemantics: true,
      builder: (context, state) => Container(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: m.spacing(12),
          vertical: m.spacing(8),
        ),
        decoration: BoxDecoration(
          color: state.hovered || state.focused ? c.surfaceHover : null,
          border: Border(
            bottom: BorderSide(
              color: active ? c.strokeHighlight : Colors.transparent,
              width: m.borderLarge,
            ),
          ),
        ),
        child: Text(
          label,
          style: t.p2m.copyWith(
            color: active ? c.fontTitlesLabels : c.fontHint,
          ),
        ),
      ),
    );
  }
}

String _typeLabel(AppLocalizations l10n, DirectoryType type) => switch (type) {
  DirectoryType.channels => l10n.catalogChannels,
  DirectoryType.users => l10n.catalogUsers,
  DirectoryType.teams => l10n.catalogTeams,
};

/// Nagłówek tabeli; kolumnę z sortowaniem przełącza się kliknięciem albo klawiszem.
class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.columns,
    required this.sort,
    required this.onSort,
  });

  final List<_Column> columns;
  final DirectorySort sort;
  final ValueChanged<DirectorySortField> onSort;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: c.strokeExtraLight, width: m.borderDefault),
        ),
      ),
      child: Row(
        children: [
          for (final (kind, field) in columns)
            Expanded(
              flex: kind.flex,
              child: field == null
                  ? Padding(
                      padding: EdgeInsets.all(m.spacing(8)),
                      child: Text(
                        kind.label(l10n),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.p2b.copyWith(color: c.fontHint),
                      ),
                    )
                  : RcTapTarget(
                      onTap: () => onSort(field),
                      semanticLabel: sort.field == field
                          ? l10n.catalogSorted(
                              kind.label(l10n),
                              sort.ascending
                                  ? l10n.catalogAscending
                                  : l10n.catalogDescending,
                            )
                          : l10n.catalogSortBy(kind.label(l10n)),
                      excludeVisualSemantics: true,
                      builder: (context, state) => Container(
                        padding: EdgeInsets.all(m.spacing(8)),
                        color: state.hovered || state.focused
                            ? c.surfaceHover
                            : null,
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                kind.label(l10n),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.p2b.copyWith(
                                  color: sort.field == field
                                      ? c.fontTitlesLabels
                                      : c.fontHint,
                                ),
                              ),
                            ),
                            if (sort.field == field) ...[
                              SizedBox(width: m.spacing(4)),
                              Icon(
                                sort.ascending
                                    ? RcIcons.chevronUp
                                    : RcIcons.chevronDown,
                                size: m.iconSizeSmall,
                                color: c.fontTitlesLabels,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.columns,
    required this.account,
    required this.toLocal,
    required this.onOpen,
  });

  final DirectoryEntry entry;
  final List<_Column> columns;
  final Account account;
  final LocalTime toLocal;
  final VoidCallback onOpen;

  String _date(AppLocalizations l10n, DateTime? at) =>
      at == null ? '' : messageDateText(l10n, CalendarDay.of(toLocal(at)));

  String _cell(AppLocalizations l10n, _ColumnKind kind) => switch ((
    entry,
    kind,
  )) {
    (DirectoryRoom(:final usersCount), _ColumnKind.members) => '$usersCount',
    (DirectoryRoom(:final roomsCount), _ColumnKind.channels) =>
      '${roomsCount ?? 0}',
    (DirectoryRoom(:final createdAt), _ColumnKind.created) => _date(
      l10n,
      createdAt,
    ),
    (DirectoryRoom(:final lastMessageAt), _ColumnKind.lastMessage) => _date(
      l10n,
      lastMessageAt,
    ),
    (DirectoryRoom(:final belongsTo), _ColumnKind.belongsTo) => belongsTo ?? '',
    (DirectoryUser(:final username), _ColumnKind.username) => username,
    (DirectoryUser(:final emails), _ColumnKind.email) =>
      emails.firstOrNull ?? '',
    (DirectoryUser(:final createdAt), _ColumnKind.joined) => _date(
      l10n,
      createdAt,
    ),
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final (title, subtitle, avatar) = switch (entry) {
      final DirectoryRoom room => (
        room.title,
        room.topic,
        RcAvatar(
          name: room.name ?? room.title,
          size: m.memberAvatar,
          kind: RcAvatarKind.room,
          image: account.media.roomAvatar(
            room.id,
            size: m.memberAvatar,
            devicePixelRatio: dpr,
            etag: room.avatarETag,
          ),
        ),
      ),
      final DirectoryUser user => (
        user.name ?? user.username,
        user.name == null ? null : '@${user.username}',
        RcAvatar(
          name: user.username,
          size: m.memberAvatar,
          image: account.media.userAvatar(
            user.username,
            size: m.memberAvatar,
            devicePixelRatio: dpr,
            etag: user.avatarETag,
          ),
        ),
      ),
    };
    final icon = switch (entry) {
      DirectoryRoom(:final teamMain, :final type) when teamMain =>
        type == RoomType.privateGroup ? RcIcons.teamLock : RcIcons.team,
      DirectoryRoom(:final type) =>
        type == RoomType.privateGroup ? RcIcons.hashtagLock : RcIcons.hashtag,
      DirectoryUser() => null,
    };
    final details = [
      for (final (kind, _) in columns.skip(1))
        if (_cell(l10n, kind) case final text when text.isNotEmpty) text,
    ];
    return RcTapTarget(
      onTap: onOpen,
      semanticLabel: [title, ?subtitle, ...details].join(', '),
      excludeVisualSemantics: true,
      builder: (context, state) => Container(
        constraints: BoxConstraints(minHeight: m.roomRowExtended),
        color: state.hovered || state.focused ? c.surfaceHover : null,
        child: Row(
          children: [
            Expanded(
              flex: _ColumnKind.name.flex,
              child: Padding(
                padding: EdgeInsets.all(m.spacing(8)),
                child: Row(
                  children: [
                    avatar,
                    SizedBox(width: m.spacing(8)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (icon != null) ...[
                                Icon(
                                  icon,
                                  size: m.iconSizeSmall,
                                  color: c.fontHint,
                                ),
                                SizedBox(width: m.spacing(4)),
                              ],
                              Flexible(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.p2m.copyWith(
                                    color: c.fontTitlesLabels,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (subtitle != null && subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.c1.copyWith(color: c.fontHint),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final (kind, _) in columns.skip(1))
              Expanded(
                flex: kind.flex,
                child: Padding(
                  padding: EdgeInsets.all(m.spacing(8)),
                  child: Text(
                    _cell(l10n, kind),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.p2.copyWith(color: c.fontSecondaryInfo),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
