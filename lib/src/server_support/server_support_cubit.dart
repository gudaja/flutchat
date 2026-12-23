import 'dart:async';

import 'package:flutchat/src/server_support/signature.dart';
import 'package:flutchat/src/server_support/supported_versions.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Sprawdzenie obsługiwanej wersji serwera (KS-12): `/api/info` → podpisana lista
/// `supportedVersions` → podpis kluczem Rocket.Chat → ocena wersji.
///
/// Tylko ostrzeżenie: wynik nigdy nie blokuje logowania ani pracy. Każdy błąd (sieć, brak
/// listy, zły podpis) daje [VersionSupport.unknown], czyli brak ostrzeżenia.
///
/// Różnice wobec oficjalnego klienta mobilnego, który przy braku listy z serwera pyta
/// `releases.rocket.chat` i ma wbudowaną listę: nie wysyłamy nic do zewnętrznej usługi
/// (identyfikator i domena serwera to dane użytkownika) i nie mamy wbudowanej listy, która
/// starzałaby się z wersją aplikacji.
class ServerSupportChecker {
  ServerSupportChecker({
    required this._api,
    SupportedVersionsVerifier? verifier,
    DateTime Function()? clock,
  }) : _verifier = verifier ?? RocketChatSignatureVerifier(),
       _clock = clock ?? DateTime.now;

  final RcExternalAuthApi _api;
  final SupportedVersionsVerifier _verifier;
  final DateTime Function() _clock;

  /// [roles]: globalne role użytkownika, do komunikatów tylko dla wybranych ról (null: bez
  /// sprawdzania).
  Future<VersionSupport> check(Uri baseUrl, {Iterable<String>? roles}) async {
    final Json info;
    try {
      info = await _api.serverInfo(baseUrl);
    } on RcException {
      return VersionSupport.unknown;
    }
    return evaluate(info, roles: roles);
  }

  /// Ocena gotowej odpowiedzi `/api/info`.
  Future<VersionSupport> evaluate(Json info, {Iterable<String>? roles}) async {
    final version = info['version'];
    final jwt = switch (info['supportedVersions']) {
      {'signed': final String signed} => signed,
      _ => null,
    };
    if (version is! String || jwt == null) return VersionSupport.unknown;
    final signed = parseSupportedVersionsJwt(jwt);
    if (signed == null || signed.algorithm != 'RS256') {
      return VersionSupport.unknown;
    }
    if (!await _verifier.verify(signed.signingInput, signed.signature)) {
      return VersionSupport.unknown;
    }
    return evaluateSupportedVersions(
      signed.data,
      serverVersion: version,
      now: _clock(),
      roles: roles,
    ).withServerVersion(version);
  }
}

/// Stan ostrzeżenia o wersji serwera dla ekranu (baner); [VersionSupport.unknown] do czasu
/// sprawdzenia i przy każdym błędzie.
class ServerSupportCubit extends Cubit<VersionSupport> {
  ServerSupportCubit(this._checker) : super(VersionSupport.unknown);

  final ServerSupportChecker _checker;
  int _check = 0;

  /// Sprawdza [baseUrl] (po wejściu na konto i po każdej zmianie konta). Baner poprzedniego
  /// serwera znika od razu, a spóźniony wynik wcześniejszego sprawdzenia jest pomijany.
  /// Ponowne sprawdzenie tego samego serwera ([keep]) nie chowa najpierw ostrzeżenia.
  Future<void> check(
    Uri baseUrl, {
    Iterable<String>? roles,
    bool keep = false,
  }) async {
    final number = ++_check;
    if (!keep && !isClosed && state != VersionSupport.unknown) {
      emit(VersionSupport.unknown);
    }
    final result = await _checker.check(baseUrl, roles: roles);
    if (!isClosed && number == _check) emit(result);
  }
}

/// Jak długo zamknięte ostrzeżenie o wersji serwera zostaje ukryte (KS-12: raz na dobę).
const supportNoticePause = Duration(days: 1);

/// Pamięć zamkniętych ostrzeżeń o wersji serwera: serwer → stan i chwila zamknięcia (zegar
/// urządzenia; to tylko przerwa w pokazywaniu, nie dane z serwera). Zamknięte ostrzeżenie
/// wraca po [supportNoticePause] albo od razu, gdy stan się pogorszy (koniec wsparcia).
abstract class SupportNoticeMemory {
  /// Zapisany wpis `<stan> <czas ISO>` dla [server]; null: brak.
  String? read(String server);
  void write(String server, String value);

  bool hidden(
    String server,
    VersionSupportStatus status, {
    required DateTime now,
  }) {
    final value = read(server);
    if (value == null) return false;
    final space = value.indexOf(' ');
    if (space <= 0) return false;
    if (value.substring(0, space) != status.name) return false;
    final at = DateTime.tryParse(value.substring(space + 1));
    if (at == null || at.isAfter(now)) return false;
    return now.difference(at) < supportNoticePause;
  }

  void dismiss(String server, VersionSupportStatus status, DateTime at) =>
      write(server, '${status.name} ${at.toUtc().toIso8601String()}');
}

/// [SupportNoticeMemory] w mapie (testy; zapas bez magazynu ustawień, do końca procesu).
class MemorySupportNoticeMemory extends SupportNoticeMemory {
  MemorySupportNoticeMemory([Map<String, String>? store])
    : _store = store ?? {};

  final Map<String, String> _store;

  @override
  String? read(String server) => _store[server];

  @override
  void write(String server, String value) => _store[server] = value;
}

/// [SupportNoticeMemory] w ustawieniach urządzenia: przetrwa ponowne uruchomienie.
class SettingsSupportNoticeMemory extends SupportNoticeMemory {
  SettingsSupportNoticeMemory(this._settings);

  final SettingsCubit _settings;

  @override
  String? read(String server) => _settings.supportNotice(server);

  @override
  void write(String server, String value) =>
      unawaited(_settings.setSupportNotice(server, value));
}
