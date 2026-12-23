import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Uprawnienia serwera do zarządzania pokojami (domyślne role w komentarzach, research/01 §7.3).
abstract final class RoomPermissionIds {
  /// Nazwa, temat, opis, ogłoszenie, hasło (admin, owner, moderator).
  static const editRoom = 'edit-room';

  /// Tylko do odczytu (admin, owner).
  static const setReadOnly = 'set-readonly';

  /// Reakcje w pokoju tylko do odczytu (admin, owner).
  static const setReactWhenReadOnly = 'set-react-when-readonly';
  static const archiveRoom = 'archive-room';
  static const unarchiveRoom = 'unarchive-room';
  static const deleteChannel = 'delete-c';
  static const deleteGroup = 'delete-p';

  /// Role w pokoju (admin, owner).
  static const setOwner = 'set-owner';
  static const setModerator = 'set-moderator';
  static const setLeader = 'set-leader';

  /// Usunięcie członka (admin, owner, moderator).
  static const removeUser = 'remove-user';

  /// Dodanie członka do pokoju, do którego należę (admin, owner, moderator).
  static const addUserToJoinedRoom = 'add-user-to-joined-room';

  /// Dodanie członka do dowolnego kanału albo grupy (admin).
  static const addUserToAnyChannel = 'add-user-to-any-c-room';
  static const addUserToAnyGroup = 'add-user-to-any-p-room';

  /// Lista członków pokoju broadcast (admin, owner, moderator).
  static const viewBroadcastMemberList = 'view-broadcast-member-list';

  /// Tworzenie kanału i grupy (admin, user, bot, app); także zmiana typu pokoju.
  static const createChannel = 'create-c';
  static const createGroup = 'create-p';

  /// Zmiana typu kanału w zespole (w zakresie głównego pokoju zespołu).
  static const createTeamChannel = 'create-team-channel';
  static const createTeamGroup = 'create-team-group';

  /// Usunięcie kanału z zespołu (w zakresie głównego pokoju zespołu).
  static const deleteTeam = 'delete-team';
  static const deleteTeamChannel = 'delete-team-channel';
  static const deleteTeamGroup = 'delete-team-group';

  /// Opuszczenie kanału i grupy (admin, user, bot, anonymous, app).
  static const leaveChannel = 'leave-c';
  static const leaveGroup = 'leave-p';

  /// Podgląd kanału bez członkostwa (admin, user).
  static const previewChannel = 'preview-c-room';

  /// Dołączenie bez hasła pokoju (admin, bot, app).
  static const joinWithoutJoinCode = 'join-without-join-code';

  /// Wyciszenie i ban członka (admin, owner, moderator).
  static const muteUser = 'mute-user';
  static const banUser = 'ban-user';

  /// Link zaproszenia do pokoju (admin, owner, moderator).
  static const createInviteLinks = 'create-invite-links';

  /// Zespół i dyskusja (tworzenie).
  static const createTeam = 'create-team';

  /// Zespoły (f11-zespoly), w zakresie głównego pokoju zespołu.
  static const moveRoomToTeam = 'move-room-to-team';
  static const editTeamChannel = 'edit-team-channel';
  static const removeTeamChannel = 'remove-team-channel';
  static const convertTeam = 'convert-team';
  static const editTeamMember = 'edit-team-member';
  static const viewAllTeamChannels = 'view-all-team-channels';
  static const startDiscussion = 'start-discussion';
  static const startDiscussionOtherUser = 'start-discussion-other-user';
}

/// Ustawienia serwera dotyczące pokoi.
@immutable
final class RoomAdminSettings {
  const RoomAdminSettings({
    this.favoritesEnabled = true,
    this.e2eEnabled = false,
    this.statusMessageChange = true,
  });

  factory RoomAdminSettings.from(ServerSettings settings) => RoomAdminSettings(
    favoritesEnabled: settings.flag('Favorite_Rooms', orElse: true),
    e2eEnabled: settings.flag('E2E_Enable'),
    statusMessageChange: settings.flag(
      'Accounts_AllowUserStatusMessageChange',
      orElse: true,
    ),
  );

  /// `Favorite_Rooms`.
  final bool favoritesEnabled;

  /// `E2E_Enable`: szyfrowanie przy tworzeniu grupy.
  final bool e2eEnabled;

  /// `Accounts_AllowUserStatusMessageChange`: własny opis statusu.
  final bool statusMessageChange;

