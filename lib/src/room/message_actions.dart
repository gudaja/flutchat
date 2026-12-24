import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/message_lists/forward_dialog.dart';
import 'package:flutchat/src/permissions/live_menu.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/composer/emoji_picker.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/room_texts.dart';
import 'package:flutchat/src/room_create/create_dialogs.dart';
import 'package:flutchat/src/uikit/app_action_menus.dart';
import 'package:flutchat/src/uikit/app_actions.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart' show StateStreamable;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Szybkie reakcje, gdy ostatnio używanych jest mniej (jak w aplikacji mobilnej oryginału).
const _defaultReactions = [
  'thumbsup',
  'heart',
  'joy',
  'open_mouth',
  'pray',
  'tada',
];
const _quickReactions = 6;

/// Pozycje menu wiadomości.
enum _Action {
  edit,
  quote,
  forward,
  discussion,
  copyLink,
  copyText,
  replyInThread,
  replyPrivately,
  pin,
  star,
  markUnread,
  retry,
  discard,
  delete,
  report,
}

/// Wybrana szybka reakcja (kod bez dwukropków).
final class _React {
  const _React(this.code);

  final String code;
}

/// „Inna reakcja”: pełny wybór emoji.
final class _OtherReaction {
  const _OtherReaction();
}

void _notify(BuildContext context, String text) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));

bool _starredByMe(RoomScopeData scope, Message message) =>
    message.starred.any((user) => user.id == scope.myId);

/// Szybkie reakcje: ostatnio używane, uzupełnione domyślnymi.
List<EmojiGlyph> quickReactions(EmojiCatalog catalog) {
  final glyphs = [...catalog.recent];
  for (final code in _defaultReactions) {
    if (glyphs.length >= _quickReactions) break;
    final glyph = catalog.resolve(code);
    if (glyph != null && !glyphs.any((g) => g.code == glyph.code)) {
      glyphs.add(glyph);
    }
  }
  return glyphs.take(_quickReactions).toList();
}

/// Szybkie reakcje w rzędzie samych znaków (kod w podpowiedzi i dla czytnika ekranu),
/// pod nimi „Inna reakcja…”.
List<RcMenuSection<Object>> _reactionSections(
  AppLocalizations l10n,
  EmojiCatalog catalog,
  AccountMedia media,
) => [
  RcMenuSection(
    title: l10n.messageMenuQuickReactions,
    compact: true,
    items: [
      for (final glyph in quickReactions(catalog))
        RcMenuItem(
          value: _React(glyph.code),
          label: glyph.shortcode,
          // Znak albo obraz własnego emoji: bez kolorowego kroju sam kod nic nie mówi.
          leading: Builder(
            builder: (context) => RcEmojiGlyph(
              shortCode: glyph.code,
              size: RcMetrics.of(context).iconSize,
              resolver: RcEmojiResolver(
                (_) => switch (glyph) {
                  UnicodeEmojiGlyph(:final char) => RcUnicodeEmoji(char),
                  CustomEmojiGlyph(:final emoji) => RcImageEmoji(
                    media.customEmoji(emoji),
                  ),
                },
              ),
            ),
          ),
        ),
    ],
  ),
  RcMenuSection(
    items: [
      RcMenuItem(
        value: const _OtherReaction(),
        label: l10n.messageMenuOtherReaction,
        icon: RcIcons.emojiPlus,
      ),
    ],
  ),
];

/// Dodaje albo zdejmuje reakcję i zapamiętuje emoji jako ostatnio używane.
Future<void> toggleReaction(
  RoomScopeData scope,
  String messageId,
  String code,
) async {
  final shortcode = code.startsWith(':') ? code : ':$code:';
  scope.account.emoji.markUsed(shortcode);
  await scope.target.toggleReaction(messageId, shortcode);
}

