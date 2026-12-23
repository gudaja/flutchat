import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/permissions/live_menu.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/rooms/leave_dialog.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/teams/team_actions.dart';
import 'package:flutchat/src/uikit/app_action_menus.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pozycje menu pokoju na liście.
enum RoomMenuAction { hide, toggleRead, favorite, leave }

/// Pozycje w kolejności oryginału (`useRoomMenuActions`): ukryj (nie omnichannel),
/// przeczytany albo nieprzeczytany, ulubiony (`Favorite_Rooms`), opuść (`leave-c`/`leave-p`,
/// nie rozmowa bezpośrednia).
List<RoomMenuAction> roomMenuActions(RoomAdminRules rules) => [
  if (rules.canHide && rules.entry?.type != RoomType.omnichannel)
    RoomMenuAction.hide,
  if (rules.canMarkRead) RoomMenuAction.toggleRead,
  if (rules.canFavorite) RoomMenuAction.favorite,
  if (rules.canLeave) RoomMenuAction.leave,
];

/// Czy menu proponuje „przeczytany” (`alert || unread || threadUnread` oryginału).
bool roomMenuIsUnread(Subscription s) =>
    s.alert || s.unread > 0 || s.unreadThreads.isNotEmpty;

/// Akcja ukrycia na liście „nie pytaj ponownie” (preferencja `dontAskAgainList`).
const hideRoomDontAskAction = 'hideRoom';

/// Czy użytkownik wyłączył pytanie przed ukryciem pokoju.
bool dontAskBeforeHide(UserPreferences preferences) =>
    switch (preferences.raw['dontAskAgainList']) {
      final List<Object?> list => list.any(
        (item) => item is Map && item['action'] == hideRoomDontAskAction,
      ),
      _ => false,
    };

/// Menu pokoju z listy (`RoomMenu` oryginału) przy [anchor]. [title] to nazwa pokoju
/// z listy, [open] mówi, czy pokój jest teraz otwarty: wtedy „nieprzeczytany”, ukrycie
/// i wyjście najpierw go zamykają przez [closeRoom] (otwarty pokój od razu oznaczyłby się
/// jako przeczytany).
///
/// Pod pozycjami przyciski aplikacji `roomSideBarAction` w sekcji „Aplikacje”, jak w web
/// (NAP-32): warunki przycisku sprawdzane dla tego pokoju, wybór wysyła `actionButton`
/// z jego id.
Future<void> showRoomMenu(
  BuildContext context, {
  required Account account,
  required RoomEntry entry,
  required String title,
  required Rect anchor,
  required bool open,
  required VoidCallback closeRoom,
  required ServerSettings settings,
  PointerDeviceKind? kind,
}) async {
  final l10n = context.l10n;
  final subscription = entry.subscription;
  final unread = roomMenuIsUnread(subscription);
  final favorite = subscription.favorite;
  // Liczone od nowa przy zmianie uprawnień i przycisków aplikacji, także w otwartym menu:
  // uprawnienia i przyciski pobierają się przy pierwszym użyciu konta, więc pierwsze menu
  // po zalogowaniu dostaje je chwilę po otwarciu.
  List<RcMenuSection<Object>> build() {
    final permissions = account.permissions.state;
    final actions = roomMenuActions(
      RoomAdminRules(
        me: account.session.me,
        entry: entry,
        permissions: permissions,
        settings: RoomAdminSettings.from(settings),
      ),
    );
    final apps = roomAppActions(
      account,
      RoomRules(me: account.session.me, entry: entry, permissions: permissions),
      AppActionContext.roomSideBarAction,
    );
    return [
      if (actions.isNotEmpty)
        RcMenuSection(
          items: [
            for (final action in actions)
              switch (action) {
                RoomMenuAction.hide => RcMenuItem(
                  value: action,
                  label: l10n.roomMenuHide,
                  icon: RcIcons.eyeOff,
                ),
                RoomMenuAction.toggleRead => RcMenuItem(
                  value: action,
                  label: unread
                      ? l10n.roomMenuMarkRead
                      : l10n.roomMenuMarkUnread,
                  icon: RcIcons.flag,
                ),
                RoomMenuAction.favorite => RcMenuItem(
                  value: action,
                  label: favorite
                      ? l10n.roomMenuUnfavorite
                      : l10n.roomMenuFavorite,
                  icon: favorite ? RcIcons.starFilled : RcIcons.star,
                ),
                RoomMenuAction.leave => RcMenuItem(
                  value: action,
                  label: l10n.roomMenuLeave,
                  icon: RcIcons.signOut,
                ),
              },
          ],
        ),
      if (apps.isNotEmpty) appActionsSection(l10n, account, apps),
    ];
  }

  final live = LiveMenuSections<Object>(build, [
    account.permissions.stream,
    if (account.appActions case final apps?) apps.stream,
  ]);
  final Object? choice;
  try {
    if (live.value.isEmpty) return;
    choice = await showRcMenu<Object>(
      context: context,
      semanticLabel: l10n.roomMenuOptions(title),
      anchorRect: anchor,
      pointerKind: kind,
      sections: live.value,
      live: live,
    );
  } finally {
    live.dispose();
  }
  if (choice == null || !context.mounted) return;
  final rooms = account.data.rooms;
  final rid = entry.rid;
  final attempt = _attempt(context);
  switch (choice) {
    case final AppActionButton app:
      unawaited(account.uiKitViews?.actionButton(app, rid: rid));
    case RoomMenuAction.toggleRead when unread:
      attempt(() => rooms.markRead(rid, includeThreads: true));
    case RoomMenuAction.toggleRead:
      if (open) await _close(closeRoom);
      attempt(() => rooms.markUnread(rid));
    case RoomMenuAction.favorite:
      attempt(() => rooms.setFavorite(rid, favorite: !favorite));
    case RoomMenuAction.hide:
      if (!dontAskBeforeHide(account.preferences.preferences)) {
        final confirmed = await _confirmHide(context, account, entry, title);
        if (!confirmed || !context.mounted) return;
      }
      if (open) await _close(closeRoom);
      attempt(() => rooms.hide(rid));
    case RoomMenuAction.leave:
      await _leave(context, account, entry, title, open, closeRoom);
  }
}

