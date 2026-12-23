import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Komunikat o kończącym się wsparciu z listy `supportedVersions` (klucze do słownika i18n).
@immutable
final class SupportMessage {
  const SupportMessage({
    required this.remainingDays,
    required this.title,
    required this.subtitle,
    required this.description,
    this.link = '',
    this.roles = const [],
    this.params = const {},
  });

  static SupportMessage? fromJson(Object? json) => switch (json) {
    {'remainingDays': final num days, 'title': final String title}
        when days.isFinite =>
      SupportMessage(
        remainingDays: days.toInt(),
        title: title,
        subtitle: _text(json['subtitle']),
        description: _text(json['description']),
        link: _text(json['link']),
        roles: [
          if (json['roles'] case final List<Object?> roles)
            for (final role in roles)
              if (role is String) role,
        ],
        params: {
          if (json['params'] case final Map<Object?, Object?> params)
            for (final MapEntry(:key, :value) in params.entries)
              if (key is String && (value is String || value is num))
                key: '$value',
        },
      ),
    _ => null,
  };

  /// Komunikat obowiązuje, gdy do końca wsparcia zostało tyle dni albo mniej.
  final int remainingDays;
  final String title;
  final String subtitle;
  final String description;
  final String link;

  /// Role, dla których jest komunikat (np. `admin`); pusta lista: dla wszystkich.
  final List<String> roles;

  /// Wartości do `{{nazwa}}` w tekstach komunikatu (np. `minimumSupportedVersion`).
  final Map<String, String> params;

  /// Komunikat dotyczy użytkownika z rolami [userRoles] (null: role nieznane, wszystkie).
  bool appliesTo(Iterable<String>? userRoles) =>
      userRoles == null || roles.isEmpty || roles.any(userRoles.contains);

  @override
  bool operator ==(Object other) =>
      other is SupportMessage &&
      other.remainingDays == remainingDays &&
      other.title == title &&
      other.subtitle == subtitle &&
      other.description == description &&
      other.link == link &&
      listEquals(other.roles, roles) &&
      mapEquals(other.params, params);

  @override
  int get hashCode => Object.hash(
    remainingDays,
    title,
    subtitle,
    description,
    link,
    Object.hashAll(roles),
    Object.hashAllUnordered(params.entries.map((e) => (e.key, e.value))),
  );
}

/// Wersja z listy: `version` (np. `9.1.2`) i koniec wsparcia.
@immutable
final class SupportedVersion {
  const SupportedVersion({
    required this.version,
    required this.expiration,
    this.messages = const [],
  });

  final String version;
  final DateTime expiration;
  final List<SupportMessage> messages;
}

/// Zawartość podpisanego `supportedVersions` (JWT z `/api/info`).
@immutable
final class SupportedVersions {
  const SupportedVersions({
    required this.timestamp,
    this.versions = const [],
    this.exceptions = const [],
    this.messages = const [],
    this.exceptionMessages = const [],
    this.enforcementStartDate,
    this.i18n = const {},
  });

  /// Rozkłada ładunek JWT; null, gdy brakuje listy wersji albo znacznika czasu.
  static SupportedVersions? fromJson(Json json) {
    final timestamp = DateTime.tryParse(_text(json['timestamp']));
    final versions = json['versions'];
    if (timestamp == null || versions is! List<Object?>) return null;
    final exceptions = switch (json['exceptions']) {
      final Json e => e,
      _ => const <String, Object?>{},
    };
    return SupportedVersions(
      timestamp: timestamp,
      versions: _versions(versions),
      exceptions: _versions(exceptions['versions']),
      messages: _messages(json['messages']),
      exceptionMessages: _messages(exceptions['messages']),
      enforcementStartDate: DateTime.tryParse(
        _text(json['enforcementStartDate']),
      ),
      i18n: {
        if (json['i18n'] case final Json languages)
          for (final MapEntry(:key, :value) in languages.entries)
            if (value is Json)
              key: {
                for (final MapEntry(key: k, value: v) in value.entries)
                  if (v is String) k: v,
              },
      },
    );
  }

  static List<SupportedVersion> _versions(Object? json) => [
    if (json is List<Object?>)
      for (final item in json)
        if (item case {
          'version': final String version,
          'expiration': final String expiration,
        })
          if (DateTime.tryParse(expiration) case final date?)
            SupportedVersion(
              version: version,
              expiration: date,
              messages: _messages((item as Json)['messages']),
            ),
  ];

  static List<SupportMessage> _messages(Object? json) => [
    if (json is List<Object?>)
      for (final item in json) ?SupportMessage.fromJson(item),
  ];

  final DateTime timestamp;
  final List<SupportedVersion> versions;
  final List<SupportedVersion> exceptions;
  final List<SupportMessage> messages;
  final List<SupportMessage> exceptionMessages;

