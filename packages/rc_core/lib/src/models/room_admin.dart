import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/user.dart';

// Modele operacji na pokojach (zadanie f4-pokoje): tworzenie, członkowie, role, pliki,
// ustawienia i powiadomienia pokoju.

/// Kody błędów serwera przy operacjach na pokojach (pole `code` w `RcApiException` albo
/// `RcForbiddenException`).
abstract final class RoomErrorCodes {
  /// Ostatni właściciel nie może opuścić pokoju (`rooms.leave`).
  static const lastOwner = 'error-you-are-last-owner';

  /// Nazwa zajęta przez inny pokój (`channels.create`, `rooms.saveRoomSettings`).
  static const duplicateName = 'error-duplicate-channel-name';

  /// Nazwa zajęta przez zarchiwizowany pokój (tworzenie, zmiana nazwy).
  static const archivedDuplicateName = 'error-archived-duplicate-name';

  /// Zmiana nazwy na nazwę użytkownika albo zespołu (`rooms.saveRoomSettings`).
  static const duplicateHandle = 'error-duplicate-handle';

  /// Nazwa niezgodna z `UTF8_Channel_Names_Validation`.
  static const invalidName = 'error-invalid-room-name';

  /// Dołączenie wymaga hasła, a go nie podano.
  static const joinCodeRequired = 'error-code-required';

  /// Złe hasło pokoju.
  static const joinCodeInvalid = 'error-code-invalid';

  /// Pokój już ukryty (`rooms.hide`): stan docelowy, nie błąd.
  static const alreadyHidden = 'error-room-already-hidden';

  /// Użytkownik ma już tę rolę (`channels.addOwner` itd.).
  static const alreadyOwner = 'error-user-already-owner';
  static const alreadyModerator = 'error-user-already-moderator';
  static const alreadyLeader = 'error-user-already-leader';

  /// Użytkownik nie ma tej roli (`channels.removeOwner` itd.).
  static const notOwner = 'error-user-not-owner';
  static const notModerator = 'error-user-not-moderator';
  static const notLeader = 'error-user-not-leader';

  /// Odebranie właściciela ostatniemu właścicielowi.
  static const removeLastOwner = 'error-remove-last-owner';

  /// Zmiana niedozwolona (np. `readOnly` w pokoju broadcast, brak `edit-room`).
  static const actionNotAllowed = 'error-action-not-allowed';
}

/// Nowy kanał albo grupa prywatna (`channels.create` / `groups.create`).
@immutable
final class CreateRoomRequest {
  const CreateRoomRequest({
    required this.name,
    this.private = false,
    this.readOnly = false,
    this.broadcast = false,
    this.encrypted = false,
    this.members = const [],
    this.topic,
    this.team = false,
  });

  final String name;

  /// Grupa prywatna (`p`) zamiast kanału (`c`).
  final bool private;
  final bool readOnly;

  /// Tylko właściciele piszą, reszta odpowiada prywatnie. Serwer wymusza wtedy [readOnly].
  final bool broadcast;

  /// Szyfrowanie E2EE; tylko dla grup prywatnych i serwera z włączonym E2EE.
  final bool encrypted;

  /// Loginy zapraszanych osób (bez siebie).
  final List<String> members;

  /// Temat; pusty albo null go pomija.
  final String? topic;

  /// Zespół (`teams.create`) z głównym pokojem tego typu zamiast zwykłego pokoju.
  final bool team;

  @override
  bool operator ==(Object other) =>
      other is CreateRoomRequest &&
      other.name == name &&
      other.private == private &&
      other.readOnly == readOnly &&
      other.broadcast == broadcast &&
      other.encrypted == encrypted &&
      _listEquals(other.members, members) &&
      other.topic == topic &&
      other.team == team;

  @override
  int get hashCode => Object.hash(
    name,
    private,
    readOnly,
    broadcast,
    encrypted,
    Object.hashAll(members),
    topic,
    team,
  );

  @override
  String toString() =>
      'CreateRoomRequest($name, prywatny: $private, ro: $readOnly, '
      'broadcast: $broadcast, członkowie: ${members.length}, zespół: $team)';
}

/// Rola w pokoju (`subscription.roles`).
enum RoomRole {
  owner,
  moderator,
  leader;

  /// Nazwa roli na serwerze.
  String get id => name;