/// Lista szybkich reakcji (przycisk „Dodaj reakcję” na pasku akcji) z „Inną reakcją”,
/// która otwiera pełny wybór emoji.
Future<void> showReactionMenu(
  BuildContext context,
  RoomScopeData scope,
  Message message, {
  Rect? anchor,
}) async {
  final l10n = context.l10n;
  final choice = await showRcMenu<Object>(
    context: context,
    anchorRect: anchor,
    semanticLabel: l10n.messageMenuQuickReactions,
    sections: _reactionSections(
      l10n,
      scope.account.emoji.state,
      scope.account.media,
    ),
  );
  if (!context.mounted) return;
  switch (choice) {
    case _React(:final code):
      await toggleReaction(scope, message.id, code);
    case _OtherReaction():
      await showReactionPicker(context, scope, message, anchor: anchor);
  }
}

/// Pełny wybór emoji jako reakcja (dymek „+” przy reakcjach i „Inna reakcja”), przy
/// [anchor] (w układzie globalnym), a bez niego przy [context].
Future<void> showReactionPicker(
  BuildContext context,
  RoomScopeData scope,
  Message message, {
  Rect? anchor,
}) async {
  final box = context.findRenderObject() as RenderBox?;
  final rect =
      anchor ??
      (box == null ? Rect.zero : box.localToGlobal(Offset.zero) & box.size);
  final code = await showEmojiPicker(
    context,
    anchor: rect,
    account: scope.account,
  );
  if (code != null) await toggleReaction(scope, message.id, code);
}

/// Przyciski paska nad wiadomością i akcje czytnika ekranu.
List<RcMessageAction> messageToolbarActions(
  BuildContext context,
  RoomScopeData scope,
  Message message,
) {
  final l10n = context.l10n;
  final rules = scope.target.rules;
  final actions = scope.target.actionsFor(message);
  final thread = scope.onOpenThread;
  // Wiadomość z lokalnego archiwum: serwer jej nie ma, więc tylko cytat jako tekst.
  if (message.archivedAt != null) {
    return [
      if (_canQuoteText(rules, message))
        RcMessageAction(
          icon: RcIcons.quote,
          label: l10n.messageTileQuote,
          onPressed: () => _quoteText(scope, message),
        ),
    ];
  }
  return [
    if (actions.contains(MessageAction.react))
      RcMessageAction(
        icon: RcIcons.emojiPlus,
        label: l10n.messageTileAddReaction,
        // Ekran stawia listę przy kursorze albo przycisku z fokusem.
        onPressed: () => scope.quickReactions(message.id),
      ),
    if (rules.canQuote(message) && rules.canPost && _readable(message))
      RcMessageAction(
        icon: RcIcons.quote,
        label: l10n.messageTileQuote,
        onPressed: () => _quote(scope, message),
      ),
    if (thread != null && rules.canReplyInThread(message))
      RcMessageAction(
        icon: RcIcons.thread,
        label: l10n.messageTileReplyInThread,
        onPressed: () => thread(message.id),
      ),
  ];
}

/// Wiadomość szyfrowana bez odszyfrowanej treści nie da się cytować ani przekazać.
bool _readable(Message message) =>
    !message.isUndecryptable && !message.needsDecryption;

bool _canQuoteText(RoomRules rules, Message message) =>
    rules.canPost && message.text.trim().isNotEmpty;

/// Cytat wiadomości z archiwum jako tekst (`> …`): odnośnik do niej nic by nie pokazał,
/// bo serwer już jej nie ma.
void _quoteText(RoomScopeData scope, Message message) {
  final quote = [
    for (final line in message.text.trimRight().split('\n')) '> $line',
  ].join('\n');
  final current = scope.composer.state.text.trimRight();
  scope.composer.setText(
    current.isEmpty ? '$quote\n\n' : '$current\n\n$quote\n\n',
  );
  scope.focusComposer();
}

void _quote(RoomScopeData scope, Message message) {
  final room = scope.target.rules.entry?.room;
  if (room == null) return;
  scope.composer.addQuote(scope.links.permalink(room, message));
  scope.focusComposer();
}

