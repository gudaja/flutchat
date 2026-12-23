import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/user.dart';

part 'room.freezed.dart';
part 'room.g.dart';

/// Rodzaj pokoju (pole `t`).
enum RoomType {
  @JsonValue('c')
  channel,
  @JsonValue('p')
  privateGroup,
  @JsonValue('d')
  direct,
  @JsonValue('l')
  omnichannel,
  unknown,
}

/// Pokój z `rooms.get` i strumienia `rooms-changed`.
@freezed
abstract class Room with _$Room {
  @RcDateConverter()
  const factory Room({
    @JsonKey(name: '_id') required String id,
    @JsonKey(name: 't', unknownEnumValue: RoomType.unknown)
    required RoomType type,
    String? name,
    @JsonKey(name: 'fname') String? friendlyName,
    @JsonKey(name: 'u') UserRef? creator,
    String? topic,
    String? announcement,
    String? description,
    @Default(0) int usersCount,
    @JsonKey(name: 'ro') @Default(false) bool readOnly,
    @Default(false) bool reactWhenReadOnly,
    @Default(false) bool archived,
    @Default(false) bool broadcast,
    @Default(false) bool encrypted,
    @Default(<String>[]) List<String> muted,

    /// Mogą pisać w pokoju tylko do odczytu (`unmuted`).
    @Default(<String>[]) List<String> unmuted,

    /// Dołączenie wymaga hasła (`joinCodeRequired`, tylko w `rooms.info`).
    @Default(false) bool joinCodeRequired,

    /// Pokój nadrzędny, jeśli to dyskusja.
    @JsonKey(name: 'prid') String? parentRoomId,
    String? teamId,
    @Default(false) bool teamMain,
    String? avatarETag,

    /// Uczestnicy rozmowy bezpośredniej.
    @Default(<String>[]) List<String> uids,
    @Default(<String>[]) List<String> usernames,
    Message? lastMessage,
    @JsonKey(name: 'lm') DateTime? lastMessageAt,
    @JsonKey(name: '_updatedAt') DateTime? updatedAt,

    /// Id bieżącego klucza pokoju szyfrowanego end-to-end; null, dopóki nikt go nie utworzył.
    String? e2eKeyId,

    /// Członkowie czekający na klucz pokoju (`{userId, ts}`), w postaci z serwera.
    @JsonKey(name: 'usersWaitingForE2EKeys', fromJson: jsonObjectList)
    @Default(<Json>[])
    List<Json> usersWaitingForE2eKeys,

    /// Własna polityka przechowywania pokoju w postaci z serwera (patrz `RetentionPolicy`).
    @JsonKey(fromJson: jsonObjectOrNull) Json? retention,
  }) = _Room;

  factory Room.fromJson(Json json) => _$RoomFromJson(json);
}

