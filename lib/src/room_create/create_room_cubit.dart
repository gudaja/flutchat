import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/permissions/room_admin_rules.dart';
import 'package:flutchat/src/room_create/room_name.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Stan sprawdzenia nazwy nowego pokoju.
enum RoomNameStatus {
  /// Nic nie wpisano.
  empty,

  /// Niezgodna z ustawieniami serwera ([checkRoomName]).
  invalid,

  /// Czekamy na `rooms.nameExists` (także w czasie opóźnienia).
  checking,
  available,

  /// Pokój o tej nazwie już istnieje.
  taken,

  /// Serwer nie odpowiedział; przy tworzeniu sprawdzi i tak.
  unknown,
}

@immutable
final class CreateRoomState {
  const CreateRoomState({
    required this.rules,
    this.name = '',
    this.nameStatus = RoomNameStatus.empty,
    this.private = true,
    this.readOnly = false,
    this.broadcast = false,
    this.encrypted = false,
    this.topic = '',
    this.members = const [],
    this.submitting = false,
    this.failure,
    this.createdRid,
    this.team = false,
  });

  /// Zespół zamiast zwykłego pokoju (`create-team`).
  final bool team;

  /// Nazwa jak wpisana.
  final String name;
  final RoomNameStatus nameStatus;

  /// Grupa prywatna zamiast kanału.
  final bool private;
  final bool readOnly;

  /// Broadcast wymusza [readOnly] (jak na serwerze).
  final bool broadcast;
  final bool encrypted;
  final String topic;

  /// Zapraszane osoby.
  final List<UserRef> members;
  final bool submitting;

  /// Błąd tworzenia (zajęta i zła nazwa trafiają do [nameStatus]).
  final Failure? failure;

  /// Utworzony pokój: ekran przechodzi do niego.
  final String? createdRid;
  final CreateRoomRules rules;

  /// Tylko do odczytu w praktyce (broadcast go wymusza).
  bool get effectiveReadOnly => readOnly || broadcast;

  /// Czy wolno utworzyć pokój wybranego typu.
  bool get allowed =>
      team ? rules.canCreateTeam : rules.canCreate(private: private);

  bool get canSubmit =>
      !submitting &&
      createdRid == null &&
      allowed &&
      (nameStatus == RoomNameStatus.available ||
          nameStatus == RoomNameStatus.unknown);

  CreateRoomState copyWith({
    String? name,
    RoomNameStatus? nameStatus,
    bool? private,
    bool? readOnly,
    bool? broadcast,
    bool? encrypted,
    String? topic,
    List<UserRef>? members,
    bool? submitting,
    Failure? Function()? failure,
    String? Function()? createdRid,
    CreateRoomRules? rules,
  }) => CreateRoomState(
    team: team,
    name: name ?? this.name,
    nameStatus: nameStatus ?? this.nameStatus,
    private: private ?? this.private,
    readOnly: readOnly ?? this.readOnly,
    broadcast: broadcast ?? this.broadcast,
    encrypted: encrypted ?? this.encrypted,
    topic: topic ?? this.topic,
    members: members ?? this.members,
    submitting: submitting ?? this.submitting,
    failure: failure != null ? failure() : this.failure,
    createdRid: createdRid != null ? createdRid() : this.createdRid,
    rules: rules ?? this.rules,
  );

  @override
  bool operator ==(Object other) =>
      other is CreateRoomState &&
      other.team == team &&
      other.name == name &&
      other.nameStatus == nameStatus &&
      other.private == private &&
      other.readOnly == readOnly &&
      other.broadcast == broadcast &&
      other.encrypted == encrypted &&
      other.topic == topic &&
      listEquals(other.members, members) &&
      other.submitting == submitting &&
      other.failure == failure &&
      other.createdRid == createdRid &&
      other.rules == rules;

  @override
  int get hashCode => Object.hash(
    team,
    name,
    nameStatus,
    private,
    readOnly,
    broadcast,
    encrypted,
    topic,
    Object.hashAll(members),
    submitting,
    failure,
    createdRid,
    rules,
  );

