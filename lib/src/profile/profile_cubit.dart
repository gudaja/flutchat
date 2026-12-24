import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/media/avatar_image.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/profile/second_factor.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum ProfileStatus { loading, ready, failed }

/// Nowy awatar wybrany w formularzu, zapisywany razem z profilem ([ProfileCubit.save]); do
/// tego czasu ekran pokazuje go jako podgląd.
sealed class AvatarDraft {
  const AvatarDraft();
}

/// Obraz z pliku, w pamięci (do podglądu i wysłania).
final class AvatarFileDraft extends AvatarDraft {
  const AvatarFileDraft(this.fileName, this.bytes, this.mimeType);

  final String fileName;
  final Uint8List bytes;
  final String mimeType;

  @override
  String toString() => 'AvatarFileDraft(${bytes.length} B)';
}

/// Obraz spod adresu (wpisanego albo z propozycji usługi); pobiera go serwer.
final class AvatarUrlDraft extends AvatarDraft {
  const AvatarUrlDraft(this.url, {this.preview});

  final Uri url;

  /// Obraz do podglądu, gdy jest już pobrany (propozycja); bez niego ekran pobiera [url].
  final Uint8List? preview;

  @override
  String toString() => 'AvatarUrlDraft(${url.host})';
}

/// Powrót do awatara domyślnego (inicjał).
final class AvatarResetDraft extends AvatarDraft {
  const AvatarResetDraft();

  @override
  String toString() => 'AvatarResetDraft()';
}

/// Typy obrazów, które da się pokazać w podglądzie i które serwer zamieni na awatar.
const avatarImageTypes = {
  'image/png',
  'image/jpeg',
  'image/gif',
  'image/webp',
  'image/bmp',
};

/// Wynik sprawdzania nazwy użytkownika.
enum UsernameCheck {
  /// Nazwa jak w profilu.
  unchanged,

  /// Czekamy na serwer (także w czasie opóźnienia po wpisaniu).
  checking,
  available,
  taken,

  /// Niezgodna z `UTF8_User_Names_Validation` (sprawdzane lokalnie, serwer tego nie robi).
  invalid,

  /// Zastrzeżona przez administratora (`Accounts_BlockedUsernameList`, `all`, `here`).
  blocked,

  /// Pusta.
  empty,

  /// Serwer nie odpowiedział; zapis i tak jest możliwy (serwer sprawdzi nazwę sam).
  failed,
}

/// Wynik [ProfileCubit.save] i [ProfileCubit.confirmSecondFactor].
enum ProfileSaveResult {
  saved,

  /// Serwer żąda hasła albo kodu: [ProfileState.secondFactor].
  secondFactorRequired,

  /// Nic do zapisania albo formularz ma błędy ([ProfileState.canSave]).
  invalid,

  /// Błąd: [ProfileState.failure].
  failed,

  /// Zapis już trwa.
  ignored,
}

@immutable
final class ProfileState {
  const ProfileState({
    this.status = ProfileStatus.loading,
    this.profile,
    this.rules = const ProfileRules(),
    this.policy = PasswordPolicy.none,
    this.name = '',
    this.username = '',
    this.email = '',
    this.bio = '',
    this.nickname = '',
    this.newPassword = '',
    this.confirmPassword = '',
    this.usernameCheck = UsernameCheck.unchanged,
    this.saving = false,
    this.secondFactor,
    this.failure,
    this.avatarBusy = false,
    this.avatarFailure,
    this.avatarRevision = 0,
    this.avatarDraft,
    this.customFieldDefinitions = const [],
    this.customFields = const {},
    this.customFieldRejection,
  });

  final ProfileStatus status;

  /// Profil z serwera; null przed pierwszym odczytem.
  final UserProfile? profile;

  /// Co wolno zmienić według ustawień serwera.
  final ProfileRules rules;

  /// Zasady haseł serwera (z ustawień publicznych, na żywo).
  final PasswordPolicy policy;

  // Formularz: wartości pól, jak je wpisał użytkownik.
  final String name;
  final String username;
  final String email;
  final String bio;
  final String nickname;
  final String newPassword;
  final String confirmPassword;

  final UsernameCheck usernameCheck;
  final bool saving;

