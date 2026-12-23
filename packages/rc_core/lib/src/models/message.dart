import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/user.dart';

part 'message.freezed.dart';
part 'message.g.dart';

/// Stan wysyłki. Zna go tylko klient, serwer go nie podaje.
///
/// [waiting]: wysyłka nie doszła z powodu sieci; wiadomość czeka w kolejce i pójdzie po
/// połączeniu. Kolejność wartości jest zapisana w bazie, nowe tylko na końcu.
///
/// Blokada E2EE ([Message.sendBlock] różne od null) to osobny stan na tych samych wartościach:
/// [waiting] z blokadą przejściową (wiadomość pójdzie sama, zaszyfrowana, gdy przyjdzie klucz)
/// albo [failed] z blokadą, która wymaga decyzji użytkownika. Jawnie nie pójdzie nigdy.
enum DeliveryStatus { sent, pending, failed, waiting }

/// Stan wiadomości szyfrowanej end-to-end na tym urządzeniu. Zna go tylko klient: nie jest
/// czytany z JSON-a serwera, więc serwer nie może udawać wiadomości szyfrowanej. Kolejność
/// wartości jest zapisana w bazie, nowe tylko na końcu.
enum E2eMessageState {
  /// Odszyfrowana (treść pochodzi z szyfrogramu) albo, dla wiadomości wysyłanej z urządzenia,
  /// napisana w pokoju szyfrowanym: pójdzie wyłącznie zaszyfrowana.
  encrypted,

  /// Nieodszyfrowana: pokój nie ma jeszcze klucza. Odszyfruje się sama po jego otrzymaniu.
  waitingForKey,

  /// Nieodszyfrowana: klucze użytkownika nie są gotowe (np. czeka na hasło E2E).
  notReady,

  /// Nieodszyfrowana: nieznany (np. stary) klucz pokoju. Może przyjść później.
  unknownKey,

  /// Nieodszyfrowana: uszkodzone albo podrobione dane. Ponowienie nic nie da.
  corrupted,

  /// Nieodszyfrowana: nieznany algorytm.
  unsupported;

  /// Treści nie da się pokazać.
  bool get undecryptable => this != encrypted;

  /// Odszyfruje się sama, gdy przyjdą klucze.
  bool get retryable =>
      this == waitingForKey || this == notReady || this == unknownKey;
}

/// Dlaczego wiadomości w pokoju szyfrowanym nie da się wysłać ([Message.sendBlock]).
/// Kolejność wartości jest zapisana w bazie, nowe tylko na końcu.
enum E2eSendBlockReason {
  /// Klient nie zna jeszcze pokoju (lista pokoi nie przyszła).
  unknownRoom,

  /// Klucze użytkownika nie są gotowe (np. czeka na hasło E2E albo na start).
  notReady,

  /// Pokój nie ma jeszcze klucza (czeka na niego od innych członków).
  waitingForKey,

  /// Serwer nie pozwala szyfrować plików, a jawnych w pokoju szyfrowanym nie wysyłamy.
  filesDisabled,

  /// Wiadomość napisano w pokoju szyfrowanym, a teraz pokój jest nieszyfrowany (albo E2EE
  /// wyłączono). Jawnie dopiero po zgodzie użytkownika (`allowPlaintext`).
  encryptionDisabled;

  /// Blokada zniknie sama (przyjdzie pokój, klucze albo klucz pokoju): wiadomość ma
  /// [DeliveryStatus.waiting]. Pozostałe dają [DeliveryStatus.failed].
  bool get transient =>
      this == unknownRoom || this == notReady || this == waitingForKey;
}