/// Menu wiadomości: pozycje według reguł pokoju i [RoomCubit.actionsFor], liczone od nowa
/// przy zmianie pokoju, uprawnień i przycisków aplikacji, także w otwartym menu. Na dotyku i wąskim oknie arkusz od dołu, poza tym okienko przy [anchor].
Future<void> showMessageMenu(
  BuildContext context,
  RoomScopeData scope,
  Message message, {
  Rect? anchor,
  PointerDeviceKind? pointerKind,
}) async {
  final l10n = context.l10n;
  final regular = !message.isSystem && message.delivery == DeliveryStatus.sent;
  final author = message.author.username;
  final appContext = scope.host != null
      ? AppMessageContext.threads
      : RcMetrics.of(context).isTouch
      ? AppMessageContext.messageMobile
      : AppMessageContext.message;
  RcMenuItem<Object> item(_Action action, String label, IconData icon) =>
      RcMenuItem(
        value: action,
        label: label,
        icon: icon,
        danger: action == _Action.delete || action == _Action.report,
      );
  // Liczone od nowa przy każdej zmianie pokoju, uprawnień i aplikacji: otwarte menu
  // od razu pokazuje nadane i chowa zabrane akcje.
  List<RcMenuSection<Object>> build() {
    final rules = scope.target.rules;
    final actions = scope.target.actionsFor(message);
    final room = rules.entry?.room;
    final starred = _starredByMe(scope, message);
    final archived = message.archivedAt != null;
    return <RcMenuSection<Object>>[
      // Serwer nie ma wiadomości z archiwum: zostaje cytat jako tekst i kopiowanie.
      if (archived)
        RcMenuSection(
          items: [
            if (_canQuoteText(rules, message))
              item(_Action.quote, l10n.messageTileQuote, RcIcons.quote),
            if (message.text.isNotEmpty)
              item(_Action.copyText, l10n.messageMenuCopyText, RcIcons.copy),
          ],
        )
      else ...[
        if (actions.contains(MessageAction.react))
          ..._reactionSections(
            l10n,
            scope.account.emoji.state,
            scope.account.media,
          ),
        RcMenuSection(
          items: [
            if (actions.contains(MessageAction.retry))
              item(_Action.retry, l10n.messageTileRetry, RcIcons.refresh),
            if (actions.contains(MessageAction.edit))
              item(_Action.edit, l10n.messageMenuEdit, RcIcons.edit),
            if (room != null &&
                rules.canQuote(message) &&
                rules.canPost &&
                _readable(message))
              item(_Action.quote, l10n.messageTileQuote, RcIcons.quote),
            if (scope.onOpenThread != null && rules.canReplyInThread(message))
              item(
                _Action.replyInThread,
                l10n.messageTileReplyInThread,
                RcIcons.thread,
              ),
            if (rules.canStartDiscussionFrom(message))
              item(
                _Action.discussion,
                l10n.messageMenuStartDiscussion,
                RcIcons.discussion,
              ),
            // Jak w oryginale poza rozmowami bezpośrednimi i omnichannel; w pokoju
            // rozgłoszeniowym to jedyna odpowiedź (MSG-22).
            if (room != null &&
                room.type != RoomType.direct &&
                room.type != RoomType.omnichannel &&
                regular &&
                author != null &&
                message.author.id != scope.myId)
              item(
                _Action.replyPrivately,
                l10n.messageMenuReplyPrivately,
                RcDirectionalIcons.replyDirectly,
              ),
          ],
        ),
        RcMenuSection(
          items: [
            if (room != null && rules.canQuote(message) && _readable(message))
              item(_Action.forward, l10n.messageMenuForward, RcIcons.share),
            if (room != null && rules.canQuote(message))
              item(_Action.copyLink, l10n.messageMenuCopyLink, RcIcons.link),
            if (message.text.isNotEmpty)
              item(_Action.copyText, l10n.messageMenuCopyText, RcIcons.copy),
            if (rules.canPin(message))
              item(
                _Action.pin,
                message.pinned ? l10n.messageMenuUnpin : l10n.messageMenuPin,
                RcIcons.pin,
              ),
            if (rules.canStar(message))
              item(
                _Action.star,
                starred ? l10n.messageMenuUnstar : l10n.messageMenuStar,
                starred ? RcIcons.starFilled : RcIcons.star,
              ),
            if (rules.canMarkUnread(message))
              item(
                _Action.markUnread,
                l10n.messageMenuMarkUnread,
                RcIcons.flag,
              ),
          ],
        ),
        // Przyciski aplikacji (UIK-04) w osobnej grupie, jak `type: 'apps'` w oryginale.
        if (regular)
          appActionsSection(
            l10n,
            scope.account,
            roomAppActions(
              scope.account,
              rules,
              AppActionContext.messageAction,
              messageContext: appContext,
            ),
          ),
        RcMenuSection(
          items: [
            if (actions.contains(MessageAction.discard))
              item(_Action.discard, l10n.messageTileDelete, RcIcons.trash)
            else if (actions.contains(MessageAction.delete))
              item(_Action.delete, l10n.messageTileDelete, RcIcons.trash),
            if (rules.canReport(message))
              item(_Action.report, l10n.messageMenuReport, RcIcons.warning),
          ],
        ),
      ],
    ].where((section) => section.items.isNotEmpty).toList();
  }

  final live = LiveMenuSections<Object>(build, [
    scope.room.stream,
    if (scope.host case final StateStreamable<Object?> host) host.stream,
    scope.account.permissions.stream,
    if (scope.account.appActions case final apps?) apps.stream,
  ]);
  final Object? choice;
  try {
    if (live.value.isEmpty) return;
    choice = await showRcMenu<Object>(
      context: context,
      anchorRect: anchor,
      pointerKind: pointerKind,
      semanticLabel: l10n.messageMenuLabel,
      sections: live.value,
      live: live,
    );
  } finally {
    live.dispose();
  }
  if (!context.mounted || choice == null) return;
  switch (choice) {
    case _React(:final code):
      await toggleReaction(scope, message.id, code);
    case _OtherReaction():
      await showReactionPicker(context, scope, message, anchor: anchor);
    case final _Action action:
      await _run(context, scope, message, action);
    case final AppActionButton app:
      await scope.account.uiKitViews?.actionButton(
        app,
        rid: message.rid,
        messageId: message.id,
        threadId: message.threadId,
      );
  }
}

