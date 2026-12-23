import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/uikit/app_actions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Przyciski aplikacji [kind] widoczne w pokoju z [rules] (UIK-04); pusta lista, gdy konto
/// nie obsługuje aplikacji albo okien aplikacji.
List<AppActionButton> roomAppActions(
  Account account,
  RoomRules rules,
  AppActionContext kind, {
  String? messageContext,
}) {
  final apps = account.appActions;
  final entry = rules.entry;
  if (apps == null || entry == null || account.uiKitViews == null) {
    return const [];
  }
  return visibleAppActions(
    apps.state,
    kind,
    // Pokój bez szczegółów z serwera: typ wystarczy do większości warunków.
    room: entry.room ?? Room(id: entry.rid, type: entry.type),
    permissions: rules.permissions,
    userRoles: rules.me.roles,
    roomRoles: entry.subscription.roles,
    messageContext: messageContext,
  );
}

/// Pozycje „Aplikacje” menu konta (`userDropdownAction`); wybór obsługuje
/// [chooseUserAppAction]. Pusta lista, gdy konto nie obsługuje aplikacji.
List<RcMenuItem<Object>> userAppActionItems(
  AppLocalizations l10n,
  Account account,
) {
  final apps = account.appActions;
  if (apps == null || account.uiKitViews == null) return const [];
  final buttons = visibleUserAppActions(
    apps.state,
    permissions: account.permissions.state,
    userRoles: account.session.me.roles,
  );
  if (buttons.isEmpty) return const [];
  return appActionsSection(l10n, account, buttons).items;
}

/// Wybrana pozycja menu konta z [userAppActionItems]: `actionButton` bez pokoju.
void chooseUserAppAction(Account account, Object choice) {
  if (choice is AppActionButton) {
    unawaited(account.uiKitViews?.actionButton(choice));
  }
}

/// Sekcja „Aplikacje” menu z przyciskami [buttons] (wartość pozycji to przycisk).
RcMenuSection<Object> appActionsSection(
  AppLocalizations l10n,
  Account account,
  List<AppActionButton> buttons,
) {
  final state = account.appActions?.state ?? const AppActionsState();
  return RcMenuSection(
    title: l10n.uiKitApps,
    items: [
      for (final button in buttons)
        RcMenuItem(
          value: button,
          label: state.label(button, l10n.localeName),
          icon: RcIcons.cube,
          danger: button.danger,
        ),
    ],
  );
}

/// Przycisk „Aplikacje” pola pisania z przyciskami `messageBoxAction`; bez nich pusta
/// lista (pole wygląda jak bez aplikacji). Aplikacja dostaje tekst z pola.
List<Widget> composerAppActions(
  BuildContext context,
  Account account,
  RoomRules rules, {
  required String rid,
  required String Function() text,
  String? threadId,
}) {
  final apps = roomAppActions(
    account,
    rules,
    AppActionContext.messageBoxAction,
  );
  if (apps.isEmpty) return const [];
  final l10n = context.l10n;
  Future<void> choose(BuildContext button) async {
    final choice = await showRcMenu<Object>(
      context: button,
      semanticLabel: l10n.uiKitApps,
      sections: [appActionsSection(l10n, account, apps)],
    );
    if (choice is! AppActionButton) return;
    await account.uiKitViews?.actionButton(
      choice,
      rid: rid,
      threadId: threadId,
      text: text(),
    );
  }

  return [
    Builder(
      builder: (button) => RcIconButton(
        icon: RcIcons.cube,
        semanticLabel: l10n.uiKitApps,
        onPressed: () => unawaited(choose(button)),
      ),
    ),
  ];
}
