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
    this.highlight,
    this.message,
  });

  final Account account;
  final bool useRealName;
  final MessagePartsActions actions;

  /// Szukany tekst wyróżniony w treści (wyniki wyszukiwania).
  final String? highlight;

  /// Wiadomość, której części budujemy (np. dla starych przycisków załączników).
  final Message? message;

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

  /// Przekazuje [link] z widocznym tekstem [label] do [MessagePartsActions.onLink], jeśli
  /// wolno go otworzyć.
  void openLink(String link, {String? label}) {
    if (safeLink(link) case final url?) actions.onLink(url, label);
  }

  @override
  bool operator ==(Object other) =>
      other is ContentEnv &&
      other.account == account &&
      other.useRealName == useRealName &&
      other.actions == actions &&
      other.highlight == highlight &&
      identical(other.message, message);

  @override
  int get hashCode => Object.hash(
    account,
    useRealName,
    actions,
    highlight,
    identityHashCode(message),
  );
}

// Także litery spoza ASCII: tekst z łudząco podobnym znakiem ma być ostrzeżeniem.
final _addressLike = RegExp(
  r'^([a-z][a-z0-9+.\-]*://|www\.)|^[\p{L}\p{N}\-]+(\.[\p{L}\p{N}\-]+)*\.\p{L}{2,}(/|$)',
  caseSensitive: false,
  unicode: true,
);

/// Prawdziwy host linku http(s) [url], gdy jego widoczny tekst [label] wygląda jak adres
/// innego hosta (np. tekst `https://bank.example` przy celu `https://zly.example`);
/// inaczej null.
String? misleadingLinkHost(String url, String? label) {
  final target = Uri.tryParse(url);
  final text = label?.trim() ?? '';
  if (target == null ||
      !{'http', 'https'}.contains(target.scheme.toLowerCase()) ||
      target.host.isEmpty ||
      text.contains(RegExp(r'\s')) ||
      !_addressLike.hasMatch(text)) {
    return null;
  }
  final shown = Uri.tryParse(text.contains('://') ? text : 'http://$text');
  String bare(String host) =>
      host.toLowerCase().replaceFirst(RegExp('^www\\.'), '');
  final real = target.host.toLowerCase();
  if (shown == null || bare(shown.host) == bare(real)) return null;
  return real;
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