  /// Serwer żąda potwierdzenia: ekran pyta o hasło albo kod i woła
  /// [ProfileCubit.confirmSecondFactor].
  final SecondFactorPrompt? secondFactor;

  /// Błąd wczytania albo zapisu profilu.
  final Failure? failure;
  final bool avatarBusy;
  final Failure? avatarFailure;

  /// Rośnie przy każdej zmianie awatara (własnej i z innego urządzenia): klucz obrazka dla
  /// ekranu. Serwer nie podaje etagu w `me`, więc sam etag nie wystarcza.
  final int avatarRevision;

  /// Awatar do zapisania razem z profilem; null: bez zmiany.
  final AvatarDraft? avatarDraft;

  /// Pola własne serwera (`Accounts_CustomFields`) i ich wartości w formularzu.
  final List<CustomFieldDefinition> customFieldDefinitions;
  final Map<String, String> customFields;

  /// Ostatni zapis odrzucony przez serwer z powodu tego pola własnego (NAP-04); znika przy
  /// zmianie pola i przy kolejnym zapisie.
  final CustomFieldRejection? customFieldRejection;

  /// Wartość pola własnego w profilu (albo domyślna, gdy profil jej nie ma).
  String savedCustomField(CustomFieldDefinition field) =>
      profile?.customFields[field.name] ?? field.defaultValue ?? '';

  /// Wartość pola własnego w formularzu.
  String customField(CustomFieldDefinition field) =>
      customFields[field.name] ?? savedCustomField(field);

  /// Błędy pól własnych (tylko zmienionych: niezmienionych serwer nie dostaje).
  Map<String, CustomFieldError> get customFieldErrors {
    if (_changedCustomFields == null) return const {};
    return {
      for (final field in customFieldDefinitions)
        field.name: ?field.validate(customField(field)),
    };
  }

  /// Wszystkie pola własne, gdy któreś się zmieniło (serwer sprawdza komplet).
  Map<String, String>? get _changedCustomFields {
    if (!rules.profile ||
        customFieldDefinitions.every(
          (f) => customField(f).trim() == savedCustomField(f).trim(),
        )) {
      return null;
    }
    return {
      for (final field in customFieldDefinitions)
        field.name: customField(field).trim(),
    };
  }

  /// Zmiana do wysłania: tylko pola różne od profilu i dozwolone przez [rules].
  ProfileChange get change {
    final p = profile;
    if (p == null) return const ProfileChange();
    String? diff(bool allowed, String value, String? current) {
      final text = value.trim();
      return allowed && text != (current ?? '') ? text : null;
    }

    final user = diff(rules.username, username, p.username);
    final mail = diff(rules.email, email, p.email);
    return ProfileChange(
      name: diff(rules.realName, name, p.name),
      username: user == null || user.isEmpty ? null : user,
      email: mail == null || mail.isEmpty ? null : mail,
      bio: diff(rules.profile, bio, p.bio),
      nickname: diff(rules.profile, nickname, p.nickname),
      newPassword: rules.password && newPassword.isNotEmpty
          ? newPassword
          : null,
      customFields: _changedCustomFields,
    );
  }

  bool get isDirty => !change.isEmpty || avatarDraft != null;

  /// Zasady hasła, których nowe hasło nie spełnia (pusta lista bez nowego hasła).
  List<PasswordRule> get unmetPasswordRules =>
      newPassword.isEmpty ? const [] : policy.unmet(newPassword);

  bool get passwordsMatch => newPassword == confirmPassword;
  bool get emailValid => email.trim().isEmpty || isValidEmail(email);

  /// Adres usunięty z pola: serwer adresu nie usuwa, więc to błąd formularza.
  bool get emailMissing =>
      rules.email && email.trim().isEmpty && (profile?.email ?? '').isNotEmpty;
  bool get bioTooLong => bio.trim().length > maxBioLength;
  bool get nicknameTooLong => nickname.trim().length > maxNicknameLength;

  /// Zapis zażąda hasła albo kodu (zmiana e-maila lub hasła).
  bool get needsSecondFactor {
    final p = profile;
    return p != null && change.needsSecondFactor(p);
  }