  @override
  bool operator ==(Object other) =>
      other is RoomAdminSettings &&
      other.favoritesEnabled == favoritesEnabled &&
      other.e2eEnabled == e2eEnabled &&
      other.statusMessageChange == statusMessageChange;

  @override
  int get hashCode =>
      Object.hash(favoritesEnabled, e2eEnabled, statusMessageChange);
}

/// Co wolno zalogowanemu użytkownikowi w zarządzaniu jednym pokojem: pozycja listy,
/// ustawienia, członkowie i role, podgląd i dołączenie.
///
/// Reguła uprawnień jak w [Permissions]: role użytkownika i role w pokoju (subskrypcja).
/// Serwer i tak sprawdza każdą operację; reguły decydują tylko, co pokazać.
@immutable
final class RoomAdminRules {
  const RoomAdminRules({
    required this.me,
    this.entry,
    this.room,
    this.permissions = Permissions.unknown,
    this.settings = const RoomAdminSettings(),
  });

  final Me me;

  /// Subskrypcja z pokojem; null, gdy nie należę do pokoju.
  final RoomEntry? entry;

  /// Świeży pokój (`rooms.info`), także bez członkostwa; bez niego pokój z [entry].
  final Room? room;
  final Permissions permissions;
  final RoomAdminSettings settings;

  Room? get _room => room ?? entry?.room;
  Subscription? get _subscription => entry?.subscription;

  RoomType? get _type => _room?.type ?? _subscription?.type;

  bool get isMember => entry != null;

  bool get _isGroupLike =>
      _type == RoomType.channel || _type == RoomType.privateGroup;

  /// Pokój zespołu inny niż jego główny pokój.
  bool get _inTeam => _room?.teamId != null && _room?.teamMain != true;

  /// Uprawnienie z samych ról globalnych: zakres innego pokoju (np. głównego pokoju zespołu),
  /// którego ról w pokoju nie znamy. Może zabraniać tego, na co serwer by pozwolił.
  bool _hasGlobally(String permission) =>
      permissions.has(permission, userRoles: me.roles);

  bool has(String permission) => permissions.has(
    permission,
    userRoles: me.roles,
    roomRoles: _subscription?.roles ?? const [],
  );

  /// Czy mam rolę w pokoju.
  bool hasRoomRole(RoomRole role) =>
      _subscription?.roles.contains(role.id) ?? false;

  // --- Pozycja listy ---

  bool get canFavorite => isMember && settings.favoritesEnabled;
  bool get canHide => isMember;
  bool get canMarkRead => isMember;

  /// Opuszczenie kanału albo grupy (`leave-c` / `leave-p`). Rozmowę bezpośrednią można tylko
  /// ukryć. Ostatniego właściciela zatrzyma serwer ([RoomErrorCodes.lastOwner]).
  bool get canLeave =>
      isMember &&
      switch (_type) {
        RoomType.channel => has(RoomPermissionIds.leaveChannel),
        RoomType.privateGroup => has(RoomPermissionIds.leaveGroup),
        _ => false,
      };

  /// Powiadomienia pokoju (`rooms.saveNotification`) zapisuje każdy członek.
  bool get canEditNotifications => isMember;

  // --- Ustawienia ---

  /// Nazwa, temat, opis, ogłoszenie: `edit-room`, tylko kanał i grupa.
  bool get canEdit => _isGroupLike && has(RoomPermissionIds.editRoom);

  bool get canSetReadOnly =>
      canEdit &&
      !(_room?.broadcast ?? false) &&
      has(RoomPermissionIds.setReadOnly);

  /// Serwer odrzuca zmianę `readOnly` i `reactWhenReadOnly` w pokoju broadcast.
  bool get canSetReactWhenReadOnly =>
      canEdit &&
      !(_room?.broadcast ?? false) &&
      has(RoomPermissionIds.setReactWhenReadOnly);

  /// Zmiana kanał ↔ grupa: `edit-room` i prawo tworzenia pokoju docelowego typu, jak w
  /// `saveRoomSettings` serwera. Główny pokój zespołu też (serwer zmienia typ zespołu). Kanał
  /// w zespole: `create-team-channel` / `create-team-group` w zakresie głównego pokoju zespołu.
  bool get canChangeType {
    if (!canEdit) return false;
    final toGroup = _type == RoomType.channel;
    if (_inTeam) {
      return _hasGlobally(
        toGroup
            ? RoomPermissionIds.createTeamGroup
            : RoomPermissionIds.createTeamChannel,
      );
    }
    return has(
      toGroup ? RoomPermissionIds.createGroup : RoomPermissionIds.createChannel,
    );
  }