  static RoomRole? fromId(String id) => switch (id) {
    'owner' => owner,
    'moderator' => moderator,
    'leader' => leader,
    _ => null,
  };
}

/// Który członek pokoju pokazać według obecności.
enum MemberStatusFilter {
  /// Wszyscy członkowie.
  all,

  /// Dostępni: `online`, `away` i `busy` (jak „Online” w oryginale).
  online;

  /// Wartości parametru `status[]`; puste: bez filtra.
  List<String> get statuses => switch (this) {
    all => const [],
    online => const ['online', 'away', 'busy'],
  };
}

/// Członek pokoju z `rooms.membersOrderedByRole` (albo `im.members`).
@immutable
final class RoomMember {
  const RoomMember({
    required this.user,
    this.status = UserPresence.offline,
    this.roles = const [],
    this.statusText,
  });

  factory RoomMember.fromJson(Json json) {
    final subscription = json['subscription'];
    final roles =
        json['roles'] ?? (subscription is Json ? subscription['roles'] : null);
    return RoomMember(
      user: UserRef(
        id: json['_id']! as String,
        username: json['username'] as String?,
        name: json['name'] as String?,
      ),
      status: presenceFromName(json['status']),
      roles: [
        if (roles is List<Object?>)
          for (final role in roles)
            if (role is String) role,
      ],
      statusText: switch (json['statusText']) {
        final String text when text.isNotEmpty => text,
        _ => null,
      },
    );
  }

  final UserRef user;
  final UserPresence status;

  /// Role w pokoju, np. `owner`, `moderator`, `leader` (nieznane też zostają).
  final List<String> roles;
  final String? statusText;

  String get id => user.id;

  bool hasRole(RoomRole role) => roles.contains(role.id);

  RoomMember copyWith({List<String>? roles, UserPresence? status}) =>
      RoomMember(
        user: user,
        status: status ?? this.status,
        roles: roles ?? this.roles,
        statusText: statusText,
      );

  @override
  bool operator ==(Object other) =>
      other is RoomMember &&
      other.user == user &&
      other.status == status &&
      _listEquals(other.roles, roles) &&
      other.statusText == statusText;

  @override
  int get hashCode =>
      Object.hash(user, status, Object.hashAll(roles), statusText);

  @override
  String toString() => 'RoomMember(${user.username}, $status, $roles)';
}

/// Strona członków: członkowie i łączna liczba pasujących.
typedef MemberPage = ({List<RoomMember> members, int total});

/// Plik wgrany do pokoju (`channels.files`, `groups.files`, `im.files`).
@immutable
final class RoomFile {
  const RoomFile({
    required this.id,
    required this.name,
    this.size = 0,
    this.type,
    this.url,
    this.uploadedAt,
    this.user,
    this.description,
  });

  factory RoomFile.fromJson(Json json) {
    final user = json['user'];
    return RoomFile(
      id: json['_id']! as String,
      name: json['name'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      type: json['type'] as String?,
      url: json['url'] as String?,
      uploadedAt: parseRcDate(json['uploadedAt']),
      user: user is Json && user['_id'] is String
          ? UserRef.fromJson(user)
          : switch (json['userId']) {
              final String id => UserRef(id: id),
              _ => null,
            },
      description: json['description'] as String?,
    );
  }

  final String id;
  final String name;

  /// Rozmiar w bajtach.
  final int size;

  /// Typ MIME, np. `image/png`.
  final String? type;

  /// Ścieżka pliku na serwerze (`/file-upload/…`), względna albo pełna.
  final String? url;
  final DateTime? uploadedAt;

  /// Kto wgrał.
  final UserRef? user;
  final String? description;

  bool get isImage => type?.startsWith('image/') ?? false;

  @override
  bool operator ==(Object other) =>
      other is RoomFile &&
      other.id == id &&
      other.name == name &&
      other.size == size &&
      other.type == type &&
      other.url == url &&
      other.uploadedAt == uploadedAt &&
      other.user == user &&
      other.description == description;

  @override
  int get hashCode =>
      Object.hash(id, name, size, type, url, uploadedAt, user, description);

  @override
  String toString() => 'RoomFile($id, $name, $type, $size B)';
}

/// Strona plików pokoju, od najnowszego.
typedef FilePage = ({List<RoomFile> files, int total});

/// Rodzaj plików do pokazania (`typeGroup`).
enum RoomFileType {
  all,
  image,
  video,
  audio,
  text,
  application;

