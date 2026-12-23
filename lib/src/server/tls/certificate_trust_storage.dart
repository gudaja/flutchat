import 'dart:convert';

import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutchat/src/storage/secret_store_check_stub.dart'
    if (dart.library.io) 'package:flutchat/src/storage/secret_store_check_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Zgody i urzędy (dane jawne) w `SharedPreferences`, certyfikaty klienta z kluczem
/// prywatnym i hasłem w systemowym magazynie haseł.
///
/// Bez magazynu haseł (np. Linux bez Secret Service) certyfikat klienta jest tylko
/// w pamięci do końca działania programu ([clientsPersistent] fałsz).
final class DeviceCertificateTrustStorage implements CertificateTrustStorage {
  DeviceCertificateTrustStorage(
    this._prefs, {
    FlutterSecureStorage? secure,
    Future<bool> Function()? systemStoreUsable,
  }) : _secure = secure ?? const FlutterSecureStorage(),
       _systemStoreUsable = systemStoreUsable ?? systemSecretStoreUsable;

  static const pinsKey = 'tls_zgody';
  static const authoritiesKey = 'tls_urzedy';
  static const clientPrefix = 'flutchat.tls.klient.';

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;
  final Future<bool> Function() _systemStoreUsable;
  final _memory = <String, ClientCertificate>{};
  bool _systemAvailable = true;
  late final Future<bool> _usable = _check();

  @override
  bool get clientsPersistent => _systemAvailable;

  @override
  Future<List<CertificatePin>> readPins() async {
    final text = _prefs.getString(pinsKey);
    if (text == null) return [];
    try {
      final json = jsonDecode(text);
      if (json is! List<Object?>) return [];
      return [for (final item in json) ?CertificatePin.fromJson(item)];
    } on FormatException {
      return [];
    }
  }

  @override
  Future<void> writePins(List<CertificatePin> pins) => _prefs.setString(
    pinsKey,
    jsonEncode([for (final pin in pins) pin.toJson()]),
  );

  @override
  Future<Map<String, CertificateAuthorityFile>> readAuthorities() async {
    final text = _prefs.getString(authoritiesKey);
    if (text == null) return {};
    try {
      final json = jsonDecode(text);
      if (json is! Map<String, Object?>) return {};
      return {
        for (final MapEntry(:key, :value) in json.entries)
          key: ?CertificateAuthorityFile.fromJson(value),
      };
    } on FormatException {
      return {};
    }
  }

  @override
  Future<void> writeAuthorities(Map<String, CertificateAuthorityFile> files) =>
      _prefs.setString(
        authoritiesKey,
        jsonEncode({
          for (final MapEntry(:key, :value) in files.entries)
            key: value.toJson(),
        }),
      );

  @override
  Future<Map<String, ClientCertificate>> readClients() async {
    if (await _useSystem()) {
      try {
        final entries = await _secure.readAll();
        return {
          for (final MapEntry(:key, :value) in entries.entries)
            if (key.startsWith(clientPrefix))
              key.substring(clientPrefix.length): ?ClientCertificate.decode(
                value,
              ),
        };
      } on Object catch (error) {
        _fallBack(error);
      }
    }
    return {..._memory};
  }

  @override
  Future<void> writeClient(
    String hostPort,
    ClientCertificate? certificate,
  ) async {
    if (certificate == null) {
      _memory.remove(hostPort);
    } else {
      _memory[hostPort] = certificate;
    }
    if (!await _useSystem()) return;
    try {
      if (certificate == null) {
        await _secure.delete(key: '$clientPrefix$hostPort');
      } else {
        await _secure.write(
          key: '$clientPrefix$hostPort',
          value: certificate.encode(),
        );
        _memory.remove(hostPort);
      }
    } on Object catch (error) {
      _fallBack(error);
    }
  }

  Future<bool> _useSystem() async => _systemAvailable && await _usable;

  Future<bool> _check() async {
    try {
      final usable = await _systemStoreUsable();
      if (!usable) _fallBack('brak Secret Service');
      return usable;
    } on Object catch (error) {
      _fallBack(error);
      return false;
    }
  }

  void _fallBack(Object error) {
    _systemAvailable = false;
    // Bez treści błędu: mógłby zawierać fragment wartości.
    debugPrint(
      'Magazyn haseł niedostępny (${error is String ? error : error.runtimeType}); '
      'certyfikaty klienta tylko w pamięci.',
    );
  }
}