Future<void> _run(
  BuildContext context,
  RoomScopeData scope,
  Message message,
  _Action action,
) async {
  final l10n = context.l10n;
  final operations = scope.account.operations;
  final id = message.id;
  final room = scope.target.rules.entry?.room;

  /// Operacja serwera z komunikatem błędu: co się nie udało i dlaczego.
  Future<bool> attempt(String failed, Future<void> Function() run) async {
    try {
      await run();
      return true;
    } on RcException catch (error) {
      if (context.mounted) {
        _notify(
          context,
          '$failed ${messageFailureReason(l10n, Failure.fromRc(error))}',
        );
      }
      return false;
    }
  }

  switch (action) {
    case _Action.edit:
      if (scope.composer.startEditing(message)) scope.focusComposer();
    case _Action.quote when message.archivedAt != null:
      _quoteText(scope, message);
    case _Action.quote:
      _quote(scope, message);
    case _Action.forward:
      if (room == null) return;
      await showForwardDialog(
        context,
        account: scope.account,
        permalink: scope.links.permalink(room, message),
      );
    case _Action.discussion:
      await showCreateDiscussion(
        context,
        account: scope.account,
        parentRid: message.rid,
        message: message,
      );
    case _Action.copyLink:
      if (room == null) return;
      await Clipboard.setData(
        ClipboardData(text: scope.links.permalink(room, message)),
      );
      if (context.mounted) _notify(context, l10n.messageMenuCopied);
    case _Action.copyText:
      await Clipboard.setData(ClipboardData(text: message.text));
      if (context.mounted) _notify(context, l10n.messageMenuCopied);
    case _Action.replyInThread:
      scope.onOpenThread?.call(message.id);
    case _Action.replyPrivately:
      if (room == null) return;
      await replyPrivately(context, scope, room, message);
    case _Action.pin:
      await attempt(
        l10n.messageMenuPinFailed,
        () => operations.setPinned(id, pinned: !message.pinned),
      );
    case _Action.star:
      await attempt(
        l10n.messageMenuStarFailed,
        () => operations.setStarred(id, starred: !_starredByMe(scope, message)),
      );
    case _Action.markUnread:
      // Jak w oryginale pokój się zamyka: inaczej od razu znów byłby przeczytany.
      scope.room.holdReading(hold: true);
      final done = await attempt(
        l10n.messageMenuUnreadFailed,
        () => operations.markUnreadFrom(id),
      );
      if (done && context.mounted) {
        context.go(Routes.rooms);
      } else {
        scope.room.holdReading(hold: false);
      }
    case _Action.retry:
      await scope.target.retry(id);
    case _Action.discard:
      await scope.target.discard(id);
    case _Action.delete:
      if (await _confirmDelete(context) && context.mounted) {
        await scope.target.delete(id);
      }
    case _Action.report:
      final reason = await _askReportReason(context);
      if (reason == null || !context.mounted) return;
      final sent = await attempt(
        l10n.messageMenuReportFailed,
        () => operations.report(id, reason),
      );
      if (sent && context.mounted) _notify(context, l10n.messageMenuReported);
  }
}