  /// Hasło dołączenia: tylko kanał (do grupy dołącza się z zaproszenia).
  bool get canSetJoinCode => canEdit && _type == RoomType.channel;

  bool get canArchive =>
      _isGroupLike &&
      has(
        (_room?.archived ?? false)
            ? RoomPermissionIds.unarchiveRoom
            : RoomPermissionIds.archiveRoom,
      );

  /// Usunięcie (`rooms.delete`): `delete-c` / `delete-p`; kanał w zespole także
  /// `delete-team-channel` / `delete-team-group` w zakresie głównego pokoju zespołu. Główny
  /// pokój zespołu usuwa `teams.delete` z uprawnieniem `delete-team`.
  bool get canDelete {
    if (!_isGroupLike) return false;
    if (_room?.teamMain ?? false) return has(RoomPermissionIds.deleteTeam);
    final channel = _type == RoomType.channel;
    if (_inTeam &&
        !_hasGlobally(
          channel
              ? RoomPermissionIds.deleteTeamChannel
              : RoomPermissionIds.deleteTeamGroup,
        )) {
      return false;
    }
    return has(
      channel ? RoomPermissionIds.deleteChannel : RoomPermissionIds.deleteGroup,
    );
  }

  // --- Członkowie ---

  /// Lista członków: w pokoju broadcast tylko z `view-broadcast-member-list`. Nie w
  /// omnichannel: `rooms.membersOrderedByRole` odpowiada `error-room-type-not-supported`.
  bool get canViewMembers =>
      (isMember || canPreview) &&
      _type != RoomType.omnichannel &&
      (!(_room?.broadcast ?? false) ||
          has(RoomPermissionIds.viewBroadcastMemberList));

  /// Dodanie członka: `add-user-to-joined-room` w moim pokoju albo `add-user-to-any-…`.
  bool get canAddMembers {
    if (!_isGroupLike) return false;
    if (isMember && has(RoomPermissionIds.addUserToJoinedRoom)) return true;
    return has(
      _type == RoomType.channel
          ? RoomPermissionIds.addUserToAnyChannel
          : RoomPermissionIds.addUserToAnyGroup,
    );
  }

  /// Usunięcie członka: `remove-user`, nie siebie (od tego jest [canLeave]).
  bool canRemove(RoomMember member) =>
      _isGroupLike && member.id != me.id && has(RoomPermissionIds.removeUser);

  /// Nadanie albo zabranie [role] członkowi ([RoomPermissionIds.setOwner] itd.).
  bool canSetRole(RoomMember member, RoomRole role) =>
      _isGroupLike &&
      has(switch (role) {
        RoomRole.owner => RoomPermissionIds.setOwner,
        RoomRole.moderator => RoomPermissionIds.setModerator,
        RoomRole.leader => RoomPermissionIds.setLeader,
      });

  /// Wyciszenie członka (`mute-user`), nie siebie.
  bool canMute(RoomMember member) =>
      _isGroupLike && member.id != me.id && has(RoomPermissionIds.muteUser);

  /// Ban członka (`ban-user`), nie siebie.
  bool canBan(RoomMember member) =>
      _isGroupLike && member.id != me.id && has(RoomPermissionIds.banUser);

  /// Ukrycie wiadomości innego użytkownika w moim pokoju.
  bool canIgnore(RoomMember member) => isMember && member.id != me.id;

  /// Link zaproszenia (`create-invite-links`).
  bool get canInvite =>
      _isGroupLike && has(RoomPermissionIds.createInviteLinks);

  // --- Zespoły ---

  /// Główny pokój zespołu.
  bool get isTeamMain => _room?.teamMain ?? false;

  /// Zamiana kanału albo grupy w zespół (`useRoomConvertToTeam`): pokój spoza zespołu,
  /// nie dyskusja, `create-team` i `edit-room` (serwer sprawdza oba w zakresie pokoju).
  bool get canConvertToTeam =>
      _isGroupLike &&
      _room?.teamId == null &&
      _room?.parentRoomId == null &&
      canEdit &&
      has(RoomPermissionIds.createTeam);

