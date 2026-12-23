import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/server.dart';

// Dostęp do konta (zadanie f5-profil): rejestracja, reset hasła i zaproszenia.

/// Tryb rejestracji z `Accounts_RegistrationForm`.
enum RegistrationMode {
  /// Każdy może założyć konto.
  public,

  /// Tylko z sekretnym adresem (`/register/<sekret>`) albo ważnym tokenem zaproszenia.
  secretUrl,

  /// Rejestracja wyłączona.
  disabled;

  /// Nieznana wartość to [disabled]: lepiej nie pokazać formularza, niż pokazać zbędny.
  static RegistrationMode parse(Object? value) => switch (value) {
    'Public' => public,
    'Secret URL' => secretUrl,
    _ => disabled,
  };
}

/// Rodzaj pola własnego formularza rejestracji.
enum CustomFieldType { text, select }

/// Powód odrzucenia wartości pola własnego (jak `validateCustomFields` na serwerze).
enum CustomFieldError { required, notAnOption, tooShort, tooLong }

/// Pole własne formularza rejestracji z `Accounts_CustomFields` (JSON w napisie).
@immutable
final class CustomFieldDefinition {
  const CustomFieldDefinition({
    required this.name,
    this.label,
    this.type = CustomFieldType.text,
    this.required = false,
    this.defaultValue,
    this.options = const [],
    this.minLength,
    this.maxLength,
  });

  factory CustomFieldDefinition._fromJson(String name, Json json) =>
      CustomFieldDefinition(
        name: name,
        label: switch (json['label']) {
          final String label when label.trim().isNotEmpty => label.trim(),
          _ => null,
        },
        type: json['type'] == 'select'
            ? CustomFieldType.select
            : CustomFieldType.text,
        required: json['required'] == true,
        defaultValue: switch (json['defaultValue']) {
          final String value => value,
          final num value => '$value',
          _ => null,
        },
        options: [
          for (final option in json['options'] as List<Object?>? ?? const [])
            if (option is String) option,
        ],
        minLength: (json['minLength'] as num?)?.toInt(),
        maxLength: (json['maxLength'] as num?)?.toInt(),
      );

  /// Pola z wartości ustawienia, w kolejności z JSON. Pusty albo zły JSON daje pustą listę
  /// (serwer przy pustym ustawieniu przyjmuje dowolne pola, a przy złym odrzuca rejestrację
  /// z polami, więc bez pól formularz i tak działa).
  static List<CustomFieldDefinition> parse(Object? value) {
    if (value is! String || value.trim().isEmpty) return const [];
    final Object? decoded;
    try {
      decoded = jsonDecode(value);
    } on FormatException {
      return const [];
    }
    if (decoded is! Json) return const [];
    return [
      for (final MapEntry(:key, :value) in decoded.entries)
        if (value is Json) CustomFieldDefinition._fromJson(key, value),
    ];
  }

  /// Klucz pola w `customFields` (wysyłany na serwer).
  final String name;

  /// Etykieta ustawiona przez administratora (`label`); null, gdy jej nie ma.
  final String? label;

  /// Tekst do pokazania przy polu: [label], a bez niej [name] (jak klient web 9.1.2,
  /// `CustomFieldsForm.tsx`).
  String get title => label ?? name;
  final CustomFieldType type;
  final bool required;
  final String? defaultValue;

  /// Dozwolone wartości pola [CustomFieldType.select].
  final List<String> options;
  final int? minLength;
  final int? maxLength;

