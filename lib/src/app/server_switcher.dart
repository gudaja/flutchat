import 'dart:async';

import 'package:flutchat/src/app/account_services.dart';
import 'package:flutchat/src/app/account_switcher.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/logout_risks.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Skrót klawiszowy konta numer [number] (1…9): Ctrl na Linuksie i Windows, ⌘ na Apple.
String accountShortcutLabel(int number) => _apple ? '⌘$number' : 'Ctrl+$number';

bool get _apple => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.iOS => true,
  _ => false,
};

const _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

/// Skróty Ctrl+1…9 (⌘1…9): przejście na konto o tym numerze na liście. Pusta mapa przy
/// jednym koncie.
Map<ShortcutActivator, VoidCallback> accountShortcuts(
  SessionState state,
  AccountSwitcher switcher,
) {
  if (!state.multiple) return const {};
  return {
    for (final (i, entry) in state.accounts.take(_digits.length).indexed)
      SingleActivator(_digits[i], control: !_apple, meta: _apple): () =>
          switcher.switchTo(entry.key),
  };
}

/// Konto na liście kont: dane do paska i listy.
@immutable
final class _AccountView {
  const _AccountView(
    this.entry,
    this.summary,
    this.image, {
    required this.muted,
    this.mark,
  });

  final AccountEntry entry;
  final AccountSummary summary;
  final ImageProvider? image;
  final bool muted;
  final String? mark;

  String get detail =>
      '${entry.account?.me.value.username ?? entry.session.me.username}'
      ' · ${entry.session.baseUrl.authority}';

  RcServerAttention get attention => switch (entry.status) {
    AccountEntryStatus.rejected => RcServerAttention.expired,
    _ when summary.offline => RcServerAttention.offline,
    _ => RcServerAttention.none,
  };

  RcServerBarItem get item => RcServerBarItem(
    id: entry.key,
    name: summary.name,
    mark: mark,
    wholeMark: isWholeServerMark(mark),
    detail: detail,
    image: image,
    mentions: summary.unread.count,
    unread: summary.unread.alert,
    muted: muted,
    attention: attention,
    enabled: entry.status != AccountEntryStatus.opening,
  );
}

List<_AccountView> _views(BuildContext context) {
  final accounts = context.select<SessionCubit, List<AccountEntry>>(
    (cubit) => cubit.state.accounts,
  );
  final overview = AccountsOverviewScope.maybeOf(context);
  final muted = context.select<SettingsCubit, Set<String>>(
    (cubit) => cubit.state.mutedAccounts,
  );
  final summaries = [
    for (final entry in accounts)
      overview?[entry.key] ??
          AccountSummary(
            name:
                overview?.nameOf(entry, accounts) ?? entry.session.baseUrl.host,
          ),
  ];
  final marks = serverMarks([
    for (final (i, entry) in accounts.indexed)
      (
        name: summaries[i].name,
        baseUrl: entry.session.baseUrl,
        username: entry.session.me.username,
      ),
  ]);
  return [
    for (final (i, entry) in accounts.indexed)
      () {
        final summary = summaries[i];
        final logo = summary.logo;
        final account = entry.account;
        return _AccountView(
          entry,
          summary,
          logo == null || account == null
              ? null
              : account.media.attachmentImage(logo),
          muted: muted.contains(entry.key),
          mark: marks[i],
        );
      }(),
  ];
}

/// Ogólne części adresów serwerów czatu, które nie odróżniają serwerów.
const _genericHostLabels = {
  'chat',
  'czat',
  'www',
  'rc',
  'rocket',
  'rocketchat',
};