  @override
  String toString() =>
      'CreateRoomState("$name" $nameStatus, prywatny: $private, ro: $readOnly, '
      'broadcast: $broadcast, członkowie: ${members.length}, $failure, $createdRid)';
}

/// Nowy kanał albo grupa: nazwa sprawdzana według ustawień serwera i `rooms.nameExists` (po
/// [checkDelay]; spóźniona odpowiedź dla starej nazwy jest odrzucana), typ według uprawnień
/// `create-c`/`create-p`, opcje tylko do odczytu, broadcast, szyfrowanie, temat i osoby.
class CreateRoomCubit extends Cubit<CreateRoomState> {
  CreateRoomCubit({
    required this._operations,
    required Me me,
    StateStreamable<Permissions>? permissions,
    ServerSettings settings = const ServerSettings({}),
    Stream<ServerSettings>? settingsChanges,
    this.checkDelay = const Duration(milliseconds: 400),
    bool team = false,
    this.teamId,
    List<String>? teamRoles,
  }) : _settings = settings,
       super(
         _initial(
           CreateRoomRules(
             me: me,
             permissions: permissions?.state ?? Permissions.unknown,
             settings: RoomAdminSettings.from(settings),
             teamRoles: teamId == null ? null : (teamRoles ?? const []),
           ),
           team: team,
         ),
       ) {
    // Szyfrowanie domyślne albo wymuszone dla grup prywatnych, jak w oryginale.
    if (_encryptByDefault && state.rules.canEncrypt(private: state.private)) {
      emit(state.copyWith(encrypted: true));
    }
    _subscriptions.addAll([
      if (permissions != null) permissions.stream.listen(_onPermissions),
      if (settingsChanges != null)
        settingsChanges.listen(_onSettings, onError: (Object _) {}),
    ]);
  }

  /// Domyślnie grupa prywatna (jak w oryginale), chyba że wolno tylko kanał.
  static CreateRoomState _initial(
    CreateRoomRules rules, {
    required bool team,
  }) => CreateRoomState(
    rules: rules,
    team: team,
    private: team || rules.canCreateGroup || !rules.canCreateChannel,
  );

  final Duration checkDelay;

  /// Zespół, w którym powstaje kanał (`extraData.teamId`); null: zwykły pokój. Typ według
  /// `create-team-channel` / `create-team-group` w głównym pokoju zespołu ([CreateRoomRules]
  /// z rolami w nim).
  final String? teamId;
  final RoomOperations _operations;
  ServerSettings _settings;

  /// `E2E_Force_Encryption_For_Private_Rooms`: grupy prywatne zawsze szyfrowane, przełącznik
  /// wyłączony („wymagane przez zasady bezpieczeństwa serwera”).
  bool get encryptionForced =>
      _settings.flag('E2E_Force_Encryption_For_Private_Rooms');

  /// Grupa prywatna zaczyna szyfrowana: wymuszone albo `E2E_Enabled_Default_PrivateRooms`.
  bool get _encryptByDefault =>
      encryptionForced || _settings.flag('E2E_Enabled_Default_PrivateRooms');
  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _debounce;
  int _check = 0;

  void _onPermissions(Permissions permissions) {
    final rules = CreateRoomRules(
      me: state.rules.me,
      permissions: permissions,
      settings: state.rules.settings,
      teamRoles: state.rules.teamRoles,
    );
    var private = state.private;
    if (!state.team &&
        !rules.canCreate(private: private) &&
        rules.canCreate(private: !private)) {
      private = !private;
    }
    emit(
      state.copyWith(
        rules: rules,
        private: private,
        encrypted: state.encrypted && rules.canEncrypt(private: private),
      ),
    );
  }

  void _onSettings(ServerSettings settings) {
    _settings = settings;
    final rules = CreateRoomRules(
      me: state.rules.me,
      permissions: state.rules.permissions,
      settings: RoomAdminSettings.from(settings),
      teamRoles: state.rules.teamRoles,
    );
    emit(
      state.copyWith(
        rules: rules,
        encrypted:
            (state.encrypted || encryptionForced) &&
            rules.canEncrypt(private: state.private),
      ),
    );
    // Wzorzec nazw mógł się zmienić.
    if (state.name.isNotEmpty) _checkName(state.name);
  }