  /// Przeniesienie do zespołu (`useRoomMoveToTeam`): jak w oryginale tylko `edit-room`;
  /// `move-room-to-team` serwer sprawdza w zakresie wybranego zespołu, którego ról w nim
  /// tu nie znamy.
  bool get canMoveToTeam =>
      _isGroupLike &&
      _room?.teamId == null &&
      _room?.parentRoomId == null &&
      canEdit;

  /// Zamiana zespołu w kanał: `convert-team` w głównym pokoju (tak sprawdza serwer; web
  /// pokazuje akcję przy `edit-team-channel`, więc moderator dostałby odmowę).
  bool get canConvertTeamToChannel =>
      isTeamMain && isMember && has(RoomPermissionIds.convertTeam);

  /// Opuszczenie zespołu (`teams.leave`) nie wymaga uprawnienia; ostatniego właściciela
  /// zatrzyma serwer ([TeamErrorCodes.lastOwner]).
  bool get canLeaveTeam => isTeamMain && isMember;

  /// Usunięcie członka z zespołu: `remove-user` jak w web i `edit-team-member`, które
  /// sprawdza `teams.removeMember`.
  bool canRemoveFromTeam(RoomMember member) =>
      isTeamMain && canRemove(member) && has(RoomPermissionIds.editTeamMember);

  // --- Podgląd i dołączenie ---

  /// Podgląd historii kanału bez członkostwa (`preview-c-room`).
  bool get canPreview =>
      !isMember &&
      _type == RoomType.channel &&
      has(RoomPermissionIds.previewChannel);

  /// Dołączyć można do kanału, do którego nie należę.
  bool get canJoin => !isMember && _type == RoomType.channel;

  /// Przy dołączeniu trzeba podać hasło.
  bool get needsJoinCode =>
      canJoin &&
      (_room?.joinCodeRequired ?? false) &&
      !has(RoomPermissionIds.joinWithoutJoinCode);

  @override
  bool operator ==(Object other) =>
      other is RoomAdminRules &&
      other.me == me &&
      other.entry == entry &&
      other.room == room &&
      other.permissions == permissions &&
      other.settings == settings;

  @override
  int get hashCode => Object.hash(me, entry, room, permissions, settings);

  @override
  String toString() =>
      'RoomAdminRules(${entry?.rid ?? room?.id}, członek: $isMember, $permissions)';
}

/// Tworzenie pokoi: `create-c` i `create-p` (role globalne).
///
/// Z [teamRoles] (moje role w głównym pokoju zespołu) to tworzenie kanału w zespole:
/// `create-team-channel` i `create-team-group` w zakresie tego pokoju
/// (`useCreateChannelTypePermission`).
@immutable
final class CreateRoomRules {
  const CreateRoomRules({
    required this.me,
    this.permissions = Permissions.unknown,
    this.settings = const RoomAdminSettings(),
    this.teamRoles,
  });

  final Me me;
  final Permissions permissions;
  final RoomAdminSettings settings;

  /// Role w głównym pokoju zespołu, gdy kanał powstaje w zespole; null: zwykły pokój.
  final List<String>? teamRoles;

  bool _has(String permission) => permissions.has(
    permission,
    userRoles: me.roles,
    roomRoles: teamRoles ?? const [],
  );

  bool get canCreateChannel => _has(
    teamRoles == null
        ? RoomPermissionIds.createChannel
        : RoomPermissionIds.createTeamChannel,
  );
  bool get canCreateGroup => _has(
    teamRoles == null
        ? RoomPermissionIds.createGroup
        : RoomPermissionIds.createTeamGroup,
  );
  bool get canCreateAny => canCreateChannel || canCreateGroup;
  bool get canCreateTeam => _has(RoomPermissionIds.createTeam);
  bool get canCreateDiscussion =>
      _has(RoomPermissionIds.startDiscussion) ||
      _has(RoomPermissionIds.startDiscussionOtherUser);

  bool canCreate({required bool private}) =>
      private ? canCreateGroup : canCreateChannel;

  /// Szyfrowanie: tylko grupa prywatna na serwerze z `E2E_Enable`.
  bool canEncrypt({required bool private}) => private && settings.e2eEnabled;

  @override
  bool operator ==(Object other) =>
      other is CreateRoomRules &&
      other.me == me &&
      other.permissions == permissions &&
      other.settings == settings &&
      listEquals(other.teamRoles, teamRoles);

  @override
  int get hashCode => Object.hash(
    me,
    permissions,
    settings,
    teamRoles == null ? null : Object.hashAll(teamRoles!),
  );
}
