import 'package:flutchat/src/e2ee/screens/e2ee_message.dart';
import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutchat/src/room/content/attachments.dart';
import 'package:flutchat/src/room/content/content_body.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutchat/src/room/content/link_previews.dart';
import 'package:flutchat/src/room/content/message_meta.dart';
import 'package:flutchat/src/room/content/room_gallery.dart';
import 'package:flutchat/src/room/content/uikit_content.dart';
import 'package:flutchat/src/session/account.dart';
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
    this.onFillComposer,
    this.onQuoteMessage,
    this.roomImages,
  });

  /// Dotknięta reakcja: dodaje albo zdejmuje `emojiCode` (z dwukropkami, jak klucz reakcji).
  final void Function(String messageId, String emojiCode) onReaction;

  /// Otwarcie wątku wiadomości; null, gdy wątki są niedostępne.
  final void Function(String messageId)? onOpenThread;

  /// Link z treści, załącznika albo podglądu (tylko adresy z dozwolonym schematem) z tekstem,
  /// który widzi użytkownik (null, gdy tekstem nie jest adres ani etykieta linku).
  final void Function(String url, String? label) onLink;
  final void Function(String username) onUserMention;

  /// Wzmianka o pokoju: jego id, gdy serwer je podał, inaczej nazwa.
  final void Function(String roomNameOrId) onRoomMention;

  /// Przycisk dodania reakcji przy reakcjach; null go chowa.
  final void Function(String messageId)? onAddReaction;

  /// Stary przycisk załącznika wstawia tekst do pola pisania; null: przycisk nic nie robi.
  final void Function(String text)? onFillComposer;

  /// Stary przycisk załącznika cytuje wiadomość o tym id w polu pisania.
  final void Function(String messageId)? onQuoteMessage;

  /// Obrazy pokoju dla galerii podglądu; null: tylko obrazy wiadomości.
  final RoomImagesLoader? roomImages;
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

/// Części wiadomości [message] do kafelka. Treść, cytaty i reakcje korzystają z emoji konta
/// i zmieniają się razem z ich listą. Bez [canReact] przy reakcjach nie ma „+”. [highlight]
/// wyróżnia szukany tekst w treści.
MessageParts buildMessageParts(
  BuildContext context,
  Message message, {
  required Account account,
  required bool useRealName,
  required MessagePartsActions actions,
  bool canReact = true,
  String? highlight,
}) {
  final env = ContentEnv(
    account: account,
    useRealName: useRealName,
    actions: actions,
    highlight: highlight,
    message: message,
  );
  // Szyfrogramu nie pokazujemy: tylko stan odszyfrowania, reakcje i wątek.
  if (message.isUndecryptable || message.needsDecryption) {
    return MessageParts(
      body: E2eUndecryptableBody(state: message.e2e),
      reactions: messageReactions(message, env, canAdd: canReact),
      thread: messageThread(message, env) ?? messageDiscussion(message, env),
    );
  }
  final body = ContentBody(blocks: _bodyBlocks(message, env), env: env);
  return MessageParts(
    // Bloki UiKit stoją pod treścią, przed załącznikami, jak w oryginale.
    body: hasUiKitBlocks(message)
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RcMetrics.of(context).spacing(4),
            children: [
              if (message.text.trim().isNotEmpty) body,
              MessageUiKitBlocks(message: message, env: env),
            ],
          )
        : body,
    attachments: messageAttachments(message, env),
    linkPreview: messageLinkPreviews(message, env),
    reactions: messageReactions(message, env, canAdd: canReact),
    thread: messageThread(message, env) ?? messageDiscussion(message, env),
  );
}

/// Bloki treści bez znaczników cytatów `[ ](link)`: cytat pokazuje załącznik, a pusty link
/// byłby tylko podkreśloną spacją.
List<MdBlock> _bodyBlocks(Message message, ContentEnv env) => env
    .account
    .markdown
    .message(message, (options) => _withoutQuoteMarkers(message, env, options));

List<MdBlock> _withoutQuoteMarkers(
  Message message,
  ContentEnv env,
  MarkdownOptions options,
) {
  final quoted = {for (final a in message.attachments) ?a.messageLink};
  final links = MessageLinks(siteUrl: '', serverUrl: env.session.baseUrl);
  bool isQuoteLink(String url) =>
      quoted.contains(url) || links.parse(url) != null;
  final blocks = messageBlocks(message, options: options);
  bool isMarker(MdInline node) =>
      node is MdLink &&
      node.label.isNotEmpty &&
      node.label.every((l) => l is MdText && l.text.trim().isEmpty) &&
      isQuoteLink(node.url);
  if (!blocks.any((b) => b is MdParagraph && b.children.any(isMarker))) {
    return blocks;
  }
  return [
    for (final block in blocks)
      if (block is! MdParagraph || !block.children.any(isMarker))
        block
      else if (_trimStart([
            for (final node in block.children)
              if (!isMarker(node)) node,
          ])
          case final rest when rest.isNotEmpty)
        MdParagraph(rest),
  ];
}

/// Akapit bez odstępów na początku (zostają po usuniętym znaczniku cytatu).
List<MdInline> _trimStart(List<MdInline> nodes) {
  final rest = [...nodes];
  while (rest.isNotEmpty && rest.first is MdText) {
    final text = (rest.first as MdText).text.trimLeft();
    if (text.isNotEmpty) {
      rest[0] = MdText(text);
      break;
    }
    rest.removeAt(0);
  }
  return rest;
}