  bool get canSave =>
      status == ProfileStatus.ready &&
      !saving &&
      isDirty &&
      const {
        UsernameCheck.unchanged,
        UsernameCheck.available,
        UsernameCheck.failed,
      }.contains(usernameCheck) &&
      emailValid &&
      !emailMissing &&
      !bioTooLong &&
      !nicknameTooLong &&
      customFieldErrors.isEmpty &&
      (newPassword.isEmpty || (policy.accepts(newPassword) && passwordsMatch));

  ProfileState copyWith({
    ProfileStatus? status,
    UserProfile? profile,
    ProfileRules? rules,
    PasswordPolicy? policy,
    String? name,
    String? username,
    String? email,
    String? bio,
    String? nickname,
    String? newPassword,
    String? confirmPassword,
    UsernameCheck? usernameCheck,
    bool? saving,
    SecondFactorPrompt? Function()? secondFactor,
    Failure? Function()? failure,
    bool? avatarBusy,
    Failure? Function()? avatarFailure,
    int? avatarRevision,
    AvatarDraft? Function()? avatarDraft,
    List<CustomFieldDefinition>? customFieldDefinitions,
    Map<String, String>? customFields,
    CustomFieldRejection? Function()? customFieldRejection,
  }) => ProfileState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
    rules: rules ?? this.rules,
    policy: policy ?? this.policy,
    name: name ?? this.name,
    username: username ?? this.username,
    email: email ?? this.email,
    bio: bio ?? this.bio,
    nickname: nickname ?? this.nickname,
    newPassword: newPassword ?? this.newPassword,
    confirmPassword: confirmPassword ?? this.confirmPassword,
    usernameCheck: usernameCheck ?? this.usernameCheck,
    saving: saving ?? this.saving,
    secondFactor: secondFactor == null ? this.secondFactor : secondFactor(),
    failure: failure == null ? this.failure : failure(),
    avatarBusy: avatarBusy ?? this.avatarBusy,
    avatarFailure: avatarFailure == null ? this.avatarFailure : avatarFailure(),
    avatarRevision: avatarRevision ?? this.avatarRevision,
    avatarDraft: avatarDraft == null ? this.avatarDraft : avatarDraft(),
    customFieldDefinitions:
        customFieldDefinitions ?? this.customFieldDefinitions,
    customFields: customFields ?? this.customFields,
    customFieldRejection: customFieldRejection == null
        ? this.customFieldRejection
        : customFieldRejection(),
  );

  @override
  bool operator ==(Object other) =>
      other is ProfileState &&
      other.status == status &&
      other.profile == profile &&
      other.rules == rules &&
      other.policy == policy &&
      other.name == name &&
      other.username == username &&
      other.email == email &&
      other.bio == bio &&
      other.nickname == nickname &&
      other.newPassword == newPassword &&
      other.confirmPassword == confirmPassword &&
      other.usernameCheck == usernameCheck &&
      other.saving == saving &&
      other.secondFactor == secondFactor &&
      other.failure == failure &&
      other.avatarBusy == avatarBusy &&
      other.avatarFailure == avatarFailure &&
      other.avatarRevision == avatarRevision &&
      other.avatarDraft == avatarDraft &&
      listEquals(other.customFieldDefinitions, customFieldDefinitions) &&
      mapEquals(other.customFields, customFields) &&
      other.customFieldRejection == customFieldRejection;

  @override
  int get hashCode => Object.hashAll([
    status,
    profile,
    rules,
    policy,
    name,
    username,
    email,
    bio,
    nickname,
    newPassword,
    confirmPassword,
    usernameCheck,
    saving,
    secondFactor,
    failure,
    avatarBusy,
    avatarFailure,
    avatarRevision,
    avatarDraft,
    Object.hashAll(customFieldDefinitions),
    Object.hashAllUnordered(customFields.entries.map((e) => (e.key, e.value))),
    customFieldRejection,
  ]);

  /// Bez haseł.
  @override
  String toString() =>
      'ProfileState($status, ${profile?.username}, dirty: $isDirty, '
      'username: $usernameCheck, saving: $saving, $secondFactor, $failure)';
}