/// Znak kafla konta na pasku, gdy sama nazwa serwera go nie odróżnia (null: wystarczy nazwa).
///
/// Wiele serwerów ma domyślną nazwę „Rocket.Chat”. Przy powtórzonej nazwie znak pochodzi z
/// adresu (`chat.firma.pl` → `firma`, adres IP → cały port, który kafel pokazuje w całości,
/// [isWholeServerMark]), a dla kont na tym samym serwerze z nazwy użytkownika.
@visibleForTesting
List<String?> serverMarks(
  List<({String name, Uri baseUrl, String username})> accounts,
) {
  String fromHost(Uri url) {
    final host = url.host;
    final numeric = RegExp(r'^[\d.]+$|:').hasMatch(host) || host == 'localhost';
    if (numeric) return url.hasPort ? '${url.port}' : host;
    final labels = host.split('.');
    final named = labels.length > 1
        ? labels.sublist(0, labels.length - 1)
        : labels;
    return named.firstWhere(
      (label) => !_genericHostLabels.contains(label.toLowerCase()),
      orElse: () => named.first,
    );
  }

  final marks = [
    for (final account in accounts)
      () {
        final same = accounts.where((other) => other.name == account.name);
        if (same.length < 2) return null;
        final sameServer = same.where((o) => o.baseUrl == account.baseUrl);
        return sameServer.length > 1
            ? account.username
            : fromHost(account.baseUrl);
      }(),
  ];
  // Kafel pokazuje pierwszą literę znaku. Znaki o tej samej pierwszej literze (porty 3000
  // i 3100, użytkownicy „jan.kowalski” i „jan.nowak”) tracą wspólny początek, a gdy po tym
  // nadal część zaczyna się tak samo (3207, 3100 i 3200 → „207” i „200”), skracanie się powtarza.
  final shortened = {
    for (final mark in marks.nonNulls)
      if (!isWholeServerMark(mark)) mark: mark,
  };
  for (var changed = true; changed;) {
    changed = false;
    final groups = <String, List<String>>{};
    for (final MapEntry(key: mark, value: short) in shortened.entries) {
      if (short.isEmpty) continue;
      (groups[short[0].toLowerCase()] ??= []).add(mark);
    }
    for (final group in groups.values) {
      if (group.length < 2) continue;
      final shorts = [for (final mark in group) shortened[mark]!];
      final first = shorts.first.toLowerCase();
      var common = 0;
      while (shorts.every(
        (short) =>
            short.length > common + 1 &&
            short[common].toLowerCase() == first[common],
      )) {
        common++;
      }
      if (common == 0) continue;
      changed = true;
      for (final mark in group) {
        shortened[mark] = shortened[mark]!.substring(common);
      }
    }
  }
  return [for (final mark in marks) shortened[mark] ?? mark];
}

/// Znak, który kafel pokazuje w całości: port serwera pod adresem IP albo `localhost`
/// (pierwsza cyfra portu niczego nie mówi, a po zdjęciu wspólnego początku zostawały same
/// „0” i „1”).
bool isWholeServerMark(String? mark) =>
    mark != null && RegExp(r'^\d{1,5}$').hasMatch(mark);

RcServerBarLabels _labels(BuildContext context) {
  final l10n = context.l10n;
  return RcServerBarLabels(
    add: l10n.accountsAdd,
    mentions: l10n.accountsMentions,
    unread: l10n.accountsUnread,
    muted: l10n.accountsMuted,
    offline: l10n.accountsOffline,
    expired: l10n.accountsExpired,
    shortcut: accountShortcutLabel,
  );
}

/// Pasek serwerów (komputer i szerokie okno w przeglądarce), od drugiego konta.
class ServerSwitcherBar extends StatelessWidget {
  const ServerSwitcherBar({super.key});