  void setName(String name) {
    if (name == state.name) return;
    emit(state.copyWith(name: name, failure: () => null));
    _checkName(name);
  }

  void _checkName(String name) {
    final check = ++_check;
    _debounce?.cancel();
    final problem = checkRoomName(name, _settings);
    if (problem != null) {
      emit(
        state.copyWith(
          nameStatus: problem == RoomNameProblem.empty
              ? RoomNameStatus.empty
              : RoomNameStatus.invalid,
        ),
      );
      return;
    }
    emit(state.copyWith(nameStatus: RoomNameStatus.checking));
    _debounce = Timer(checkDelay, () async {
      RoomNameStatus status;
      try {
        status = await _operations.nameExists(name.trim())
            ? RoomNameStatus.taken
            : RoomNameStatus.available;
      } on RcException {
        status = RoomNameStatus.unknown;
      }
      if (isClosed || check != _check) return;
      emit(state.copyWith(nameStatus: status));
    });
  }

  void setPrivate({required bool private}) => emit(
    state.copyWith(
      private: private,
      // Powrót do grupy prywatnej przywraca ustawienie domyślne serwera.
      encrypted:
          (state.private ? state.encrypted : _encryptByDefault) &&
          state.rules.canEncrypt(private: private),
    ),
  );

  void setReadOnly({required bool readOnly}) =>
      emit(state.copyWith(readOnly: readOnly));

  void setBroadcast({required bool broadcast}) =>
      emit(state.copyWith(broadcast: broadcast));

  /// Szyfrowanie tylko tam, gdzie [CreateRoomRules.canEncrypt].
  void setEncrypted({required bool encrypted}) => emit(
    state.copyWith(
      encrypted:
          (encrypted || encryptionForced) &&
          state.rules.canEncrypt(private: state.private),
    ),
  );

  void setTopic(String topic) => emit(state.copyWith(topic: topic));

  void addMember(UserRef user) {
    if (user.id == state.rules.me.id ||
        state.members.any((m) => m.id == user.id)) {
      return;
    }
    emit(state.copyWith(members: [...state.members, user]));
  }

  void removeMember(String userId) => emit(
    state.copyWith(
      members: [
        for (final m in state.members)
          if (m.id != userId) m,
      ],
    ),
  );

  /// Tworzy pokój. Zwraca `rid` albo null (powód w stanie).
  Future<String?> submit() async {
    if (!state.canSubmit) return null;
    _debounce?.cancel();
    _check++;
    emit(state.copyWith(submitting: true, failure: () => null));
    final request = CreateRoomRequest(
      name: state.name.trim(),
      private: state.private,
      readOnly: state.effectiveReadOnly,
      broadcast: state.broadcast,
      encrypted: state.encrypted,
      topic: state.topic.trim().isEmpty ? null : state.topic.trim(),
      team: state.team,
      teamId: teamId,
      members: [
        for (final m in state.members)
          if (m.username != null) m.username!,
      ],
    );
    try {
      final rid = await _operations.create(request);
      if (!isClosed) {
        emit(state.copyWith(submitting: false, createdRid: () => rid));
      }
      return rid;
    } on RcException catch (error) {
      if (isClosed) return null;
      final code = switch (error) {
        RcApiException(:final code) ||
        RcForbiddenException(:final code) => code,
        _ => null,
      };
      emit(switch (code) {
        RoomErrorCodes.duplicateName ||
        RoomErrorCodes.archivedDuplicateName ||
        RoomErrorCodes.duplicateHandle => state.copyWith(
          submitting: false,
          nameStatus: RoomNameStatus.taken,
        ),
        RoomErrorCodes.invalidName => state.copyWith(
          submitting: false,
          nameStatus: RoomNameStatus.invalid,
        ),
        _ => state.copyWith(
          submitting: false,
          failure: () => Failure.fromRc(error),
        ),
      });
      return null;
    }
  }

  @override
  Future<void> close() async {
    _debounce?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