/// Udział zalogowanego użytkownika w pokoju (`subscriptions.get`).
@freezed
abstract class Subscription with _$Subscription {
  @RcDateConverter()
  const factory Subscription({
    @JsonKey(name: '_id') required String id,
    required String rid,
    @JsonKey(name: 't', unknownEnumValue: RoomType.unknown)
    required RoomType type,
    @Default('') String name,
    @JsonKey(name: 'fname') String? friendlyName,

    /// Fałsz oznacza pokój ukryty na liście.
    @Default(true) bool open,

    /// Są nowe wiadomości, nawet jeśli [unread] wynosi zero.
    @Default(false) bool alert,
    @Default(0) int unread,
    @Default(0) int userMentions,
    @Default(0) int groupMentions,

    /// Wątki z nieprzeczytanymi odpowiedziami (id wiadomości początkowych).
    @JsonKey(name: 'tunread') @Default(<String>[]) List<String> unreadThreads,

    /// Wątki z nieprzeczytaną wzmianką o mnie (`tunreadUser`).
    @JsonKey(name: 'tunreadUser')
    @Default(<String>[])
    List<String> unreadThreadMentions,

    /// Wątki z nieprzeczytaną wzmianką grupową, np. `@here` (`tunreadGroup`).
    @JsonKey(name: 'tunreadGroup')
    @Default(<String>[])
    List<String> unreadThreadGroupMentions,
    @JsonKey(name: 'f') @Default(false) bool favorite,
    @Default(<String>[]) List<String> roles,
    @Default(false) bool hideUnreadStatus,
    @Default(false) bool hideMentionStatus,
    @Default(false) bool disableNotifications,

    /// Bez powiadomień o wzmiankach grupowych (`@all`, `@here`).
    @Default(false) bool muteGroupMentions,

    /// Powiadomienia na pulpicie w tym pokoju: `all`, `mentions`, `nothing`; null to
    /// preferencja użytkownika.
    String? desktopNotifications,

    /// Powiadomienia push: jak [desktopNotifications].
    String? mobilePushNotifications,

    /// Powiadomienia e-mail: jak [desktopNotifications].
    String? emailNotifications,

    /// Dźwięk powiadomienia w tym pokoju (id dźwięku, `none` albo null: preferencja).
    String? audioNotificationValue,
    @Default(false) bool archived,

    /// Użytkownicy, których wiadomości ukrywam w tym pokoju (`ignored`, id).
    @Default(<String>[]) List<String> ignored,
    @Default(false) bool blocked,
    @Default(false) bool blocker,
    @JsonKey(name: 'ts') DateTime? joinedAt,
    @JsonKey(name: 'ls') DateTime? lastSeen,
    @JsonKey(name: 'lr') DateTime? lastReply,
    @JsonKey(name: '_updatedAt') DateTime? updatedAt,

    /// Mój klucz pokoju zaszyfrowany moim kluczem publicznym (`E2EKey`); prywatnego klucza
    /// tu nie ma.
    @JsonKey(name: 'E2EKey') String? e2eKey,

    /// Klucz pokoju zaproponowany przez innego członka (`E2ESuggestedKey`).
    @JsonKey(name: 'E2ESuggestedKey') String? e2eSuggestedKey,

    /// Stare klucze pokoju po rotacji (`{e2eKeyId, E2EKey, ts}`), w postaci z serwera.
    @JsonKey(fromJson: jsonObjectList)
    @Default(<Json>[])
    List<Json> oldRoomKeys,

    /// Stare klucze zaproponowane przez innego członka, jak [oldRoomKeys].
    @JsonKey(fromJson: jsonObjectList)
    @Default(<Json>[])
    List<Json> suggestedOldRoomKeys,

    /// Status udziału (`status`): [SubscriptionStatus.invited] to zaproszenie czekające na
    /// odpowiedź (RL-15), null to zwykły członek.
    String? status,

    /// Kto zaprosił (`inviter`), przy zaproszeniu.
    UserRef? inviter,

    /// Szkic wiadomości zapisany na serwerze (`rooms.saveDraft`), np. z innego urządzenia.
    String? draft,

    /// Szkice w wątkach pokoju: id wątku → tekst (`threadDrafts`).
    @Default(<String, String>{}) Map<String, String> threadDrafts,
  }) = _Subscription;

  factory Subscription.fromJson(Json json) => _$SubscriptionFromJson(json);
}

/// Wartości [Subscription.status] z serwera (`SubscriptionStatus` w `core-typings`).
abstract final class SubscriptionStatus {
  /// Zaproszenie czeka na przyjęcie. W Rocket.Chat 9.1 powstaje tylko przy federacji
  /// (Matrix): pokój albo rozmowa utworzone przez kogoś z innego serwera.
  static const invited = 'INVITED';
  static const banned = 'BANNED';
}

/// Zaproszenie do pokoju, jak `isInviteSubscription` w oryginale: status `INVITED`
/// i znany zapraszający.
extension SubscriptionInvite on Subscription {
  bool get isInvite => status == SubscriptionStatus.invited && inviter != null;
}

/// Pozycja listy pokoi: subskrypcja połączona z pokojem.
@freezed
abstract class RoomEntry with _$RoomEntry {
  const factory RoomEntry({required Subscription subscription, Room? room}) =
      _RoomEntry;

  const RoomEntry._();

  String get rid => subscription.rid;
  RoomType get type => subscription.type;

  /// Tytuł pokoju. Rozmowy bezpośrednie pokazują nazwisko tylko przy `UI_Use_Real_Name`,
  /// pozostałe zawsze nazwę przyjazną (dyskusje mają losowe `name`).
  String title({required bool useRealName}) {
    final friendly = subscription.friendlyName ?? '';
    return friendly.isEmpty || (type == RoomType.direct && !useRealName)
        ? subscription.name
        : friendly;
  }

  bool get hasUnread =>
      !subscription.hideUnreadStatus &&
      (subscription.alert ||
          subscription.unread > 0 ||
          subscription.unreadThreads.isNotEmpty);

  bool get hasMention =>
      !subscription.hideMentionStatus &&
      (subscription.userMentions > 0 || subscription.groupMentions > 0);

  /// Czy wątek [threadId] ma nieprzeczytane odpowiedzi.
  bool isThreadUnread(String threadId) =>
      subscription.unreadThreads.contains(threadId);

  /// Czy w wątku [threadId] jest nieprzeczytana wzmianka o mnie albo grupowa.
  bool isThreadMentioned(String threadId) =>
      subscription.unreadThreadMentions.contains(threadId) ||
      subscription.unreadThreadGroupMentions.contains(threadId);

  /// Czas do sortowania według aktywności.
  DateTime get activityAt {
    final base =
        room?.lastMessageAt ??
        subscription.joinedAt ??
        subscription.updatedAt ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final reply = subscription.lastReply;
    return reply != null && reply.isAfter(base) ? reply : base;
  }
}