/// Wiadomość w pokoju lub wątku.
@freezed
abstract class Message with _$Message {
  @RcDateConverter()
  const factory Message({
    @JsonKey(name: '_id') required String id,
    required String rid,
    @JsonKey(name: 'msg') @Default('') String text,
    required DateTime ts,
    @JsonKey(name: 'u') required UserRef author,
    @JsonKey(name: '_updatedAt') DateTime? updatedAt,

    /// Typ wiadomości systemowej, np. `uj`; zwykła wiadomość go nie ma.
    @JsonKey(name: 't') String? systemType,

    /// Nadana albo odebrana rola w wiadomościach `subscription-role-*`.
    String? role,

    /// Treść rozłożona przez serwer na drzewo. Brak oznacza, że trzeba pokazać [text].
    List<Object?>? md,
    @Default(<Attachment>[]) List<Attachment> attachments,
    @Default(<MessageFile>[]) List<MessageFile> files,

    /// Załączniki sprzed usunięcia plików przez serwer po terminie (`filesOnly`), zachowane
    /// przy włączonym archiwum: aplikacja pokazuje je, gdy ma kopie plików. Tylko od klienta:
    /// baza nigdy nie bierze tego pola z serwera.
    @JsonKey(name: '_prunedAttachments') List<Attachment>? prunedAttachments,
    @Default(<UrlPreview>[]) List<UrlPreview> urls,
    @Default(<UserRef>[]) List<UserRef> mentions,
    @Default(<ChannelRef>[]) List<ChannelRef> channels,

    /// Klucz to kod emoji z dwukropkami, np. `:thumbsup:`.
    @Default(<String, Reaction>{}) Map<String, Reaction> reactions,

    /// Bloki UiKit w surowej postaci.
    List<Object?>? blocks,

    /// Wątek, do którego należy odpowiedź.
    @JsonKey(name: 'tmid') String? threadId,
    @JsonKey(name: 'tshow') @Default(false) bool showInChannel,
    @JsonKey(name: 'tcount') @Default(0) int threadCount,
    @JsonKey(name: 'tlm') DateTime? threadLastReplyAt,
    @JsonKey(name: 'replies')
    @Default(<String>[])
    List<String> threadParticipants,

    /// Dyskusja utworzona z tej wiadomości.
    @JsonKey(name: 'drid') String? discussionId,
    @JsonKey(name: 'dcount') @Default(0) int discussionCount,
    @JsonKey(name: 'dlm') DateTime? discussionLastMessageAt,
    @Default(false) bool pinned,
    @Default(<UserRef>[]) List<UserRef> starred,
    DateTime? editedAt,
    UserRef? editedBy,
    @Default(true) bool groupable,
    String? alias,
    String? avatar,
    String? emoji,
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(DeliveryStatus.sent)
    DeliveryStatus delivery,

    /// Szyfrogram wiadomości E2EE (`content`: `algorithm`, `kid`, `iv`, `ciphertext`). Zostaje
    /// także po odszyfrowaniu: ta sama treść z serwera nie musi być odszyfrowywana drugi raz.
    @JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? e2eContent,

    /// Stan szyfrowania na tym urządzeniu; null dla zwykłej wiadomości. Tylko od klienta.
    @JsonKey(includeFromJson: false, includeToJson: false) E2eMessageState? e2e,

    /// Powód blokady wysyłki w pokoju szyfrowanym (patrz [DeliveryStatus]); null bez blokady.
    /// Tylko od klienta.
    @JsonKey(includeFromJson: false, includeToJson: false)
    E2eSendBlockReason? sendBlock,

    /// Kiedy serwer usunął wiadomość po terminie przechowywania, a lokalne archiwum ją
    /// zachowało; null dla wiadomości, która jest na serwerze. Tylko od klienta.
    @JsonKey(includeFromJson: false, includeToJson: false) DateTime? archivedAt,
  }) = _Message;

  const Message._();

  factory Message.fromJson(Json json) => _$MessageFromJson(json);

  bool get isSystem => systemType != null && systemType != 'e2e';

  /// Wiadomość szyfrowana prosto z serwera, jeszcze nieprzetworzona przez klienta E2EE
  /// (`t: "e2e"` albo przypięcie wiadomości szyfrowanej).
  bool get needsDecryption =>
      e2e == null &&
      (systemType == 'e2e' || systemType == 'message_pinned_e2e');

  /// Treści wiadomości szyfrowanej nie da się pokazać ([E2eMessageState.undecryptable]).
  bool get isUndecryptable => e2e?.undecryptable ?? false;
  bool get isEdited => editedAt != null;
  bool get isThreadReply => threadId != null;
}

/// Reakcja: kto użył danego emoji.
@freezed
abstract class Reaction with _$Reaction {
  const factory Reaction({@Default(<String>[]) List<String> usernames}) =
      _Reaction;

  factory Reaction.fromJson(Json json) => _$ReactionFromJson(json);
}