  /// Przed tą datą wygasła wersja daje tylko ostrzeżenie (przejściowe w oryginale).
  final DateTime? enforcementStartDate;

  /// Język → klucz → tekst (`en`, `es`, `pt-BR`; polskiego serwer nie wysyła).
  final Map<String, Map<String, String>> i18n;
}

/// Rozłożony JWT: ładunek, dane do sprawdzenia podpisu i sam podpis.
@immutable
final class SignedSupportedVersions {
  const SignedSupportedVersions({
    required this.data,
    required this.signingInput,
    required this.signature,
    required this.algorithm,
  });

  final SupportedVersions data;

  /// `nagłówek.ładunek` (ASCII), który podpisano.
  final Uint8List signingInput;
  final Uint8List signature;

  /// `alg` z nagłówka (oczekiwany `RS256`).
  final String algorithm;
}

/// Rozkłada JWT `supportedVersions.signed`; null, gdy nie jest poprawnym JWT z listą wersji.
SignedSupportedVersions? parseSupportedVersionsJwt(String jwt) {
  final parts = jwt.trim().split('.');
  if (parts.length != 3) return null;
  try {
    final header = jsonDecode(utf8.decode(_base64Url(parts[0])));
    final payload = jsonDecode(utf8.decode(_base64Url(parts[1])));
    if (header is! Json || payload is! Json) return null;
    final data = SupportedVersions.fromJson(payload);
    if (data == null) return null;
    return SignedSupportedVersions(
      data: data,
      signingInput: ascii.encode('${parts[0]}.${parts[1]}'),
      signature: _base64Url(parts[2]),
      algorithm: _text(header['alg']),
    );
  } on FormatException {
    return null;
  }
}

/// Napis z JSON albo pusty. Ładunek jest rozkładany przed sprawdzeniem podpisu, więc może
/// pochodzić od dowolnego serwera: rzutowanie `as String?` rzuciłoby TypeError.
String _text(Object? value) => value is String ? value : '';

Uint8List _base64Url(String part) =>
    base64Url.decode(part.padRight((part.length + 3) ~/ 4 * 4, '='));

/// Ocena wsparcia wersji serwera (KS-12). Zawsze tylko ostrzeżenie, nigdy blokada.
enum VersionSupportStatus {
  /// Wersja wspierana.
  supported,

  /// Wsparcie wkrótce się kończy ([VersionSupport.remainingDays]).
  ending,

  /// Wersja już niewspierana przez Rocket.Chat (oficjalne aplikacje odłączają serwer).
  unsupported,

  /// Nie wiadomo: brak listy, zły podpis albo nieczytelna wersja serwera.
  unknown,
}

@immutable
final class VersionSupport {
  const VersionSupport({
    required this.status,
    this.expiration,
    this.remainingDays,
    this.message,
    this.i18n = const {},
    this.serverVersion = '',
  });

  static const unknown = VersionSupport(status: VersionSupportStatus.unknown);

  /// Pełna wersja serwera z `/api/info` (np. `7.4.1`), do `{{instance_version}}` w [text];
  /// pusta, gdy nieznana.
  final String serverVersion;

  /// Ta sama ocena z wersją serwera.
  VersionSupport withServerVersion(String version) =>
      status == VersionSupportStatus.unknown
      ? this
      : VersionSupport(
          status: status,
          expiration: expiration,
          remainingDays: remainingDays,
          message: message,
          i18n: i18n,
          serverVersion: version,
        );

  final VersionSupportStatus status;

  /// Koniec wsparcia (dla [VersionSupportStatus.ending] i [VersionSupportStatus.supported]).
  final DateTime? expiration;

  /// Pełne dni do końca wsparcia (0 w ostatnim dniu), gdy znane.
  final int? remainingDays;

  /// Komunikat serwera Rocket.Chat Cloud dla tej sytuacji (klucze do [i18n]).
  final SupportMessage? message;
  final Map<String, Map<String, String>> i18n;

  /// Tekst komunikatu w języku [language] (inaczej angielski), z podstawionymi
  /// parametrami komunikatu ([SupportMessage.params]), `{{instance_version}}`,
  /// `{{instance_domain}}` i `{{remaining_days}}`. Klucz bez tłumaczenia zostaje kluczem;
  /// ekran może zamiast tego pokazać własny tekst.
  String text(
    String key, {
    required String language,
    String version = '',
    String domain = '',
  }) {
    final dictionary = i18n[language] ?? i18n['en'] ?? const {};
    var template = dictionary[key] ?? key;
    for (final MapEntry(key: name, :value)
        in (message?.params ?? const <String, String>{}).entries) {
      template = template.replaceAll('{{$name}}', value);
    }
    return template
        .replaceAll('{{instance_version}}', version)
        .replaceAll('{{instance_domain}}', domain)
        .replaceAll('{{remaining_days}}', '${remainingDays ?? ''}');
  }