  /// Błąd wartości albo null, gdy serwer ją przyjmie.
  CustomFieldError? validate(String? value) {
    final text = (value ?? '').trim();
    if (required && text.isEmpty) return CustomFieldError.required;
    if (type == CustomFieldType.select && !options.contains(value)) {
      return CustomFieldError.notAnOption;
    }
    final max = maxLength;
    if (max != null && max > 0 && text.length > max) {
      return CustomFieldError.tooLong;
    }
    final min = minLength;
    if (min != null && min > 0 && text.isNotEmpty && text.length < min) {
      return CustomFieldError.tooShort;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is CustomFieldDefinition &&
      other.name == name &&
      other.label == label &&
      other.type == type &&
      other.required == required &&
      other.defaultValue == defaultValue &&
      _listEquals(other.options, options) &&
      other.minLength == minLength &&
      other.maxLength == maxLength;

  @override
  int get hashCode => Object.hash(
    name,
    label,
    type,
    required,
    defaultValue,
    Object.hashAll(options),
    minLength,
    maxLength,
  );

  @override
  String toString() => 'CustomFieldDefinition($name, ${type.name})';
}

/// Odmowa serwera dla pola własnego (`error-user-registration-custom-field`) rozpoznana
/// z tekstu `reason` (`RcApiException.serverReason`). Serwer 9.1.2 (`validateCustomFields.js`) pisze
/// go po angielsku z nazwą pola, np. „Field dzial is required”; tak samo przy rejestracji
/// i przy zapisie profilu.
@immutable
final class CustomFieldRejection {
  const CustomFieldRejection({
    required this.field,
    required this.error,
    this.limit,
  });

  /// Pole, którego dotyczy odmowa, albo null, gdy tekst nie pasuje do żadnego z [fields].
  static CustomFieldRejection? parse(
    String? reason,
    List<CustomFieldDefinition> fields,
  ) {
    if (reason == null) return null;
    final text = reason.trim();
    for (final field in fields) {
      final name = field.name;
      if (text == 'Field $name is required') {
        return CustomFieldRejection(
          field: field,
          error: CustomFieldError.required,
        );
      }
      if (text == 'Value for field $name is invalid') {
        return CustomFieldRejection(
          field: field,
          error: CustomFieldError.notAnOption,
        );
      }
      for (final (prefix, error) in [
        ('Max length of field $name ', CustomFieldError.tooLong),
        ('Min length of field $name ', CustomFieldError.tooShort),
      ]) {
        if (!text.startsWith(prefix)) continue;
        final limit = int.tryParse(text.substring(prefix.length));
        if (limit != null) {
          return CustomFieldRejection(field: field, error: error, limit: limit);
        }
      }
    }
    return null;
  }

  final CustomFieldDefinition field;
  final CustomFieldError error;

  /// Granica długości z tekstu serwera przy [CustomFieldError.tooLong] i
  /// [CustomFieldError.tooShort] (może być nowsza niż ta z ustawień w pamięci).
  final int? limit;

  @override
  bool operator ==(Object other) =>
      other is CustomFieldRejection &&
      other.field == field &&
      other.error == error &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(field, error, limit);

  @override
  String toString() =>
      'CustomFieldRejection(${field.name}, ${error.name}, $limit)';
}

/// Ustawienia publiczne serwera dotyczące rejestracji i resetu hasła.
@immutable
final class RegistrationSettings {
  const RegistrationSettings({
    this.mode = RegistrationMode.disabled,
    this.requireName = true,
    this.requirePasswordConfirmation = true,
    this.manualApproval = false,
    this.emailVerification = false,
    this.customFields = const [],
    this.disabledText = '',
    this.passwordReset = true,
  });

  factory RegistrationSettings.of(
    ServerSettings settings,
  ) => RegistrationSettings(
    mode: RegistrationMode.parse(settings.values['Accounts_RegistrationForm']),
    requireName: settings.flag('Accounts_RequireNameForSignUp', orElse: true),
    requirePasswordConfirmation: settings.flag(
      'Accounts_RequirePasswordConfirmation',
      orElse: true,
    ),
    manualApproval: settings.flag('Accounts_ManuallyApproveNewUsers'),
    emailVerification: settings.flag('Accounts_EmailVerification'),
    customFields: CustomFieldDefinition.parse(
      settings.values['Accounts_CustomFields'],
    ),
    disabledText: settings.text(
      'Accounts_RegistrationForm_LinkReplacementText',
    ),
    passwordReset: settings.flag('Accounts_PasswordReset', orElse: true),
  );

  final RegistrationMode mode;

  /// `Accounts_RequireNameForSignUp`.
  final bool requireName;

  /// `Accounts_RequirePasswordConfirmation`: formularz pyta o hasło drugi raz.
  final bool requirePasswordConfirmation;

  /// `Accounts_ManuallyApproveNewUsers`: nowe konto czeka na administratora, formularz pyta
  /// o powód.
  final bool manualApproval;

  /// `Accounts_EmailVerification`: przed logowaniem trzeba potwierdzić adres.
  final bool emailVerification;
  final List<CustomFieldDefinition> customFields;

  /// Tekst administratora pokazywany zamiast rejestracji, gdy jest wyłączona.
  final String disabledText;

  /// `Accounts_PasswordReset`: można poprosić o reset hasła.
  final bool passwordReset;

  @override
  bool operator ==(Object other) =>
      other is RegistrationSettings &&
      other.mode == mode &&
      other.requireName == requireName &&
      other.requirePasswordConfirmation == requirePasswordConfirmation &&
      other.manualApproval == manualApproval &&
      other.emailVerification == emailVerification &&
      _listEquals(other.customFields, customFields) &&
      other.disabledText == disabledText &&
      other.passwordReset == passwordReset;

  @override
  int get hashCode => Object.hash(
    mode,
    requireName,
    requirePasswordConfirmation,
    manualApproval,
    emailVerification,
    Object.hashAll(customFields),
    disabledText,
    passwordReset,
  );

  @override
  String toString() => 'RegistrationSettings(${mode.name})';
}

/// Dane rejestracji (`users.register`). [toString] nie pokazuje hasła.
@immutable
final class RegistrationRequest {
  const RegistrationRequest({
    required this.username,
    required this.name,
    required this.email,
    required this.password,
    this.secret,
    this.reason,
    this.customFields = const {},
  });

  final String username;

  /// Serwer wymaga napisu (także pustego, gdy imię nie jest obowiązkowe).
  final String name;
  final String email;
  final String password;

  /// Sekret z adresu `/register/<sekret>` albo token zaproszenia (tryb
  /// [RegistrationMode.secretUrl]).
  final String? secret;

  /// Powód przy ręcznym zatwierdzaniu kont.
  final String? reason;
  final Map<String, String> customFields;

  /// Ciało żądania: hasło w polu `pass`, sekret w `secret`.
  Json toJson() => {
    'username': username,
    'name': name,
    'email': email,
    'pass': password,
    if (secret != null && secret!.isNotEmpty) 'secret': secret,
    if (reason != null && reason!.trim().isNotEmpty) 'reason': reason!.trim(),
    if (customFields.isNotEmpty) 'customFields': customFields,
  };

  @override
  String toString() => 'RegistrationRequest($username, $email, ***)';
}

/// Konto założone przez `users.register` (bez tokenu: trzeba się potem zalogować).
@immutable
final class RegisteredUser {
  const RegisteredUser({
    required this.id,
    required this.username,
    this.active = true,
  });

  factory RegisteredUser.fromJson(Json json) => RegisteredUser(
    id: json['_id']! as String,
    username: json['username'] as String? ?? '',
    active: json['active'] != false,
  );

  final String id;
  final String username;

  /// Fałsz, gdy konto czeka na zatwierdzenie przez administratora.
  final bool active;

  @override
  bool operator ==(Object other) =>
      other is RegisteredUser &&
      other.id == id &&
      other.username == username &&
      other.active == active;

  @override
  int get hashCode => Object.hash(id, username, active);

  @override
  String toString() => 'RegisteredUser($id, $username, active: $active)';
}

/// Kody błędów rejestracji i zaproszeń (kod serwera 9.1.2 i serwer testowy).
abstract final class AccountAccessErrorCodes {
  static const registrationDisabled = 'error-user-registration-disabled';
  static const registrationSecret = 'error-user-registration-secret';
  static const customField = 'error-user-registration-custom-field';
  static const passwordPolicy = 'error-password-policy-not-met';
  static const invalidEmail = 'error-invalid-email';
  static const invalidDomain = 'error-invalid-domain';
  static const invalidToken = 'error-invalid-token';
  static const inviteExpired = 'error-invite-expired';
  static const invalidRoom = 'error-invalid-room';
  static const userBanned = 'error-user-is-banned';
  static const roomTypeNotAllowed = 'error-room-type-not-allowed';
  static const invalidDays = 'invalid-number-of-days';
  static const invalidUses = 'invalid-number-of-uses';
}

/// Komunikaty `users.register` bez kodu błędu (serwer zwraca sam tekst).
abstract final class RegistrationMessages {
  static const usernameTaken = 'Username is already in use';
  static const emailTaken = 'Email already exists';
  static const usernameInvalid = 'The username provided is not valid';
  static const nameInvalid = 'Name contains invalid characters';
  static const resetDisabled = 'Password reset is not enabled';
}

/// Czasy ważności zaproszenia, które przyjmuje serwer (0: bez końca).
const inviteDays = [1, 7, 15, 30, 0];

/// Limity użyć zaproszenia, które przyjmuje serwer (0: bez limitu).
const inviteMaxUses = [1, 5, 10, 25, 50, 100, 0];

/// Zaproszenie do pokoju (`findOrCreateInvite`).
@immutable
final class Invite {
  const Invite({
    required this.id,
    required this.rid,
    required this.url,
    required this.days,
    required this.maxUses,
    this.uses = 0,
    this.expires,
    this.createdAt,
  });

  factory Invite.fromJson(Json json) => Invite(
    id: json['_id']! as String,
    rid: json['rid']! as String,
    url: json['url'] as String? ?? '',
    days: (json['days'] as num?)?.toInt() ?? 0,
    maxUses: (json['maxUses'] as num?)?.toInt() ?? 0,
    uses: (json['uses'] as num?)?.toInt() ?? 0,
    expires: parseRcDate(json['expires']),
    createdAt: parseRcDate(json['createdAt']),
  );

  /// Token zaproszenia.
  final String id;
  final String rid;

  /// Adres do udostępnienia: `https://go.rocket.chat/invite?host=…&path=invite%2F<token>`
  /// albo bezpośredni `<Site_Url>/invite/<token>` (`Accounts_Registration_InviteUrlType`).
  final String url;
  final int days;
  final int maxUses;
  final int uses;

  /// Koniec ważności; null: bez końca.
  final DateTime? expires;
  final DateTime? createdAt;

  @override
  bool operator ==(Object other) =>
      other is Invite &&
      other.id == id &&
      other.rid == rid &&
      other.url == url &&
      other.days == days &&
      other.maxUses == maxUses &&
      other.uses == uses &&
      other.expires == expires &&
      other.createdAt == createdAt;

  @override
  int get hashCode =>
      Object.hash(id, rid, url, days, maxUses, uses, expires, createdAt);

  /// Bez tokenu ([id]) i adresu, który go zawiera.
  @override
  String toString() => 'Invite($rid, $days d, $uses/$maxUses)';
}

/// Pokój, do którego dołączyło zaproszenie (`useInviteToken`).
@immutable
final class InviteRoom {
  const InviteRoom({
    required this.rid,
    required this.type,
    this.name,
    this.friendlyName,
    this.parentRoomId,
  });

  factory InviteRoom.fromJson(Json json) => InviteRoom(
    rid: json['rid']! as String,
    type: switch (json['t']) {
      'c' => RoomType.channel,
      'p' => RoomType.privateGroup,
      'd' => RoomType.direct,
      'l' => RoomType.omnichannel,
      _ => RoomType.unknown,
    },
    name: json['name'] as String?,
    friendlyName: json['fname'] as String?,
    parentRoomId: json['prid'] as String?,
  );

  final String rid;
  final RoomType type;
  final String? name;
  final String? friendlyName;

  /// Pokój nadrzędny, gdy zaproszenie prowadzi do dyskusji.
  final String? parentRoomId;

  @override
  bool operator ==(Object other) =>
      other is InviteRoom &&
      other.rid == rid &&
      other.type == type &&
      other.name == name &&
      other.friendlyName == friendlyName &&
      other.parentRoomId == parentRoomId;

  @override
  int get hashCode => Object.hash(rid, type, name, friendlyName, parentRoomId);

  @override
  String toString() => 'InviteRoom($rid, ${type.name}, $name)';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Adres e-mail w kształcie, który przyjmie serwer (`validateEmail` w stylu `basic`: jedna
/// małpa, coś przed nią i po niej), po przycięciu spacji. W odróżnieniu od serwera odrzuca
/// białe znaki w środku: żaden prawdziwy adres ich nie ma, a to częsta literówka.
bool isValidEmail(String email) =>
    RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(email.trim());