  /// Wartość `typeGroup`; null: bez filtra.
  String? get typeGroup => this == all ? null : name;
}

/// Zmiana ustawień pokoju (`rooms.saveRoomSettings`). Null: bez zmiany.
///
/// Serwer zapisuje wszystko albo nic: jedna niedozwolona zmiana (np. [readOnly] w pokoju
/// broadcast) odrzuca całe żądanie.
@immutable
final class RoomSettingsChange {
  const RoomSettingsChange({
    this.name,
    this.topic,
    this.announcement,
    this.description,
    this.readOnly,
    this.reactWhenReadOnly,
    this.private,
    this.joinCode,
    this.encrypted,
    this.avatar,
  });

  final String? name;
  final String? topic;
  final String? announcement;
  final String? description;
  final bool? readOnly;
  final bool? reactWhenReadOnly;

  /// Zmiana typu: grupa prywatna albo kanał.
  final bool? private;

  /// Hasło dołączenia; pusty napis je usuwa.
  final String? joinCode;
  final bool? encrypted;

  /// Nowy awatar jako adres `data:` obrazka; pusty napis przywraca domyślny.
  final String? avatar;

  bool get isEmpty =>
      name == null &&
      topic == null &&
      announcement == null &&
      description == null &&
      readOnly == null &&
      reactWhenReadOnly == null &&
      private == null &&
      joinCode == null &&
      encrypted == null &&
      avatar == null;

  /// Pola żądania `rooms.saveRoomSettings` (bez `rid`).
  Json toJson() => {
    'roomName': ?name,
    'roomTopic': ?topic,
    'roomAnnouncement': ?announcement,
    'roomDescription': ?description,
    'readOnly': ?readOnly,
    'reactWhenReadOnly': ?reactWhenReadOnly,
    if (private != null) 'roomType': private! ? 'p' : 'c',
    'joinCode': ?joinCode,
    'encrypted': ?encrypted,
    if (avatar != null) 'roomAvatar': avatar!.isEmpty ? null : avatar,
  };

  @override
  bool operator ==(Object other) =>
      other is RoomSettingsChange &&
      other.name == name &&
      other.topic == topic &&
      other.announcement == announcement &&
      other.description == description &&
      other.readOnly == readOnly &&
      other.reactWhenReadOnly == reactWhenReadOnly &&
      other.private == private &&
      other.joinCode == joinCode &&
      other.encrypted == encrypted &&
      other.avatar == avatar;

  @override
  int get hashCode => Object.hash(
    name,
    topic,
    announcement,
    description,
    readOnly,
    reactWhenReadOnly,
    private,
    joinCode,
    encrypted,
    avatar,
  );

  // Bez treści awatara: to cały obraz.
  @override
  String toString() =>
      'RoomSettingsChange(${{...toJson(), if (avatar != null) 'roomAvatar': '${avatar!.length} znaków'}})';
}

/// Poziom powiadomień (pulpit, push, e-mail).
enum NotificationLevel {
  /// Według preferencji użytkownika (w pokoju) albo ustawienia serwera (w preferencjach).
  byDefault('default'),
  all('all'),
  mentions('mentions'),
  nothing('nothing');

  const NotificationLevel(this.value);

  /// Wartość na serwerze.
  final String value;

  /// Nieznana albo brakująca wartość: [byDefault].
  static NotificationLevel parse(Object? value) => switch (value) {
    'all' => all,
    'mentions' => mentions,
    'nothing' => nothing,
    _ => byDefault,
  };
}

/// Powiadomienia jednego pokoju (`rooms.saveNotification`), odczytane z subskrypcji.
@immutable
final class RoomNotificationSettings {
  const RoomNotificationSettings({
    this.disableNotifications = false,
    this.muteGroupMentions = false,
    this.hideUnreadStatus = false,
    this.hideMentionStatus = false,
    this.desktop = NotificationLevel.byDefault,
    this.mobile = NotificationLevel.byDefault,
    this.email = NotificationLevel.byDefault,
    this.sound,
  });

