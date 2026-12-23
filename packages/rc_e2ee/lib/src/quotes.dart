// Cytaty w wiadomościach szyfrowanych (`parseQuoteAttachment` klienta web). Serwer nie widzi
// treści, więc nie dokleja cytatu: robi to klient po odszyfrowaniu, z linku `?msg=<id>`.

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/src/client.dart';
import 'package:rc_e2ee/src/messages.dart';

/// Proste wyszukiwanie adresów: bez zagnieżdżonych kwantyfikatorów (wzorzec klienta web ma
/// `([-A-Za-z0-9.]+)+`, podatny na katastrofalne nawroty przy złośliwym tekście).
final _url = RegExp(r'[A-Za-z]{3,9}://[^\s<>()\[\]"]+');

/// Najwięcej cytowanych wiadomości na jedną wiadomość (na każdym poziomie). Wiadomość pełna
/// linków (także cytowane wiadomości z linkami) inaczej powodowałaby u każdego czytającego
/// setki albo tysiące zapytań `chat.getMessage`.
const maxQuotesPerMessage = 10;

/// Dokleja do odszyfrowanej wiadomości [message] załączniki-cytaty wiadomości wskazanych
/// linkami z serwera [siteUrl]. Cytowana wiadomość jest pobierana (`chat.getMessage`) i, jeśli
/// trzeba, odszyfrowywana. Błędy pomija: wiadomość wraca bez cytatu.
///
/// [chainLimit] to `Message_QuoteChainLimit` (cytaty w cytatach), [avatarUrl] tworzy adres
/// awatara autora.
Future<Json> attachQuotes(
  E2eClient client,
  Json message, {
  required Uri siteUrl,
  bool useRealName = false,
  int chainLimit = 2,
  String Function(String username)? avatarUrl,
}) => _attach(
  client,
  message,
  siteUrl: siteUrl,
  useRealName: useRealName,
  chainLimit: chainLimit,
  avatarUrl: avatarUrl,
  depth: 0,
);

Future<Json> _attach(
  E2eClient client,
  Json message, {
  required Uri siteUrl,
  required bool useRealName,
  required int chainLimit,
  required String Function(String username)? avatarUrl,
  required int depth,
}) async {
  final text = message['msg'];
  if (text is! String || text.isEmpty) return message;
  final quotes = <Json>[];
  final seen = <String>{};
  for (final match in _url.allMatches(text)) {
    if (seen.length >= maxQuotesPerMessage) break;
    final url = match.group(0)!;
    final uri = Uri.tryParse(url);
    if (uri == null || !_sameServer(uri, siteUrl)) continue;
    final ids = uri.queryParametersAll['msg'] ?? const [];
    if (ids.length != 1 || ids.single.isEmpty) continue;
    if (!seen.add(ids.single)) continue;
    final Json? raw;
    try {
      raw = await client.api.rawMessage(ids.single);
    } on RcException {
      continue;
    }
    if (raw == null) continue;
    // Szyfrowana wiadomość pokoju bez klucza da [E2eUndecryptable] i zostanie pominięta.
    final decryption = await client.decryptMessage(raw);
    if (decryption is E2eUndecryptable) continue;
    var quoted = decryption.message;
    if (depth + 1 < chainLimit) {
      quoted = await _attach(
        client,
        quoted,
        siteUrl: siteUrl,
        useRealName: useRealName,
        chainLimit: chainLimit,
        avatarUrl: avatarUrl,
        depth: depth + 1,
      );
    }
    quotes.add(
      _limitChain(
        _quoteAttachment(quoted, url, useRealName, avatarUrl),
        chainLimit,
      ),
    );
  }
  if (quotes.isEmpty) return message;
  return {
    ...message,
    'attachments': [
      ...switch (message['attachments']) {
        final List<Object?> list => list,
        _ => const <Object?>[],
      },
      ...quotes,
    ],
  };
}

bool _sameServer(Uri url, Uri site) =>
    url.host.toLowerCase() == site.host.toLowerCase() &&
    url.port == site.port &&
    url.scheme == site.scheme;

/// `createQuoteAttachment`.
Json _quoteAttachment(
  Json message,
  String link,
  bool useRealName,
  String Function(String username)? avatarUrl,
) {
  final user = switch (message['u']) {
    final Json u => u,
    _ => const <String, Object?>{},
  };
  final username = user['username'] is String
      ? user['username']! as String
      : '';
  final name = user['name'] is String ? user['name']! as String : null;
  final alias = message['alias'];
  return {
    'text': message['msg'] is String ? message['msg'] : '',
    if (message['md'] case final List<Object?> md) 'md': md,
    'message_link': link,
    'author_name': alias is String && alias.isNotEmpty
        ? alias
        : (useRealName && name != null && name.isNotEmpty ? name : username),
    if (avatarUrl != null && username.isNotEmpty)
      'author_icon': avatarUrl(username),
    'attachments': switch (message['attachments']) {
      final List<Object?> list => list,
      _ => const <Object?>[],
    },
    'ts': ?message['ts'],
  };
}

/// `limitQuoteChain`: cytaty głębiej niż [limit] są usuwane (limit poniżej 2 zostawia jeden).
Json _limitChain(Json quote, int limit) => {
  ...quote,
  'attachments': _traverse(quote['attachments'], limit, 1),
};

List<Object?> _traverse(Object? attachments, int limit, int level) {
  if (attachments is! List<Object?>) return const [];
  bool isQuote(Object? a) => a is Json && a['message_link'] != null;
  if (limit < 2 || level >= limit) {
    return [
      for (final a in attachments)
        if (!isQuote(a)) a,
    ];
  }
  return [
    for (final a in attachments)
      if (a is Json && isQuote(a))
        {...a, 'attachments': _traverse(a['attachments'], limit, level + 1)}
      else
        a,
  ];
}
