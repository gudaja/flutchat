import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_catalog_cubit.dart';
import 'package:flutchat/src/room/text/message_texts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Reakcje użytkownika na elementy treści wiadomości. Ekran tworzy jeden obiekt na pokój.
@immutable
final class MessagePartsActions {
  const MessagePartsActions({
    required this.onReaction,
    required this.onLink,
    required this.onUserMention,
    required this.onRoomMention,
    this.onOpenThread,
    this.onAddReaction,
  });

  /// Dotknięta reakcja: dodaje albo zdejmuje `emojiCode` (z dwukropkami, jak klucz reakcji).
  final void Function(String messageId, String emojiCode) onReaction;

  /// Otwarcie wątku wiadomości; null, gdy wątki są niedostępne.
  final void Function(String messageId)? onOpenThread;

  /// Link z treści, załącznika albo podglądu (tylko adresy z dozwolonym schematem).
  final void Function(String url) onLink;
  final void Function(String username) onUserMention;

  /// Wzmianka o pokoju: jego id, gdy serwer je podał, inaczej nazwa.
  final void Function(String roomNameOrId) onRoomMention;

  /// Przycisk dodania reakcji przy reakcjach; null go chowa.
  final void Function(String messageId)? onAddReaction;
}

/// Części kafelka wiadomości pod nagłówkiem. Null: wiadomość nie ma tej części.
@immutable
final class MessageParts {
  const MessageParts({
    required this.body,
    this.attachments,
    this.linkPreview,
    this.reactions,
    this.thread,
  });

  final Widget body;
  final Widget? attachments;
  final Widget? linkPreview;
  final Widget? reactions;
  final Widget? thread;
}

/// Części wiadomości [message] do kafelka. Treść korzysta z emoji konta i zmienia się razem
/// z ich listą.
MessageParts buildMessageParts(
  BuildContext context,
  Message message, {
  required Account account,
  required bool useRealName,
  required MessagePartsActions actions,
}) => MessageParts(
  body: _MessageBody(
    blocks: messageBlocks(message),
    account: account,
    useRealName: useRealName,
    actions: actions,
  ),
);

class _MessageBody extends StatefulWidget {
  const _MessageBody({
    required this.blocks,
    required this.account,
    required this.useRealName,
    required this.actions,
  });

  final List<MdBlock> blocks;
  final Account account;
  final bool useRealName;
  final MessagePartsActions actions;

  @override
  State<_MessageBody> createState() => _MessageBodyState();
}

class _MessageBodyState extends State<_MessageBody> {
  RcMessageBodyOptions? _options;
  List<Object?> _optionsFrom = const [];

  /// Te same ustawienia, dopóki nie zmieni się nic, od czego zależą: treść nie musi się
  /// wtedy budować od nowa.
  RcMessageBodyOptions _optionsFor(EmojiCatalog catalog) {
    final l10n = context.l10n;
    final inputs = [
      l10n,
      catalog,
      widget.account,
      widget.useRealName,
      widget.actions,
    ];
    final cached = _options;
    if (cached != null && listEquals(inputs, _optionsFrom)) return cached;
    _optionsFrom = inputs;
    final session = widget.account.session;
    final actions = widget.actions;
    final media = widget.account.media;
    return _options = RcMessageBodyOptions(
      labels: RcMessageBodyLabels(
        copyCode: l10n.messageBodyCopyCode,
        spoiler: l10n.messageBodySpoiler,
      ),
      myUserId: session.userId,
      myUsername: session.me.username,
      useRealName: widget.useRealName,
      onLinkTap: actions.onLink,
      onUserMentionTap: (mention) => actions.onUserMention(mention.username),
      onChannelMentionTap: (mention) =>
          actions.onRoomMention(mention.channel?.id ?? mention.name),
      emojiResolver: RcEmojiResolver(
        (code) => switch (catalog.resolve(code)) {
          UnicodeEmojiGlyph(:final char) => RcUnicodeEmoji(char),
          CustomEmojiGlyph(:final emoji) => RcImageEmoji(
            media.customEmoji(emoji),
          ),
          null => null,
        },
      ),
      formatTimestamp: (timestamp) => timestampText(l10n, timestamp),
    );
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<EmojiCatalogCubit, EmojiCatalog>(
        bloc: widget.account.emoji,
        builder: (context, catalog) =>
            RcMessageBody(blocks: widget.blocks, options: _optionsFor(catalog)),
      );
}