  /// Ustawienia zapisane w subskrypcji.
  factory RoomNotificationSettings.of(Subscription subscription) =>
      RoomNotificationSettings(
        disableNotifications: subscription.disableNotifications,
        muteGroupMentions: subscription.muteGroupMentions,
        hideUnreadStatus: subscription.hideUnreadStatus,
        hideMentionStatus: subscription.hideMentionStatus,
        desktop: NotificationLevel.parse(subscription.desktopNotifications),
        mobile: NotificationLevel.parse(subscription.mobilePushNotifications),
        email: NotificationLevel.parse(subscription.emailNotifications),
        sound: switch (subscription.audioNotificationValue) {
          final String value when value.isNotEmpty && value != 'default' =>
            value,
          _ => null,
        },
      );

  /// Subskrypcja z tymi ustawieniami (jak zapisze je serwer: `default` usuwa pole).
  Subscription applyTo(Subscription subscription) => subscription.copyWith(
    disableNotifications: disableNotifications,
    muteGroupMentions: muteGroupMentions,
    hideUnreadStatus: hideUnreadStatus,
    hideMentionStatus: hideMentionStatus,
    desktopNotifications: desktop == NotificationLevel.byDefault
        ? null
        : desktop.value,
    mobilePushNotifications: mobile == NotificationLevel.byDefault
        ? null
        : mobile.value,
    emailNotifications: email == NotificationLevel.byDefault
        ? null
        : email.value,
    audioNotificationValue: sound,
  );

  /// Wyciszenie pokoju.
  final bool disableNotifications;
  final bool muteGroupMentions;

  /// Bez wyróżnienia nieprzeczytanych na liście.
  final bool hideUnreadStatus;

  /// Bez licznika wzmianek na liście.
  final bool hideMentionStatus;
  final NotificationLevel desktop;
  final NotificationLevel mobile;
  final NotificationLevel email;

  /// Id dźwięku (`chime`, …), `none` albo null: według preferencji.
  final String? sound;

  /// Wartości `notifications` żądania: serwer przyjmuje wyłącznie napisy (`"0"`/`"1"`).
  Json toJson() => {
    'disableNotifications': disableNotifications ? '1' : '0',
    'muteGroupMentions': muteGroupMentions ? '1' : '0',
    'hideUnreadStatus': hideUnreadStatus ? '1' : '0',
    'hideMentionStatus': hideMentionStatus ? '1' : '0',
    'desktopNotifications': desktop.value,
    'mobilePushNotifications': mobile.value,
    'emailNotifications': email.value,
    'audioNotificationValue': sound ?? 'default',
  };

  RoomNotificationSettings copyWith({
    bool? disableNotifications,
    bool? muteGroupMentions,
    bool? hideUnreadStatus,
    bool? hideMentionStatus,
    NotificationLevel? desktop,
    NotificationLevel? mobile,
    NotificationLevel? email,
    String? Function()? sound,
  }) => RoomNotificationSettings(
    disableNotifications: disableNotifications ?? this.disableNotifications,
    muteGroupMentions: muteGroupMentions ?? this.muteGroupMentions,
    hideUnreadStatus: hideUnreadStatus ?? this.hideUnreadStatus,
    hideMentionStatus: hideMentionStatus ?? this.hideMentionStatus,
    desktop: desktop ?? this.desktop,
    mobile: mobile ?? this.mobile,
    email: email ?? this.email,
    sound: sound != null ? sound() : this.sound,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomNotificationSettings &&
      other.disableNotifications == disableNotifications &&
      other.muteGroupMentions == muteGroupMentions &&
      other.hideUnreadStatus == hideUnreadStatus &&
      other.hideMentionStatus == hideMentionStatus &&
      other.desktop == desktop &&
      other.mobile == mobile &&
      other.email == email &&
      other.sound == sound;

  @override
  int get hashCode => Object.hash(
    disableNotifications,
    muteGroupMentions,
    hideUnreadStatus,
    hideMentionStatus,
    desktop,
    mobile,
    email,
    sound,
  );

  @override
  String toString() => 'RoomNotificationSettings(${toJson()})';
}

/// Obecność z nazwy statusu serwera; nieznana to [UserPresence.offline].
UserPresence presenceFromName(Object? status) => switch (status) {
  'online' => UserPresence.online,
  'away' => UserPresence.away,
  'busy' => UserPresence.busy,
  _ => UserPresence.offline,
};

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