/// Edycja własnego profilu (PRF-03) i awatara (PRF-05).
///
/// Formularz trzyma wpisane wartości; [ProfileState.change] to różnica względem profilu
/// z serwera. Nazwę użytkownika sprawdza lokalnie wzorcem serwera, a po [usernameDebounce]
/// pyta serwer o dostępność (spóźnione odpowiedzi są odrzucane). Zmiana e-maila i hasła
/// kończy się prośbą o hasło albo kod ([ProfileState.secondFactor]); hasła i kodu cubit nie
/// zapamiętuje dłużej niż na czas jednego żądania.
///
/// Zmiany profilu z innych urządzeń (zdarzenie `userData`) odświeżają profil; pola, których
/// użytkownik nie ruszał, idą za nim. Zdarzenie `updateAvatar` z moją nazwą podbija
/// [ProfileState.avatarRevision].
class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit({
    required this._rest,
    required Stream<RealtimeEvent> events,
    Stream<ServerSettings>? settings,
    this._clock = const SystemRoomClock(),
    this.usernameDebounce = const Duration(milliseconds: 500),
  }) : super(const ProfileState()) {
    _events = events.listen(_onEvent, onError: (Object _) {});
    _settings = settings?.listen(_onSettings, onError: (Object _) {});
    unawaited(_load());
  }

  final RcRestApi _rest;
  final RoomClock _clock;

  /// Opóźnienie sprawdzenia nazwy na serwerze po ostatniej zmianie pola.
  final Duration usernameDebounce;

  late final StreamSubscription<RealtimeEvent> _events;
  StreamSubscription<ServerSettings>? _settings;
  ServerSettings _serverSettings = const ServerSettings({});
  Timer? _usernameTimer;

  /// Numer bieżącego sprawdzenia nazwy; odpowiedź z innym numerem jest spóźniona.
  var _usernameGeneration = 0;

  /// Numer bieżącego odczytu profilu: odczyt rozpoczęty wcześniej nie nadpisuje nowszego.
  var _loadGeneration = 0;

  /// Zmiana czekająca na drugi składnik.
  ProfileChange? _pending;

  /// Ponowne wczytanie po błędzie.
  Future<void> retry() async {
    if (state.status != ProfileStatus.failed) return;
    emit(state.copyWith(status: ProfileStatus.loading, failure: () => null));
    await _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    try {
      final profile = await _rest.profile();
      if (isClosed || generation != _loadGeneration) return;
      _applyProfile(profile);
    } on RcException catch (error) {
      if (isClosed || generation != _loadGeneration) return;
      if (state.profile == null) {
        emit(
          state.copyWith(
            status: ProfileStatus.failed,
            failure: () => Failure.fromRc(error),
          ),
        );
      }
    }
  }

  /// Nowy profil z serwera. Pola formularza równe staremu profilowi idą za nowym, zmienione
  /// przez użytkownika zostają. Pola z [sent] (właśnie zapisane) zawsze przyjmują wartość
  /// z serwera, także gdy ją przyciął.
  void _applyProfile(UserProfile profile, {ProfileChange? sent}) {
    final old = state.profile;
    String follow(Object? saved, String draft, String? before, String? after) =>
        saved != null || old == null || draft.trim() == (before ?? '')
        ? after ?? ''
        : draft;
    final username = follow(
      sent?.username,
      state.username,
      old?.username,
      profile.username,
    );
    emit(
      state.copyWith(
        status: ProfileStatus.ready,
        profile: profile,
        rules: ProfileRules.of(_serverSettings, profile: profile),
        name: follow(sent?.name, state.name, old?.name, profile.name),
        username: username,
        email: follow(sent?.email, state.email, old?.email, profile.email),
        bio: follow(sent?.bio, state.bio, old?.bio, profile.bio),
        nickname: follow(
          sent?.nickname,
          state.nickname,
          old?.nickname,
          profile.nickname,
        ),
        customFields: sent?.customFields != null ? const {} : null,
        failure: state.status == ProfileStatus.failed ? () => null : null,
      ),
    );
    if (username.trim() == profile.username) {
      _usernameTimer?.cancel();
      _usernameGeneration++;
      emit(state.copyWith(usernameCheck: UsernameCheck.unchanged));
    }
  }

  void _onSettings(ServerSettings settings) {
    _serverSettings = settings;
    emit(
      state.copyWith(
        rules: ProfileRules.of(settings, profile: state.profile),
        policy: PasswordPolicy.fromSettings(settings),
        customFieldDefinitions: CustomFieldDefinition.parse(
          settings.values['Accounts_CustomFields'],
        ),
      ),
    );
    if (state.usernameCheck == UsernameCheck.invalid ||
        state.usernameCheck == UsernameCheck.available) {
      _checkUsername(state.username);
    }
  }

  void _onEvent(RealtimeEvent event) {
    switch (event) {
      case OwnUserChanged(:final diff) when UserProfile.isAffectedBy(diff):
        unawaited(_load());
      case AvatarChanged(:final username, :final etag)
          when username != null && username == state.profile?.username:
        emit(
          state.copyWith(
            profile: state.profile!.copyWith(
              avatarETag: etag,
              clearAvatarETag: etag == null,
            ),
            avatarRevision: state.avatarRevision + 1,
          ),
        );
      default:
    }
  }

  void setName(String value) => emit(state.copyWith(name: value));

  void setEmail(String value) => emit(state.copyWith(email: value));

  void setBio(String value) => emit(state.copyWith(bio: value));

  void setNickname(String value) => emit(state.copyWith(nickname: value));

  void setNewPassword(String value) => emit(state.copyWith(newPassword: value));

  void setConfirmPassword(String value) =>
      emit(state.copyWith(confirmPassword: value));

  void setCustomField(String name, String value) => emit(
    state.copyWith(
      customFields: {...state.customFields, name: value},
      customFieldRejection: state.customFieldRejection?.field.name == name
          ? () => null
          : null,
    ),
  );

  void setUsername(String value) {
    if (value == state.username) return;
    emit(state.copyWith(username: value));
    _checkUsername(value);
  }

  void _checkUsername(String value) {
    _usernameTimer?.cancel();
    final generation = ++_usernameGeneration;
    final name = value.trim();
    final UsernameCheck immediate;
    if (name == state.profile?.username) {
      immediate = UsernameCheck.unchanged;
    } else if (name.isEmpty) {
      immediate = UsernameCheck.empty;
    } else if (!state.rules.usernameMatches(name)) {
      immediate = UsernameCheck.invalid;
    } else {
      emit(state.copyWith(usernameCheck: UsernameCheck.checking));
      _usernameTimer = _clock.timer(
        usernameDebounce,
        () => unawaited(_askServer(generation, name)),
      );
      return;
    }
    emit(state.copyWith(usernameCheck: immediate));
  }

  Future<void> _askServer(int generation, String name) async {
    UsernameCheck result;
    try {
      result = await _rest.usernameAvailable(name)
          ? UsernameCheck.available
          : UsernameCheck.taken;
    } on RcApiException catch (error) {
      result = error.code == ProfileErrorCodes.blockedUsername
          ? UsernameCheck.blocked
          : UsernameCheck.failed;
    } on RcException {
      result = UsernameCheck.failed;
    }
    if (isClosed || generation != _usernameGeneration) return;
    emit(state.copyWith(usernameCheck: result));
  }

  /// Przywraca pola formularza do profilu z serwera.
  void discard() {
    final p = state.profile;
    if (p == null) return;
    _usernameTimer?.cancel();
    _usernameGeneration++;
    _pending = null;
    emit(
      ProfileState(
        status: state.status,
        profile: p,
        rules: state.rules,
        policy: state.policy,
        name: p.name ?? '',
        username: p.username,
        email: p.email ?? '',
        bio: p.bio ?? '',
        nickname: p.nickname ?? '',
        avatarBusy: state.avatarBusy,
        avatarRevision: state.avatarRevision,
        customFieldDefinitions: state.customFieldDefinitions,
      ),
    );
  }

  /// Zapisuje zmiany, a po nich wybrany awatar. Przy zmianie e-maila albo hasła serwer
  /// zwykle żąda potwierdzenia: wynik [ProfileSaveResult.secondFactorRequired].
  Future<ProfileSaveResult> save() async {
    if (state.saving) return ProfileSaveResult.ignored;
    if (!state.canSave) return ProfileSaveResult.invalid;
    final change = state.change;
    if (change.isEmpty) return _saveAvatar();
    _pending = change;
    return _afterProfile(await _send(null));
  }

  /// Powtarza zapis z hasłem albo kodem wpisanym przez użytkownika (według
  /// [ProfileState.secondFactor]).
  Future<ProfileSaveResult> confirmSecondFactor(String input) async {
    final prompt = state.secondFactor;
    if (state.saving) return ProfileSaveResult.ignored;
    if (prompt == null || _pending == null || input.trim().isEmpty) {
      return ProfileSaveResult.invalid;
    }
    return _afterProfile(
      await _send(TwoFactorCode.forMethod(prompt.method, input)),
    );
  }

  Future<ProfileSaveResult> _afterProfile(ProfileSaveResult result) =>
      result == ProfileSaveResult.saved ? _saveAvatar() : Future.value(result);

  Future<ProfileSaveResult> _saveAvatar() async {
    final ok = switch (state.avatarDraft) {
      null => true,
      AvatarFileDraft(:final fileName, :final bytes, :final mimeType) =>
        await setAvatarFromFile(
          fileName: fileName,
          length: bytes.length,
          read: () => Stream.value(bytes),
          mimeType: mimeType,
        ),
      AvatarUrlDraft(:final url) => await _avatar(
        () => _rest.setAvatarFromUrl(url),
      ),
      AvatarResetDraft() => await resetAvatar(),
    };
    if (!ok) return ProfileSaveResult.failed;
    if (!isClosed) emit(state.copyWith(avatarDraft: () => null));
    return ProfileSaveResult.saved;
  }

  /// Przy kodzie e-mail: prosi serwer o nowy kod (zapis bez kodu wysyła go od nowa).
  Future<ProfileSaveResult> resendEmailCode() async {
    if (state.saving ||
        _pending == null ||
        state.secondFactor?.method != TwoFactorMethod.email) {
      return ProfileSaveResult.ignored;
    }
    return _send(null);
  }

  void cancelSecondFactor() {
    _pending = null;
    emit(state.copyWith(secondFactor: () => null));
  }

  Future<ProfileSaveResult> _send(TwoFactorCode? code) async {
    final change = _pending!;
    emit(
      state.copyWith(
        saving: true,
        failure: () => null,
        customFieldRejection: () => null,
      ),
    );
    try {
      final profile = await _rest.updateProfile(change, twoFactor: code);
      if (isClosed) return ProfileSaveResult.saved;
      _pending = null;
      emit(
        state.copyWith(
          saving: false,
          secondFactor: () => null,
          newPassword: '',
          confirmPassword: '',
        ),
      );
      _loadGeneration++;
      _applyProfile(profile, sent: change);
      return ProfileSaveResult.saved;
    } on RcTwoFactorRequiredException catch (error) {
      if (isClosed) return ProfileSaveResult.secondFactorRequired;
      emit(
        state.copyWith(
          saving: false,
          secondFactor: () => SecondFactorPrompt.from(error),
        ),
      );
      return ProfileSaveResult.secondFactorRequired;
    } on RcException catch (error) {
      if (isClosed) return ProfileSaveResult.failed;
      // Zapis się skończył: zmiana (z nowym hasłem) nie czeka już na potwierdzenie, a okno
      // znika. Ponowne potwierdzenie wysłałoby starą zmianę zamiast poprawionego formularza.
      _pending = null;
      emit(
        state.copyWith(
          saving: false,
          secondFactor: () => null,
          failure: () => Failure.fromRc(error),
          customFieldRejection: () => switch (error) {
            RcApiException(
              code: AccountAccessErrorCodes.customField,
              :final serverReason,
            ) =>
              CustomFieldRejection.parse(
                serverReason,
                state.customFieldDefinitions,
              ),
            _ => null,
          },
        ),
      );
      // Serwer zapisuje pola po kolei (nazwa, opis, pseudonim, e-mail, hasło), więc błąd
      // dalszego pola zostawia wcześniejsze zapisane, a zdarzenia `userData` wtedy nie ma.
      unawaited(_load());
      return ProfileSaveResult.failed;
    }
  }

  // --- Awatar -------------------------------------------------------------------------

  /// Największy plik według serwera (do komunikatu o odrzuconym pliku awatara).
  int get maxAvatarFileSize =>
      FileUploadRules.fromSettings(_serverSettings).maxFileSize;

  /// Plik jako nowy awatar do podglądu. Wynik: dlaczego serwer go nie przyjmie (rozmiar,
  /// typ z ustawień, obraz innego typu niż [avatarImageTypes]) albo null, gdy przyjęty.
  Future<UploadRejection?> chooseAvatarFile(MediaSource file) async {
    final type = effectiveMimeType(file.name, file.mimeType);
    final rejection =
        FileUploadRules.fromSettings(_serverSettings)
            .check(fileName: file.name, size: file.length, mimeType: type) ??
        (avatarImageTypes.contains(type)
            ? null
            : UploadRejection.typeNotAllowed);
    if (rejection != null) return rejection;
    final builder = BytesBuilder(copy: false);
    await file.openRead().forEach(builder.add);
    if (isClosed) return null;
    final bytes = avatarWithoutLocation(
      builder.takeBytes(),
      name: file.name,
      mimeType: type,
    );
    if (bytes == null) return UploadRejection.typeNotAllowed;
    emit(
      state.copyWith(
        avatarDraft: () => AvatarFileDraft(file.name, bytes, type),
        avatarFailure: () => null,
      ),
    );
    return null;
  }

  /// Adres `http(s)` jako nowy awatar; inny tekst to fałsz i błąd w
  /// [ProfileState.avatarFailure].
  bool chooseAvatarUrl(String address, {Uint8List? preview}) {
    final uri = _avatarUrl(address);
    if (uri == null) return false;
    emit(
      state.copyWith(
        avatarDraft: () => AvatarUrlDraft(uri, preview: preview),
        avatarFailure: () => null,
      ),
    );
    return true;
  }

  void chooseAvatarReset() => emit(
    state.copyWith(
      avatarDraft: () => const AvatarResetDraft(),
      avatarFailure: () => null,
    ),
  );

  /// Odrzuca wybrany, niezapisany awatar.
  void clearAvatarDraft() =>
      emit(state.copyWith(avatarDraft: () => null, avatarFailure: () => null));

  Uri? _avatarUrl(String address) {
    final uri = Uri.tryParse(address.trim());
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      return uri;
    }
    emit(
      state.copyWith(
        avatarFailure: () => const Failure(
          FailureKind.server,
          code: ProfileErrorCodes.invalidAvatarUrl,
        ),
      ),
    );
    return null;
  }

  /// Awatar z pliku. [read] daje treść od początku przy każdym wywołaniu.
  Future<bool> setAvatarFromFile({
    required String fileName,
    required int length,
    required Stream<List<int>> Function() read,
    String? mimeType,
  }) => _avatar(
    () => _rest.setAvatarFromFile(
      fileName: fileName,
      length: length,
      read: read,
      mimeType: mimeType,
    ),
  );

  /// Awatar z adresu `http(s)`; inny tekst to fałsz bez żądania.
  Future<bool> setAvatarFromUrl(String address) {
    final uri = _avatarUrl(address);
    if (uri == null) return Future.value(false);
    return _avatar(() => _rest.setAvatarFromUrl(uri));
  }

  Future<bool> resetAvatar() => _avatar(_rest.resetAvatar);

  Future<bool> _avatar(Future<void> Function() action) async {
    if (state.avatarBusy || !state.rules.avatar) return false;
    emit(state.copyWith(avatarBusy: true, avatarFailure: () => null));
    try {
      await action();
      if (isClosed) return true;
      emit(
        state.copyWith(
          avatarBusy: false,
          avatarRevision: state.avatarRevision + 1,
        ),
      );
      return true;
    } on RcException catch (error) {
      if (isClosed) return false;
      emit(
        state.copyWith(
          avatarBusy: false,
          avatarFailure: () => Failure.fromRc(error),
        ),
      );
      return false;
    }
  }

  @override
  Future<void> close() async {
    _usernameTimer?.cancel();
    _pending = null;
    await _events.cancel();
    await _settings?.cancel();
    return super.close();
  }
}