  @override
  Widget build(BuildContext context) {
    final views = _views(context);
    final active = context.select<SessionCubit, String?>(
      (cubit) => cubit.state.activeKey,
    );
    // Pasek stanu i wycięcie nad paskiem i obok niego: tło paska pod nimi, kafle poza nimi.
    return RcNavScope(
      child: Builder(
        builder: (context) => ColoredBox(
          color: RcNavTheme.of(context).surfaceDefault,
          child: SafeArea(right: false, child: _bar(context, views, active)),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, List<_AccountView> views, String? active) {
    final switcher = context.read<AccountSwitcher>();
    final session = context.read<SessionCubit>();
    return RcServerBar(
      items: [for (final view in views) view.item],
      selectedId: active,
      labels: _labels(context),
      onSelect: switcher.switchTo,
      onAdd: switcher.startAdding,
      onReorder: (from, to) {
        final keys = [for (final view in views) view.entry.key];
        keys.insert(to, keys.removeAt(from));
        session.reorder(keys);
      },
      onMenu: (key, anchor) => unawaited(showAccountMenu(anchor, key)),
    );
  }
}

/// Wąskie okno i telefon: nazwa bieżącego serwera nad listą pokoi; dotknięcie rozwija pod
/// nią listę kont (jak przełącznik serwerów w aplikacji mobilnej).
class ServerSwitcherHeader extends StatefulWidget {
  const ServerSwitcherHeader({super.key});

  @override
  State<ServerSwitcherHeader> createState() => _ServerSwitcherHeaderState();
}

class _ServerSwitcherHeaderState extends State<ServerSwitcherHeader> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final nav = RcNavTheme.of(context);
    final switcher = context.read<AccountSwitcher>();
    final views = _views(context);
    final active = context.select<SessionCubit, String?>(
      (cubit) => cubit.state.activeKey,
    );
    final current = views.where((v) => v.entry.key == active).firstOrNull;
    // Górny pasek pod nagłówkiem nie bierze odstępu na pasek stanu, więc bierze go nagłówek.
    if (current == null) {
      return const SafeArea(bottom: false, child: SizedBox());
    }
    // Nieprzeczytane w pozostałych kontach (bez wyciszonych): widać je bez rozwijania.
    final others = views
        .where((v) => v.entry.key != active && !v.muted)
        .fold(UnreadSummary.none, (sum, v) => sum + v.summary.unread);
    final avatar = m.roomAvatarMedium;
    Widget row(_AccountView view, {required bool selected}) => _AccountRow(
      view: view,
      selected: selected,
      avatar: avatar,
      onTap: view.entry.status == AccountEntryStatus.opening
          ? null
          : () {
              setState(() => _open = false);
              switcher.switchTo(view.entry.key);
            },
    );
    return RcNavScope(
      child: ColoredBox(
        color: nav.surfaceDefault,
        // Nad górnym paskiem listy: odstęp na pasek stanu i wycięcie jest tutaj.
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RcTapTarget(
                onTap: () => setState(() => _open = !_open),
                semanticLabel: l10n.accountsSwitch(current.summary.name),
                excludeVisualSemantics: true,
                builder: (context, state) => Container(
                  color: state.hovered || state.focused
                      ? nav.surfaceHover
                      : null,
                  padding: EdgeInsets.symmetric(
                    horizontal: m.spacing(16),
                    vertical: m.spacing(8),
                  ),
                  child: Row(
                    spacing: m.spacing(8),
                    children: [
                      RcAvatar(
                        name: current.summary.name,
                        size: avatar,
                        kind: RcAvatarKind.group,
                        image: current.image,
                      ),
                      Expanded(
                        child: Text(
                          current.summary.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.p2b.copyWith(color: nav.fontActive),
                        ),
                      ),
                      if (!others.isEmpty && !_open && others.count > 0)
                        RcBadge(
                          label: others.label,
                          variant: RcBadgeVariant.danger,
                        )
                      else if (!others.isEmpty && !_open)
                        const RcBadge.small(variant: RcBadgeVariant.primary),
                      Icon(
                        _open ? RcIcons.chevronUp : RcIcons.chevronDown,
                        size: m.iconSize,
                        color: nav.fontDefault,
                      ),
                    ],
                  ),
                ),
              ),
              if (_open) ...[
                for (final view in views)
                  row(view, selected: view.entry.key == active),
                RcTapTarget(
                  onTap: () {
                    setState(() => _open = false);
                    switcher.startAdding();
                  },
                  semanticLabel: l10n.accountsAdd,
                  excludeVisualSemantics: true,
                  builder: (context, state) => Container(
                    color: state.hovered || state.focused
                        ? nav.surfaceHover
                        : null,
                    padding: EdgeInsets.symmetric(
                      horizontal: m.spacing(16),
                      vertical: m.spacing(8),
                    ),
                    child: Row(
                      spacing: m.spacing(8),
                      children: [
                        SizedBox.square(
                          dimension: avatar,
                          child: Icon(
                            RcIcons.plus,
                            size: m.iconSize,
                            color: nav.fontDefault,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            l10n.accountsAdd,
                            style: t.p2.copyWith(color: nav.fontDefault),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.view,
    required this.selected,
    required this.avatar,
    required this.onTap,
  });

  final _AccountView view;
  final bool selected;
  final double avatar;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final nav = RcNavTheme.of(context);
    final unread = view.summary.unread;
    final attention = switch (view.attention) {
      RcServerAttention.expired => l10n.accountsExpired,
      RcServerAttention.offline => l10n.accountsOffline,
      RcServerAttention.none =>
        view.entry.status == AccountEntryStatus.opening
            ? l10n.accountsOpening
            : null,
    };
    final semantics = [
      view.summary.name,
      view.detail,
      if (unread.count > 0)
        l10n.accountsMentions(unread.count)
      else if (unread.alert)
        l10n.accountsUnread,
      if (view.muted) l10n.accountsMuted,
      ?attention,
    ].join(', ');
    return Row(
      children: [
        Expanded(
          child: RcTapTarget(
            onTap: onTap,
            onLongPress: () =>
                unawaited(showAccountMenu(context, view.entry.key)),
            selected: selected,
            semanticLabel: semantics,
            excludeVisualSemantics: true,
            builder: (context, state) => Container(
              color: selected
                  ? nav.surfaceSelected
                  : state.hovered || state.focused
                  ? nav.surfaceHover
                  : null,
              padding: EdgeInsets.symmetric(
                horizontal: m.spacing(16),
                vertical: m.spacing(8),
              ),
              child: Row(
                spacing: m.spacing(8),
                children: [
                  RcAvatar(
                    name: view.summary.name,
                    size: avatar,
                    kind: RcAvatarKind.group,
                    image: view.image,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          view.summary.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.p2m.copyWith(color: nav.fontActive),
                        ),
                        Text(
                          attention == null
                              ? view.detail
                              : '${view.detail} · $attention',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.c1.copyWith(color: nav.fontDefault),
                        ),
                      ],
                    ),
                  ),
                  if (view.muted)
                    Icon(
                      RcIcons.bellOff,
                      size: m.iconSizeSmall,
                      color: nav.fontDefault,
                    ),
                  if (unread.count > 0)
                    RcBadge(label: unread.label, variant: RcBadgeVariant.danger)
                  else if (unread.alert)
                    const RcBadge.small(variant: RcBadgeVariant.primary),
                ],
              ),
            ),
          ),
        ),
        Builder(
          builder: (anchor) => RcIconButton(
            icon: RcIcons.kebab,
            semanticLabel: l10n.accountsMenuTitle(view.summary.name),
            onPressed: () => unawaited(showAccountMenu(anchor, view.entry.key)),
          ),
        ),
        SizedBox(width: m.spacing(8)),
      ],
    );
  }
}

sealed class _MenuChoice {
  const _MenuChoice();
}

final class _Mute extends _MenuChoice {
  const _Mute({required this.muted});
  final bool muted;
}

final class _Move extends _MenuChoice {
  const _Move(this.step);
  final int step;
}

final class _Theme extends _MenuChoice {
  const _Theme(this.mode);
  final AppThemeMode? mode;
}

final class _Logout extends _MenuChoice {
  const _Logout();
}

/// Menu konta [accountKey]: wyciszenie, motyw serwera (THM-04), kolejność i wylogowanie.
Future<void> showAccountMenu(BuildContext anchor, String accountKey) async {
  final session = anchor.read<SessionCubit>();
  final settings = anchor.read<SettingsCubit>();
  final l10n = anchor.l10n;
  final state = session.state;
  final entry = state.entry(accountKey);
  if (entry == null) return;
  final index = state.accounts.indexOf(entry);
  final muted = settings.state.mutedAccounts.contains(accountKey);
  final theme =
      settings.state.serverThemes[serverThemeKey(entry.session.baseUrl)];
  final name =
      AccountsOverviewScope.maybeOf(anchor)?[accountKey]?.name ??
      entry.session.baseUrl.host;
  final box = anchor.findRenderObject() as RenderBox?;
  final rect = box == null || !box.hasSize
      ? null
      : box.localToGlobal(Offset.zero) & box.size;
  final themes = {
    AppThemeMode.system: l10n.themeSystem,
    AppThemeMode.light: l10n.themeLight,
    AppThemeMode.dark: l10n.themeDark,
    AppThemeMode.highContrast: l10n.themeHighContrast,
    AppThemeMode.black: l10n.themeBlack,
  };
  final choice = await showRcMenu<_MenuChoice>(
    context: anchor,
    anchorRect: rect,
    semanticLabel: l10n.accountsMenuTitle(name),
    sections: [
      RcMenuSection(
        title: name,
        items: [
          RcMenuItem(
            value: _Mute(muted: !muted),
            label: muted ? l10n.accountsUnmute : l10n.accountsMute,
            icon: muted ? RcIcons.bell : RcIcons.bellOff,
          ),
          if (index > 0)
            RcMenuItem(
              value: const _Move(-1),
              label: l10n.accountsMoveUp,
              icon: RcIcons.arrowUp,
            ),
          if (index < state.accounts.length - 1)
            RcMenuItem(
              value: const _Move(1),
              label: l10n.accountsMoveDown,
              icon: RcIcons.arrowDown,
            ),
        ],
      ),
      RcMenuSection(
        title: l10n.accountsTheme,
        items: [
          RcMenuItem(
            value: const _Theme(null),
            label: l10n.accountsThemeGlobal,
            selected: theme == null,
          ),
          for (final MapEntry(:key, :value) in themes.entries)
            RcMenuItem(
              value: _Theme(key),
              label: value,
              selected: theme == key,
            ),
        ],
      ),
      RcMenuSection(
        items: [
          RcMenuItem(
            value: const _Logout(),
            label: l10n.accountsLogout,
            icon: RcIcons.signOut,
            danger: true,
          ),
        ],
      ),
    ],
  );
  if (!anchor.mounted) return;
  switch (choice) {
    case _Mute(:final muted):
      await settings.setAccountMuted(accountKey, muted: muted);
    case _Move(:final step):
      final keys = [for (final e in session.state.accounts) e.key];
      final from = keys.indexOf(accountKey);
      final to = (from + step).clamp(0, keys.length - 1);
      keys.insert(to, keys.removeAt(from));
      session.reorder(keys);
    case _Theme(:final mode):
      await settings.setServerTheme(entry.session.baseUrl, mode);
    case _Logout():
      await confirmAccountLogout(anchor, accountKey);
    case null:
      break;
  }
}

/// Okno wylogowania konta [accountKey] z ostrzeżeniami (niezapisane hasło E2E, niewysłane
/// wiadomości i pliki); po potwierdzeniu wylogowuje tylko to konto.
Future<void> confirmAccountLogout(
  BuildContext context,
  String accountKey,
) async {
  final session = context.read<SessionCubit>();
  final entry = session.state.entry(accountKey);
  if (entry == null) return;
  final l10n = context.l10n;
  final account = entry.account;
  final risks = account == null
      ? const LogoutRisks()
      : await logoutRisks(account);
  if (!context.mounted) return;
  final name =
      AccountsOverviewScope.maybeOf(context)?[accountKey]?.name ??
      entry.session.baseUrl.host;
  final confirmed = await showRcModal<bool>(
    context: context,
    builder: (dialog) => RcModal(
      title: l10n.logoutConfirmTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          autofocus: true,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(l10n.cancel),
        ),
        RcButton(
          variant: RcButtonVariant.danger,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(risks.any ? l10n.logoutAnyway : l10n.logout),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: RcMetrics.of(dialog).spacing(16),
        children: [
          Text(
            '$name (${entry.session.me.username})',
            style: RcTypography.of(dialog).p2b,
          ),
          Text(l10n.logoutConfirmBody),
          if (risks.any) LogoutRisksView(risks: risks),
        ],
      ),
    ),
  );
  if (confirmed ?? false) await session.logOutAccount(accountKey);
}
