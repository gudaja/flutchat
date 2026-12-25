import 'package:freezed_annotation/freezed_annotation.dart';

part 'server.freezed.dart';

/// Rozpoznany serwer Rocket.Chat.
@freezed
abstract class ServerInfo with _$ServerInfo {
  const factory ServerInfo({
    /// Adres bez końcowego `/`; może zawierać podkatalog.
    required Uri baseUrl,

    /// Wersja `major.minor`, np. `9.1` (tyle serwer podaje bez logowania).
    required String version,

    /// Nazwa serwera (`Site_Name`); null, gdy pusta albo nieznana.
    String? name,

    /// Logo serwera (`Assets_logo`); null, gdy go nie ma albo nie dało się go odczytać.
    ServerLogo? logo,
  }) = _ServerInfo;

  const ServerInfo._();

  /// Czy klient wspiera tę wersję serwera. [ServerVersionSupport.outdated] to ostrzeżenie,
  /// nie blokada: serwer działa, ale część funkcji może zawodzić.
  ServerVersionSupport get versionSupport => ServerVersionSupport.of(version);
}

/// Ocena wersji serwera względem [minimumServerVersion].
enum ServerVersionSupport {
  supported,

  /// Starsza niż najstarsza wspierana.
  outdated,

  /// Wersji nie da się odczytać.
  unknown;

  /// Ocena napisu wersji (`9.1`, `9.1.2`, `10.0.0-rc.1`); liczą się tylko `major.minor`.
  static ServerVersionSupport of(String version) {
    final match = RegExp(r'^\s*v?(\d+)\.(\d+)').firstMatch(version);
    if (match == null) return unknown;
    final major = int.parse(match.group(1)!);
    final minor = int.parse(match.group(2)!);
    const minimum = minimumServerVersion;
    final older =
        major < minimum.major ||
        (major == minimum.major && minor < minimum.minor);
    return older ? outdated : supported;
  }
}

/// Najstarsza wersja serwera, z którą klient działa w pełni. Klient opiera się na kształtach
/// błędów z 9.0 (`errorType: error-forbidden`, research/01 §0.5). Historia działa też na 8.8, bez
/// `rooms.history` (dodanego w 8.9).
const minimumServerVersion = (major: 9, minor: 0);

/// Logo serwera: pełny adres obrazka.
@freezed
abstract class ServerLogo with _$ServerLogo {
  const factory ServerLogo({
    required Uri url,

    /// Obrazek wektorowy (SVG): do narysowania potrzebny jest inny dekoder niż dla bitmap.
    required bool isSvg,

    /// Logo domyślne serwera (`defaultUrl`), czyli znak Rocket.Chat, a nie własne logo
    /// przestrzeni roboczej.
    @Default(false) bool isDefault,
  }) = _ServerLogo;
}

/// Licencja serwera i jej moduły, tak jak widzi je zwykły użytkownik (`licenses.info`).
@freezed
abstract class ServerLicense with _$ServerLicense {
  const factory ServerLicense({
    required LicenseStatus status,

    /// Aktywne moduły płatne, np. `read-receipt`, `auditing`.
    @Default(<String>{}) Set<String> modules,
    @Default(false) bool trial,
  }) = _ServerLicense;

  const ServerLicense._();

  /// Licencji nie udało się sprawdzić (błąd, brak endpointu, starszy serwer).
  static const unknown = ServerLicense(status: LicenseStatus.unknown);

  bool hasModule(String module) => modules.contains(module);
}

enum LicenseStatus {
  /// Nie wiadomo; funkcje płatne traktuj jak niedostępne, ale nie blokuj reszty.
  unknown,

  /// Bez ważnej licencji (wersja Community).
  community,

  /// Ważna licencja płatna.
  licensed,
}

/// Publiczne ustawienia serwera z dostępem przez nazwę i wartości domyślne.
class ServerSettings {
  const ServerSettings(this.values);

  final Map<String, Object?> values;

  bool flag(String id, {bool orElse = false}) => switch (values[id]) {
    final bool value => value,
    _ => orElse,
  };

  int integer(String id, {int orElse = 0}) => switch (values[id]) {
    final num value => value.toInt(),
    _ => orElse,
  };

  String text(String id, {String orElse = ''}) => switch (values[id]) {
    final String value => value,
    _ => orElse,
  };

  bool get useRealName => flag('UI_Use_Real_Name');
  bool get showLoginForm => flag('Accounts_ShowFormLogin', orElse: true);
  int get maxMessageLength => integer('Message_MaxAllowedSize', orElse: 5000);
  int get maxFileSize => integer('FileUpload_MaxFileSize', orElse: -1);
  Duration get messageGroupingPeriod =>
      Duration(seconds: integer('Message_GroupingPeriod', orElse: 300));

  /// Nowe ustawienia z nałożoną zmianą ze strumienia.
  ServerSettings withValue(String id, Object? value) =>
      ServerSettings({...values, id: value});
}
