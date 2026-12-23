import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:rc_ui/rc_ui.dart';

/// Konto, ustawienia i akcje wspólne dla części jednej wiadomości.
@immutable
final class ContentEnv {
  const ContentEnv({
    required this.account,
    required this.useRealName,
    required this.actions,
  });

  final Account account;
  final bool useRealName;
  final MessagePartsActions actions;

  AccountMedia get media => account.media;
  Session get session => account.session;

  /// Adres do otwarcia: tylko http(s), mailto i tel; ścieżka bez hosta (np. `message_link`
  /// cytatu) względem serwera, także gdy pliki idą przez CDN. Null dla innych schematów.
  String? safeLink(String link) {
    final text = normalizeMdUrl(link);
    final uri = Uri.tryParse(text);
    if (uri == null) return null;
    if (!uri.hasScheme) {
      return ServerMediaUrls(session.baseUrl).file(text)?.toString();
    }
    return _schemes.contains(uri.scheme.toLowerCase()) ? text : null;
  }

  static const _schemes = {'http', 'https', 'mailto', 'tel'};

  /// Przekazuje [link] do [MessagePartsActions.onLink], jeśli wolno go otworzyć.
  void openLink(String link) {
    if (safeLink(link) case final url?) actions.onLink(url);
  }

  @override
  bool operator ==(Object other) =>
      other is ContentEnv &&
      other.account == account &&
      other.useRealName == useRealName &&
      other.actions == actions;

  @override
  int get hashCode => Object.hash(account, useRealName, actions);
}

/// Emoji z katalogu konta: Unicode jako znak, własne serwera jako obraz.
RcEmojiResolver emojiResolverFor(EmojiCatalog catalog, AccountMedia media) =>
    RcEmojiResolver(
      (code) => switch (catalog.resolve(code)) {
        UnicodeEmojiGlyph(:final char) => RcUnicodeEmoji(char),
        CustomEmojiGlyph(:final emoji) => RcImageEmoji(
          media.customEmoji(emoji),
        ),
        null => null,
      },
    );

/// Bloki treści z drzewa `md` serwera, a bez niego ze zwykłego tekstu.
List<MdBlock> mdOrText(
  List<Object?>? md,
  String? text, {
  List<UserRef> mentions = const [],
  List<ChannelRef> channels = const [],
}) {
  final blocks = parseMd(
    md,
    source: text ?? '',
    mentions: mentions,
    channels: channels,
  );
  return blocks.isNotEmpty ? blocks : textBlocks(text ?? '');
}