  @override
  bool operator ==(Object other) =>
      other is VersionSupport &&
      other.status == status &&
      other.expiration == expiration &&
      other.remainingDays == remainingDays &&
      other.message == message &&
      other.serverVersion == serverVersion;

  @override
  int get hashCode =>
      Object.hash(status, expiration, remainingDays, message, serverVersion);

  @override
  String toString() =>
      'VersionSupport(${status.name}, $expiration, dni: $remainingDays)';
}

/// Ostrzegamy też bez komunikatu z listy, gdy do końca wsparcia zostało tyle albo mniej.
const supportWarningPeriod = Duration(days: 30);

/// Ocena wersji [serverVersion] (np. `9.1` z `/api/info`) według [data] na chwilę [now].
///
/// Komunikaty z rolami (w 9.1 lista ma je tylko dla `admin`) dostaje tylko użytkownik
/// z jedną z nich ([roles]; null: bez sprawdzania ról). Pozostali dostają tę samą ocenę
/// z własnym tekstem aplikacji.
///
/// Algorytm jak w kliencie mobilnym (`checkSupportedVersions.ts`): pierwsza wersja z listy
/// o tym samym `major.minor` (wyjątki mają pierwszeństwo), komunikat z najmniejszym progiem
/// `remainingDays`, który już obowiązuje; brak wersji na liście albo data w przeszłości to
/// [VersionSupportStatus.unsupported], chyba że `enforcementStartDate` jest jeszcze przed nami.
/// Dodatkowo [VersionSupportStatus.ending] w ostatnich [warningPeriod] przed końcem.
VersionSupport evaluateSupportedVersions(
  SupportedVersions data, {
  required String serverVersion,
  required DateTime now,
  Duration warningPeriod = supportWarningPeriod,
  Iterable<String>? roles,
}) {
  final minor = _majorMinor(serverVersion);
  if (minor == null) return VersionSupport.unknown;
  bool matches(SupportedVersion v) => _majorMinor(v.version) == minor;
  final exception = data.exceptions.where(matches).firstOrNull;
  final version = data.versions.where(matches).firstOrNull;
  final listed = exception != null
      ? (exception.messages.isNotEmpty
            ? exception.messages
            : data.exceptionMessages)
      : (version?.messages.isNotEmpty ?? false)
      ? version!.messages
      : data.messages;
  final messages = [
    for (final message in listed)
      if (message.appliesTo(roles)) message,
  ];
  final expiration = exception?.expiration ?? version?.expiration;

  if (expiration == null || expiration.isBefore(now)) {
    final enforcement = data.enforcementStartDate;
    if (enforcement != null && enforcement.isAfter(now)) {
      return VersionSupport(
        status: VersionSupportStatus.ending,
        expiration: enforcement,
        remainingDays: _days(now, enforcement),
        message: _message(messages, enforcement, now),
        i18n: data.i18n,
      );
    }
    return VersionSupport(
      status: VersionSupportStatus.unsupported,
      expiration: expiration,
      i18n: data.i18n,
    );
  }
  final message = _message(messages, expiration, now);
  final remaining = _days(now, expiration);
  final ending = message != null || expiration.difference(now) <= warningPeriod;
  return VersionSupport(
    status: ending
        ? VersionSupportStatus.ending
        : VersionSupportStatus.supported,
    expiration: expiration,
    remainingDays: remaining,
    message: message,
    i18n: data.i18n,
  );
}

int _days(DateTime from, DateTime to) => to.difference(from).inDays;

/// Komunikat z najmniejszym progiem, który już obowiązuje (godziny do końca ≤ próg × 24).
SupportMessage? _message(
  List<SupportMessage> messages,
  DateTime expiration,
  DateTime now,
) {
  final hours = expiration.difference(now).inHours;
  final sorted = [...messages]
    ..sort((a, b) => a.remainingDays.compareTo(b.remainingDays));
  return sorted.where((m) => hours <= m.remainingDays * 24).firstOrNull;
}

/// `major.minor` z napisu wersji (`9.1`, `9.1.2`, `v9.1.0-rc.5`), albo null.
(int, int)? _majorMinor(String version) {
  final match = RegExp(r'^\s*v?(\d+)\.(\d+)').firstMatch(version);
  if (match == null) return null;
  // `version` z `/api/info` nie jest podpisane: zbyt długa liczba to null, nie wyjątek.
  final major = int.tryParse(match.group(1)!);
  final minor = int.tryParse(match.group(2)!);
  if (major == null || minor == null) return null;
  return (major, minor);
}