/// Rozmowa z autorem z cytatem wiadomości nad polem, jak `reply` w adresie rozmowy
/// w oryginale: „Odpowiedz” w pokoju rozgłoszeniowym.
Future<void> replyPrivately(
  BuildContext context,
  RoomScopeData scope,
  Room room,
  Message message,
) async {
  final String rid;
  try {
    rid = await scope.account.data.rooms.openDirectMessage([
      message.author.username!,
    ]);
  } on RcException catch (error) {
    if (context.mounted) {
      final l10n = context.l10n;
      _notify(
        context,
        '${l10n.messageMenuOpenFailed} '
        '${failureMessage(l10n, Failure.fromRc(error))}',
      );
    }
    return;
  }
  scope.account.drafts.addQuote(rid, scope.links.permalink(room, message));
  if (context.mounted) context.go(Routes.room(rid));
}

Future<bool> _confirmDelete(BuildContext context) async {
  final l10n = context.l10n;
  final confirmed = await showRcModal<bool>(
    context: context,
    builder: (context) => RcModal(
      title: l10n.messageMenuDeleteTitle,
      actions: [
        // Fokus na „Anuluj”, jak `DeleteMessageConfirmModal` oryginału: Enter
        // zaraz po otwarciu niczego nie usuwa.
        RcButton(
          variant: RcButtonVariant.secondary,
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        RcButton(
          variant: RcButtonVariant.danger,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.messageTileDelete),
        ),
      ],
      child: Text(l10n.messageMenuDeleteBody),
    ),
  );
  return confirmed ?? false;
}

Future<String?> _askReportReason(BuildContext context) =>
    showRcModal<String>(context: context, builder: (_) => const _ReportForm());

class _ReportForm extends StatefulWidget {
  const _ReportForm();

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _reason.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _send() {
    final reason = _reason.text.trim();
    if (reason.isNotEmpty) Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ready = _reason.text.trim().isNotEmpty;
    return RcModal(
      title: l10n.messageMenuReportTitle,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        RcButton(
          variant: RcButtonVariant.danger,
          onPressed: ready ? _send : null,
          child: Text(l10n.messageMenuReport),
        ),
      ],
      child: RcTextField(
        controller: _reason,
        label: l10n.messageMenuReportReason,
        autofocus: true,
        isRequired: true,
        maxLines: 4,
        minLines: 2,
        onSubmitted: (_) => _send(),
      ),
    );
  }
}