/// Zamyka otwarty pokój i czeka na klatkę, w której jego ekran znika: wcześniej zmiana
/// subskrypcji dotarłaby do otwartego pokoju, a ten od razu oznaczyłby się jako przeczytany.
Future<void> _close(VoidCallback closeRoom) async {
  closeRoom();
  WidgetsBinding.instance.scheduleFrame();
  await WidgetsBinding.instance.endOfFrame;
}

/// Uruchamia zmianę bez czekania na wynik (bez połączenia czeka ona na nie, widoczna już
/// na liście); błąd pokazuje komunikatem. Komunikat i teksty bierze z [context] od razu,
/// bo wiersz może zniknąć, zanim zmiana się skończy.
void Function(Future<void> Function() action) _attempt(BuildContext context) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  return (action) => unawaited(
    action().catchError((Object error) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            failureMessage(l10n, Failure.fromRc(error as RcException)),
          ),
        ),
      );
    }, test: (error) => error is RcException),
  );
}

Future<void> _leave(
  BuildContext context,
  Account account,
  RoomEntry entry,
  String title,
  bool open,
  VoidCallback closeRoom,
) async {
  final l10n = context.l10n;
  final teamId = entry.room?.teamId;
  final teams = account.teams;
  if ((entry.room?.teamMain ?? false) && teamId != null && teams != null) {
    if (await leaveTeam(
          context,
          api: teams,
          teamId: teamId,
          myId: account.session.me.id,
        ) &&
        open) {
      closeRoom();
    }
    return;
  }
  final forget = await confirmLeave(
    context,
    archive: account.archive,
    title: l10n.roomMenuConfirmTitle,
    body: entry.type == RoomType.privateGroup
        ? l10n.roomMenuLeaveGroup(title)
        : l10n.roomMenuLeaveChannel(title),
    confirm: l10n.roomMenuLeave,
  );
  if (forget == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await account.roomOperations.leave(entry.rid, forgetHistory: forget);
    if (open) closeRoom();
  } on RcException catch (error) {
    final text =
        error is RcApiException && error.code == RoomErrorCodes.lastOwner
        ? l10n.roomInfoLastOwner
        : failureMessage(l10n, Failure.fromRc(error));
    messenger?.showSnackBar(SnackBar(content: Text(text)));
  }
}

/// Pytanie przed ukryciem z „nie pytaj ponownie” (`GenericModalDoNotAskAgain`). Zaznaczone
/// pole zapisuje preferencję konta, więc działa też na innych urządzeniach.
Future<bool> _confirmHide(
  BuildContext context,
  Account account,
  RoomEntry entry,
  String title,
) async {
  final l10n = context.l10n;
  var dontAsk = false;
  final confirmed = await showRcModal<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => RcModal(
        title: l10n.roomMenuConfirmTitle,
        closeLabel: l10n.close,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.medium,
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          RcButton(
            variant: RcButtonVariant.danger,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.roomMenuHideConfirm),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: RcMetrics.of(context).spacing(16),
          children: [
            Text(switch (entry.type) {
              RoomType.direct => l10n.roomMenuHideDirect(title),
              RoomType.privateGroup => l10n.roomMenuHideGroup(title),
              _ => l10n.roomMenuHideChannel(title),
            }),
            RcCheckbox(
              value: dontAsk,
              onChanged: (value) => setState(() => dontAsk = value ?? false),
              label: Text(l10n.roomMenuDontAsk),
            ),
          ],
        ),
      ),
    ),
  );
  if (!(confirmed ?? false)) return false;
  if (dontAsk) {
    final current =
        switch (account.preferences.preferences.raw['dontAskAgainList']) {
          final List<Object?> list => list,
          _ => const <Object?>[],
        };
    unawaited(
      account.preferences
          .updatePreferences({
            'dontAskAgainList': [
              ...current,
              {'action': hideRoomDontAskAction, 'label': l10n.roomMenuHide},
            ],
          })
          .catchError(
            (Object error) =>
                debugPrint('Nie pytaj ponownie: ${error.runtimeType}'),
            test: (error) => error is RcException,
          ),
    );
  }
  return true;
}
