// Treść wiadomości szyfrowanych (`encryptMessageContent`, `decrypt` klienta web).

import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_e2ee/src/errors.dart';

/// Szyfruje obiekt JSON kluczem pokoju jako `rc.v2.aes-sha2` (tekst: `JSON.stringify` w UTF-8).
/// [iv] tylko w testach.
Future<E2eEncryptedContent> encryptJson(
  RoomKey key,
  Json payload, {
  List<int>? iv,
}) async {
  final result = await key.encrypt(utf8.encode(jsonEncode(payload)), iv: iv);
  return E2eEncryptedContent(
    algorithm: E2eEncryptedContent.v2,
    kid: key.keyId,
    iv: base64.encode(result.iv),
    ciphertext: base64.encode(result.ciphertext),
  );
}

/// Odszyfrowuje rozłożoną treść kluczem [key] i zwraca obiekt JSON.
///
/// Zły klucz albo uszkodzone dane: [CryptoFailure]; nie-JSON albo nie-obiekt:
/// [E2eFormatException].
Future<Json> decryptJson(RoomKey key, DecodedContent content) async {
  final plain = await key.decrypt(content.iv, content.ciphertext);
  return decodeJsonObject(decodeUtf8(plain));
}

/// Pola odszyfrowanej treści, które trafiają do wiadomości. Wszystko inne (np. `u`, `_id`,
/// `rid`) jest pomijane: nadawca nie może podmienić autora ani pokoju.
///
/// Stary format v1 ma `text` zamiast `msg`. Pola złego typu są pomijane.
Json sanitizeDecrypted(Json decrypted) {
  final msg = switch (decrypted) {
    {'msg': final String msg} => msg,
    {'text': final String text} when !decrypted.containsKey('msg') => text,
    _ => '',
  };
  return {
    'msg': msg,
    if (decrypted['attachments'] case final List<Object?> list)
      'attachments': [for (final item in list) ?_jsonObject(item)],
    if (decrypted['files'] case final List<Object?> list)
      'files': [for (final item in list) ?_jsonObject(item)],
    if (_jsonObject(decrypted['file']) case final Json file) 'file': file,
  };
}

Json? _jsonObject(Object? value) => switch (value) {
  final Map<String, Object?> map => map,
  _ => null,
};

/// Dlaczego wiadomości nie dało się odszyfrować.
enum E2eFailureReason {
  /// Klucze użytkownika nie są gotowe (np. czeka na hasło) albo E2EE wyłączone.
  notReady,

  /// Pokój nie ma jeszcze klucza: wiadomość odszyfruje się po jego otrzymaniu.
  waitingForKey,

  /// Klucz o tym id jest nieznany (np. stary klucz bez `oldRoomKeys`), a bieżący nie pasuje.
  unknownKey,

  /// Uszkodzone albo podrobione dane (zły tag, zły JSON, zły format).
  corrupted,

  /// Nieznany algorytm.
  unsupported,
}

/// Wynik odszyfrowania wiadomości. [message] to surowa wiadomość gotowa do
/// `Message.fromJson`.
sealed class E2eDecryption {
  const E2eDecryption(this.message);

  final Json message;
}

/// Wiadomość nie była szyfrowana: [message] bez zmian.
final class E2eNotEncrypted extends E2eDecryption {
  const E2eNotEncrypted(super.message);
}

/// Odszyfrowana: `msg`, `attachments`, `files`, `file` z treści, `e2e: "done"`, bez `md`.
final class E2eDecrypted extends E2eDecryption {
  const E2eDecrypted(super.message);
}

/// Nie dało się odszyfrować: [message] ma pusty `msg` i nie ma treści do pokazania. Przy
/// [E2eFailureReason.waitingForKey], [E2eFailureReason.notReady] i
/// [E2eFailureReason.unknownKey] klient zgłosi ponowienie, gdy dostanie klucz.
final class E2eUndecryptable extends E2eDecryption {
  const E2eUndecryptable(super.message, this.reason);

  final E2eFailureReason reason;

  bool get retryable =>
      reason != E2eFailureReason.corrupted &&
      reason != E2eFailureReason.unsupported;
}

/// Pola treści, które w wiadomości szyfrowanej mogą pochodzić tylko z odszyfrowanego
/// `content`. Te same pola w jawnej części dołożył serwer (np. podgląd linku `urls`, plik o
/// zmyślonej nazwie, bloki z przyciskami): nie mogą wyglądać na treść od nadawcy.
const _contentFields = [
  'msg',
  'attachments',
  'md',
  'urls',
  'file',
  'files',
  'blocks',
];

Json _envelope(Json raw) =>
    {...raw}..removeWhere((k, _) => _contentFields.contains(k));

/// Wiadomość szyfrowana bez treści do pokazania: pusty `msg`, bez załączników, podglądów
/// linków i plików z jawnej części serwera.
Json undecryptableMessage(Json raw) => {
  ..._envelope(raw),
  'msg': '',
  'attachments': const <Object?>[],
};

/// Wiadomość z odszyfrowaną treścią; z jawnej części serwera zostają tylko metadane (autor,
/// czas, wątek, reakcje itd.).
Json decryptedMessage(Json raw, Json decrypted) {
  final clean = sanitizeDecrypted(decrypted);
  return {
    ..._envelope(raw),
    'attachments': const <Object?>[],
    ...clean,
    'e2e': 'done',
  }..remove('content');
}

/// Wzmianki do `e2eMentions` jak `MentionsParser` klienta web: najpierw usuwa linki
/// markdown, potem szuka `@nazwa` i `#nazwa` po początku linii, odstępie albo `>`.
///
/// [pattern] to `UTF8_User_Names_Validation`.
E2eMentions parseMentions(String text, {String pattern = '[0-9a-zA-Z-_.]+'}) {
  final stripped = text.replaceAll(RegExp(r'\[[^\]]*\]\([^)]+\)'), '');
  final users = RegExp(
    '(^|\\s|>)@($pattern(@($pattern))?(:([0-9a-zA-Z-_.]+))?)',
    multiLine: true,
  );
  final channels = RegExp(
    '(^|\\s|>)#($pattern(@($pattern))?)',
    multiLine: true,
  );
  return E2eMentions(
    userMentions: [
      for (final m in users.allMatches(stripped)) m.group(0)!.trim(),
    ],
    channelMentions: [
      for (final m in channels.allMatches(stripped)) m.group(0)!.trim(),
    ],
  );
}

/// Czy wiadomość jest szyfrowana (`t: "e2e"`).
bool isEncryptedMessage(Json raw) => raw['t'] == 'e2e';

/// Treść do odszyfrowania: `content` (v1 albo v2) albo najstarszy format v1 w `msg`.
E2eEncryptedContent? encryptedPayload(Json raw) {
  final content = raw['content'];
  if (content != null) return E2eEncryptedContent.fromJson(content);
  final msg = raw['msg'];
  if (msg is String && msg.isNotEmpty) {
    return E2eEncryptedContent(
      algorithm: E2eEncryptedContent.v1,
      ciphertext: msg,
    );
  }
  return null;
}