/// Pokój wspomniany w treści. [id] bywa pusty dla pokoi niewidocznych dla czytającego.
@freezed
abstract class ChannelRef with _$ChannelRef {
  const factory ChannelRef({
    @JsonKey(name: '_id') String? id,
    String? name,
    @JsonKey(name: 'fname') String? friendlyName,
  }) = _ChannelRef;

  factory ChannelRef.fromJson(Json json) => _$ChannelRefFromJson(json);
}

/// Plik wysłany z wiadomością.
@freezed
abstract class MessageFile with _$MessageFile {
  const factory MessageFile({
    @JsonKey(name: '_id') required String id,
    @Default('') String name,
    @JsonKey(name: 'type') String? mimeType,
    int? size,
  }) = _MessageFile;

  factory MessageFile.fromJson(Json json) => _$MessageFileFromJson(json);
}

/// Podgląd linku. [meta] zawiera m.in. `ogTitle` i `ogImage`.
@freezed
abstract class UrlPreview with _$UrlPreview {
  const factory UrlPreview({
    @Default('') String url,
    @JsonKey(fromJson: _metaFromJson) @Default(<String, Object?>{}) Json meta,
    @Default(false) bool ignoreParse,
  }) = _UrlPreview;

  factory UrlPreview.fromJson(Json json) => _$UrlPreviewFromJson(json);
}

Json _metaFromJson(Object? value) => value is Json ? value : const {};

/// Załącznik: plik, obraz, dźwięk, wideo, cytat albo karta z integracji.
///
/// Adresy zaczynające się od `/` są względne wobec serwera i wymagają uwierzytelnienia.
@freezed
abstract class Attachment with _$Attachment {
  @RcDateConverter()
  const factory Attachment({
    String? type,
    String? title,
    @JsonKey(name: 'title_link') String? titleLink,
    String? text,
    List<Object?>? md,
    String? description,
    List<Object?>? descriptionMd,
    String? color,
    @Default(false) bool collapsed,
    String? fileId,
    String? format,
    int? size,
    @JsonKey(name: 'image_url') String? imageUrl,
    @JsonKey(name: 'image_type') String? imageType,
    @JsonKey(name: 'image_size') int? imageSize,
    @JsonKey(name: 'image_alt') String? imageAlt,

    /// Mały podgląd JPEG w base64.
    @JsonKey(name: 'image_preview') String? imagePreview,
    @JsonKey(name: 'image_dimensions') ImageDimensions? imageDimensions,
    @JsonKey(name: 'audio_url') String? audioUrl,
    @JsonKey(name: 'audio_type') String? audioType,
    @JsonKey(name: 'video_url') String? videoUrl,
    @JsonKey(name: 'video_type') String? videoType,
    @JsonKey(name: 'thumb_url') String? thumbUrl,
    @JsonKey(name: 'author_name') String? authorName,
    @JsonKey(name: 'author_icon') String? authorIcon,
    @JsonKey(name: 'author_link') String? authorLink,

    /// Odnośnik do cytowanej wiadomości. Jego obecność oznacza cytat.
    @JsonKey(name: 'message_link') String? messageLink,
    DateTime? ts,
    @Default(<Attachment>[]) List<Attachment> attachments,
    @Default(<Object?>[]) List<Object?> fields,
    @Default(<Object?>[]) List<Object?> actions,

    /// Szyfrogram tekstu przypiętej wiadomości szyfrowanej (`message_pinned_e2e`).
    @JsonKey(name: 'content', fromJson: jsonObjectOrNull) Json? e2eContent,

    /// Klucz pliku szyfrowanego (`{key: JWK, iv}`) z odszyfrowanej treści wiadomości.
    @JsonKey(fromJson: jsonObjectOrNull) Json? encryption,

    /// Skróty jawnego pliku szyfrowanego (`{sha256}`).
    @JsonKey(fromJson: jsonObjectOrNull) Json? hashes,
  }) = _Attachment;

  const Attachment._();

  factory Attachment.fromJson(Json json) => _$AttachmentFromJson(json);

  bool get isQuote => messageLink != null;
}

@freezed
abstract class ImageDimensions with _$ImageDimensions {
  const factory ImageDimensions({
    required double width,
    required double height,
  }) = _ImageDimensions;

  factory ImageDimensions.fromJson(Json json) =>
      _$ImageDimensionsFromJson(json);
}
