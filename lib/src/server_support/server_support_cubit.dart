import 'package:flutchat/src/server_support/signature.dart';
import 'package:flutchat/src/server_support/supported_versions.dart';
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

  Future<VersionSupport> check(Uri baseUrl) async {
    final Json info;
    try {
      info = await _api.serverInfo(baseUrl);
    } on RcException {
      return VersionSupport.unknown;
    }
    return evaluate(info);
  }

  /// Ocena gotowej odpowiedzi `/api/info`.
  Future<VersionSupport> evaluate(Json info) async {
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
  Future<void> check(Uri baseUrl) async {
    final number = ++_check;
    if (!isClosed && state != VersionSupport.unknown) {
      emit(VersionSupport.unknown);
    }
    final result = await _checker.check(baseUrl);
    if (!isClosed && number == _check) emit(result);
  }
}
