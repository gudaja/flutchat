import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_catalog_cubit.dart';
import 'package:flutchat/src/emoji/emoji_names.dart';
import 'package:flutchat/src/message_lists/message_list_cubit.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/date_texts.dart';
import 'package:flutchat/src/room/text/message_texts.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const discussion = RcIcons.discussion;
}

/// Ile osób z nazwy w podpowiedzi reakcji; reszta jako liczba.
const _maxReactionNames = 10;

/// Reakcje wiadomości; null, gdy nikt nie zareagował. [canAdd] pokazuje „+”.
Widget? messageReactions(
  Message message,
  ContentEnv env, {
  bool canAdd = true,
}) {
  final reactions = [
    for (final MapEntry(key: code, value: reaction)
        in message.reactions.entries)
      if (code.trim().isNotEmpty && reaction.usernames.isNotEmpty)
        (code: code, usernames: {...reaction.usernames}.toList()),
  ];
  if (reactions.isEmpty) return null;
  return _Reactions(
    messageId: message.id,
    reactions: reactions,
    env: env,
    canAdd: canAdd,
  );
}

class _Reactions extends StatelessWidget {
  const _Reactions({
    required this.messageId,
    required this.reactions,
    required this.env,
    required this.canAdd,
  });

  final String messageId;
  final List<({String code, List<String> usernames})> reactions;
  final ContentEnv env;
  final bool canAdd;

  /// „Reakcja tada: Ty, bob i alice”: ja pierwszy, potem w kolejności serwera.
  static String label(
    AppLocalizations l10n,
    String code,
    List<String> usernames,
    String me, {
    EmojiCatalog? catalog,
  }) {
    final names = [
      if (usernames.contains(me)) l10n.contentReactionYou,
      for (final name in usernames)
        if (name != me) name,
    ];
    final shown = names.take(_maxReactionNames).toList();
    final rest = names.length - shown.length;
    final String list;
    if (rest > 0) {
      list = l10n.contentReactionMore(shown.join(', '), rest);
    } else if (shown.length == 1) {
      list = shown.single;
    } else {
      list = l10n.contentReactionNames(
        shown.sublist(0, shown.length - 1).join(', '),
        shown.last,
      );
    }
    // Nazwa emoji albo kod bez dwukropków: „Reakcja tada: Ty i bob”, nie „:tada::”.
    return l10n.contentReactedBy(emojiName(l10n, code, catalog: catalog), list);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final add = canAdd ? env.actions.onAddReaction : null;
    // Własna nazwa na bieżąco (NAP-15): po zmianie nazwy „Ty” w reakcjach bez ponownego startu.
    // Nazwy emoji wczytują się przy pierwszej potrzebie; po wczytaniu etykiety od nowa.
    return ListenableBuilder(
      listenable: EmojiNames.instance,
      builder: (context, _) => ValueListenableBuilder<Me>(
        valueListenable: env.account.me,
        builder: (context, own, _) => _bar(context, l10n, own.username, add),
      ),
    );
  }

  Widget _bar(
    BuildContext context,
    AppLocalizations l10n,
    String me,
    void Function(String code)? add,
  ) {
    return BlocBuilder<EmojiCatalogCubit, EmojiCatalog>(
      bloc: env.account.emoji,
      buildWhen: customEmojiChanged,
      builder: (context, catalog) => RcReactionBar(
        reactions: [
          for (final r in reactions)
            RcReaction(
              shortCode: r.code,
              count: r.usernames.length,
              label: label(l10n, r.code, r.usernames, me, catalog: catalog),
              mine: r.usernames.contains(me),
            ),
        ],
        // Wiadomości z lokalnego archiwum serwer już nie ma.
        onToggle: env.message?.archivedAt != null
            ? null
            : (r) => env.actions.onReaction(messageId, r.shortCode),
        onAdd: add == null ? null : () => add(messageId),
        addLabel: l10n.messageTileAddReaction,
        emojiResolver: emojiResolverFor(catalog, env.media),
      ),
    );
  }
}

/// Podsumowanie wątku pod jego pierwszą wiadomością; null, gdy nie ma odpowiedzi.
Widget? messageThread(Message message, ContentEnv env) =>
    message.threadCount <= 0 || message.isThreadReply
    ? null
    : _ThreadSummary(message: message, env: env);

/// Liczba z czasem ostatniej aktywności (jak na liście pokoi); „Wczoraj” zmienia się
/// samo po północy.
String _withTime(BuildContext context, String text, DateTime? at) => at == null
    ? text
    : context.l10n.contentWithTime(
        text,
        roomListTimeText(context.l10n, at, now: RoomScope.today(context)),
      );

class _ThreadSummary extends StatelessWidget {
  const _ThreadSummary({required this.message, required this.env});

  final Message message;
  final ContentEnv env;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final open = env.actions.onOpenThread;
    final following = message.threadParticipants.contains(env.session.userId);
    return RcThreadSummaryRow(
      openLabel: l10n.contentViewThread,
      onOpen: open == null ? null : () => open(message.id),
      repliesLabel: _withTime(
        context,
        l10n.contentThreadReplies(message.threadCount),
        message.threadLastReplyAt,
      ),
      following: following,
      followLabel: following
          ? l10n.contentUnfollowThread
          : l10n.contentFollowThread,
      // Stan wraca z serwera razem z wiadomością; nieudana zmiana zostawia poprzedni.
      // Wiadomość z lokalnego archiwum (także opuszczonego pokoju): bez żądań do serwera.
      onToggleFollow: open == null || message.archivedAt != null
          ? null
          : () => unawaited(
              env.account.threads
                  .setFollowing(message.id, following: !following)
                  .catchError((Object _) {}),
            ),
    );
  }
}

/// Kafelek dyskusji utworzonej w pokoju (`discussion-created`); null dla innych wiadomości.
Widget? messageDiscussion(Message message, ContentEnv env) =>
    switch (DiscussionTileData.of(message)) {
      final data? => _DiscussionTile(data: data, env: env),
      null => null,
    };

class _DiscussionTile extends StatelessWidget {
  const _DiscussionTile({required this.data, required this.env});

  final DiscussionTileData data;
  final ContentEnv env;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Wrap(
      spacing: m.threadSummaryGap,
      runSpacing: m.spacing(4),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        RcButton(
          onPressed: () => env.actions.onRoomMention(data.discussionRid),
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.small,
          child: Text(l10n.contentViewDiscussion),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_Icons.discussion, size: m.iconSize, color: c.fontDefault),
            SizedBox(width: m.spacing(4)),
            Flexible(
              child: Text(
                _withTime(
                  context,
                  l10n.contentDiscussionMessages(data.messageCount),
                  data.lastMessageAt,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.micro.copyWith(color: c.fontDefault),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
