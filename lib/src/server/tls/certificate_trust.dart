import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Klucz pary host:port (host małymi literami, IPv6 w nawiasach).
String hostPortKey(String host, int port) {
  final lower = host.toLowerCase();
  return lower.contains(':') ? '[$lower]:$port' : '$lower:$port';
}

/// Host z klucza [hostPortKey].
String hostOfKey(String hostPort) {
  final colon = hostPort.lastIndexOf(':');
  final host = colon < 0 ? hostPort : hostPort.substring(0, colon);
  return host.startsWith('[') && host.endsWith(']')
      ? host.substring(1, host.length - 1)
      : host;
}

/// Port adresu, a bez niego domyślny schematu. `Uri` zna go tylko dla `http` i `https`: dla
/// `ws` i `wss` podaje 0, a `WebSocket.connect` przekazuje to 0 dalej w adresie `https`.
int portOf(Uri url) => switch (url) {
  Uri(port: != 0 && final port) => port,
  Uri(scheme: 'https' || 'wss') => 443,
  Uri(scheme: 'http' || 'ws') => 80,
  _ => 0,
};

/// Para host:port adresu (port domyślny schematu, gdy go nie ma).
String hostPortOf(Uri url) => hostPortKey(url.host, portOf(url));

/// Odcisk SHA-256 jako pary cyfr szesnastkowych rozdzielone dwukropkami. Z [lines] w dwóch
/// wierszach po połowie: łamanie nie rozdziela wtedy pary cyfr.
String formatFingerprint(String hex, {bool lines = false}) {
  final upper = hex.toUpperCase();
  final pairs = [
    for (var i = 0; i + 1 < upper.length; i += 2) upper.substring(i, i + 2),
  ];
  if (!lines || pairs.length < 2) return pairs.join(':');
  final half = (pairs.length + 1) ~/ 2;
  return '${pairs.take(half).join(':')}\n${pairs.skip(half).join(':')}';
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Certyfikat, który serwer pokazał przy nieudanym sprawdzeniu TLS.
@immutable
final class CertificateDetails {
  const CertificateDetails({
    required this.host,
    required this.port,
    required this.subject,
    required this.issuer,
    required this.notBefore,
    required this.notAfter,
    required this.sha256,
  });

  /// [digest] to SHA-256 certyfikatu w DER.
  factory CertificateDetails.fromDigest({
    required String host,
    required int port,
    required String subject,
    required String issuer,
    required DateTime notBefore,
    required DateTime notAfter,
    required List<int> digest,
  }) => CertificateDetails(
    host: host,
    port: port,
    subject: subject,
    issuer: issuer,
    notBefore: notBefore,
    notAfter: notAfter,
    sha256: _hex(digest),
  );

  final String host;
  final int port;

  /// Dla kogo wystawiony (np. `CN=chat.firma.pl`).
  final String subject;

  /// Wystawca; przy certyfikacie własnym ten sam co [subject].
  final String issuer;
  final DateTime notBefore;
  final DateTime notAfter;

  /// SHA-256 certyfikatu w DER, 64 małe cyfry szesnastkowe.
  final String sha256;

  String get hostPort => hostPortKey(host, port);
  String get fingerprint => formatFingerprint(sha256);

  /// [fingerprint] w dwóch wierszach (do pokazania).
  String get fingerprintLines => formatFingerprint(sha256, lines: true);

  bool validAt(DateTime now) =>
      !now.isBefore(notBefore) && !now.isAfter(notAfter);

  @override
  bool operator ==(Object other) =>
      other is CertificateDetails &&
      other.hostPort == hostPort &&
      other.sha256 == sha256;

  @override
  int get hashCode => Object.hash(hostPort, sha256);

  @override
  String toString() => 'CertificateDetails($hostPort, $sha256)';
}

/// Zgoda użytkownika na jeden certyfikat dla jednej pary host:port.
@immutable
final class CertificatePin {
  const CertificatePin({
    required this.hostPort,
    required this.sha256,
    required this.subject,
    required this.issuer,
    required this.notAfter,
    required this.savedAt,
  });

  factory CertificatePin.of(CertificateDetails details, DateTime savedAt) =>
      CertificatePin(
        hostPort: details.hostPort,
        sha256: details.sha256,
        subject: details.subject,
        issuer: details.issuer,
        notAfter: details.notAfter,
        savedAt: savedAt,
      );

  static CertificatePin? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final hostPort = json['hostPort'];
    final sha256 = json['sha256'];
    if (hostPort is! String || sha256 is! String) return null;
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) return null;
    return CertificatePin(
      hostPort: hostPort,
      sha256: sha256,
      subject: json['subject'] is String ? json['subject']! as String : '',
      issuer: json['issuer'] is String ? json['issuer']! as String : '',
      notAfter: _date(json['notAfter']),
      savedAt: _date(json['savedAt']),
    );
  }

  final String hostPort;
  final String sha256;
  final String subject;
  final String issuer;
  final DateTime notAfter;
  final DateTime savedAt;

  String get fingerprint => formatFingerprint(sha256);

  /// [fingerprint] w dwóch wierszach (do pokazania).
  String get fingerprintLines => formatFingerprint(sha256, lines: true);

  Map<String, Object?> toJson() => {
    'hostPort': hostPort,
    'sha256': sha256,
    'subject': subject,
    'issuer': issuer,
    'notAfter': notAfter.millisecondsSinceEpoch,
    'savedAt': savedAt.millisecondsSinceEpoch,
  };

  static DateTime _date(Object? value) => value is int
      ? DateTime.fromMillisecondsSinceEpoch(value)
      : DateTime.fromMillisecondsSinceEpoch(0);

  @override
  bool operator ==(Object other) =>
      other is CertificatePin &&
      other.hostPort == hostPort &&
      other.sha256 == sha256;

  @override
  int get hashCode => Object.hash(hostPort, sha256);

  @override
  String toString() => 'CertificatePin($hostPort, $sha256)';
}

/// Odrzucony certyfikat: do pokazania w oknie zgody.
@immutable
final class CertificateRejection {
  const CertificateRejection(this.details, {required this.at, this.previous});

  final CertificateDetails details;

  /// Wcześniejsza zgoda dla tej pary host:port (na inny certyfikat).
  final CertificatePin? previous;
  final DateTime at;

  /// Certyfikat inny niż ten, na który użytkownik się zgodził.
  bool get changed => previous != null && previous!.sha256 != details.sha256;

  /// Ten sam certyfikat, na który użytkownik się zgodził, gdy był ważny, a od tego czasu
  /// wygasł.
  bool get expired => previous != null && previous!.sha256 == details.sha256;
}

/// Własny urząd certyfikacji serwera (PEM, dane jawne).
@immutable
final class CertificateAuthorityFile {
  const CertificateAuthorityFile({required this.pem, required this.name});

  final String pem;

  /// Nazwa pliku do pokazania.
  final String name;

  Map<String, Object?> toJson() => {'pem': pem, 'name': name};

  static CertificateAuthorityFile? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final pem = json['pem'];
    if (pem is! String || pem.isEmpty) return null;
    final name = json['name'];
    return CertificateAuthorityFile(pem: pem, name: name is String ? name : '');
  }
}

/// Certyfikat klienta (mTLS) serwera: PKCS#12 z kluczem prywatnym i hasło.
///
/// Dane tajne: tylko w systemowym magazynie haseł, nigdy w dzienniku ([toString] ich nie
/// pokazuje).
@immutable
final class ClientCertificate {
  const ClientCertificate({
    required this.pkcs12,
    required this.password,
    required this.name,
  });

  final Uint8List pkcs12;
  final String password;

  /// Nazwa pliku do pokazania.
  final String name;

  String encode() => jsonEncode({
    'p12': base64Encode(pkcs12),
    'password': password,
    'name': name,
  });

  static ClientCertificate? decode(String text) {
    try {
      final json = jsonDecode(text);
      if (json is! Map<String, Object?>) return null;
      final p12 = json['p12'];
      final password = json['password'];
      final name = json['name'];
      if (p12 is! String || password is! String) return null;
      return ClientCertificate(
        pkcs12: base64Decode(p12),
        password: password,
        name: name is String ? name : '',
      );
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() => 'ClientCertificate($name, ***)';
}

/// Zły plik certyfikatu (PEM, PKCS#12) albo złe hasło do niego.
final class CertificateFileException implements Exception {
  const CertificateFileException({this.badPassword = false});

  final bool badPassword;

  @override
  String toString() => 'CertificateFileException(badPassword: $badPassword)';
}

/// Zapis zgód, urzędów i certyfikatów klienta.
abstract interface class CertificateTrustStorage {
  Future<List<CertificatePin>> readPins();
  Future<void> writePins(List<CertificatePin> pins);
  Future<Map<String, CertificateAuthorityFile>> readAuthorities();
  Future<void> writeAuthorities(Map<String, CertificateAuthorityFile> files);
  Future<Map<String, ClientCertificate>> readClients();

  /// Null usuwa certyfikat klienta pary [hostPort].
  Future<void> writeClient(String hostPort, ClientCertificate? certificate);

  /// Fałsz, gdy certyfikaty klienta są tylko w pamięci (brak magazynu haseł).
  bool get clientsPersistent;
}

/// Zapis tylko w pamięci (testy, przeglądarka).
final class MemoryCertificateTrustStorage implements CertificateTrustStorage {
  List<CertificatePin> pins = [];
  Map<String, CertificateAuthorityFile> authorities = {};
  Map<String, ClientCertificate> clients = {};

  @override
  bool get clientsPersistent => false;

  @override
  Future<List<CertificatePin>> readPins() async => [...pins];

  @override
  Future<void> writePins(List<CertificatePin> value) async => pins = [...value];

  @override
  Future<Map<String, CertificateAuthorityFile>> readAuthorities() async => {
    ...authorities,
  };

  @override
  Future<void> writeAuthorities(
    Map<String, CertificateAuthorityFile> files,
  ) async => authorities = {...files};

  @override
  Future<Map<String, ClientCertificate>> readClients() async => {...clients};

  @override
  Future<void> writeClient(
    String hostPort,
    ClientCertificate? certificate,
  ) async {
    if (certificate == null) {
      clients.remove(hostPort);
    } else {
      clients[hostPort] = certificate;
    }
  }
}

/// Zaufanie do certyfikatów serwerów (KS-13), wspólne dla całego procesu.
///
/// Zasady:
/// - zgoda dotyczy jednego certyfikatu (odcisk SHA-256 w DER) i jednej pary host:port;
///   inny host (także cel przekierowania albo CDN) jej nie dostaje;
/// - jedna zgoda na parę: nowa zastępuje poprzednią, a inny certyfikat pod tym samym
///   adresem jest odrzucany i zgłaszany jako zmieniony ([CertificateRejection.changed]);
/// - zgoda działa tylko wtedy, gdy zwykłe sprawdzenie TLS zawiodło; nigdy nie ma „ufaj
///   wszystkim”;
/// - zgoda na certyfikat ważny w chwili zgody przestaje działać, gdy certyfikat wygaśnie
///   (pytamy jeszcze raz, [CertificateRejection.expired]); zgoda na certyfikat, który był
///   wygasły już wtedy, działa dalej (użytkownik widział okres ważności);
/// - odmowa ([decline]) dotyczy całej pary host:port do końca uruchomienia: okno już
///   nie wraca same, a zdanie można zmienić na ekranie serwera albo w ustawieniach;
/// - własny urząd certyfikacji i certyfikat klienta są przypisane do pary host:port
///   serwera; połączenia z innymi hostami używają zwykłego zaufania systemu.
///
/// Sprawdzenie [accepts] jest synchroniczne (woła je `onBadCertificate`), dlatego zgody są
/// w pamięci; połączenia czekają na [ready].
class CertificateTrust extends ChangeNotifier {
  CertificateTrust({CertificateTrustStorage? storage, DateTime Function()? now})
    : _storage = storage ?? MemoryCertificateTrustStorage(),
      _now = now ?? DateTime.now {
    ready = _load();
  }

  final CertificateTrustStorage _storage;
  final DateTime Function() _now;

  /// Koniec odczytu zapisanych zgód i plików.
  late final Future<void> ready;

  var _pins = <String, CertificatePin>{};
  var _authorities = <String, CertificateAuthorityFile>{};
  var _clients = <String, ClientCertificate>{};
  final _rejected = <String, CertificateRejection>{};
  final _declined = <String>{};
  final _rejections = StreamController<CertificateRejection>.broadcast();
  final _revocations = StreamController<String>.broadcast(sync: true);
  int _revision = 0;
  bool _loaded = false;

  /// Czeka na odczyt tylko wtedy, gdy jeszcze trwa.
  Future<void> _whenReady() async {
    if (!_loaded) await ready;
  }

  Future<void> _load() async {
    try {
      final pins = await _storage.readPins();
      _pins = {for (final pin in pins) pin.hostPort: pin};
    } on Object catch (error) {
      debugPrint('Zgody na certyfikaty: ${error.runtimeType}');
    }
    try {
      _authorities = await _storage.readAuthorities();
    } on Object catch (error) {
      debugPrint('Urzędy certyfikacji: ${error.runtimeType}');
    }
    try {
      _clients = await _storage.readClients();
    } on Object catch (error) {
      debugPrint('Certyfikaty klienta: ${error.runtimeType}');
    }
    _loaded = true;
    _revision++;
    notifyListeners();
  }

  /// Zgody posortowane według adresu.
  List<CertificatePin> get pins =>
      _pins.values.toList()..sort((a, b) => a.hostPort.compareTo(b.hostPort));

  CertificatePin? pinFor(String hostPort) => _pins[hostPort];

  /// Pary host:port z własnym urzędem albo certyfikatem klienta.
  List<String> get configuredServers =>
      {..._authorities.keys, ..._clients.keys}.toList()..sort();

  CertificateAuthorityFile? authorityFor(String hostPort) =>
      _authorities[hostPort];

  ClientCertificate? clientFor(String hostPort) => _clients[hostPort];

  bool get clientsPersistent => _storage.clientsPersistent;

  /// Rośnie przy każdej zmianie urzędu albo certyfikatu klienta (pamięć kontekstów TLS).
  int get revision => _revision;

  /// Odrzucone certyfikaty, w chwili odrzucenia.
  Stream<CertificateRejection> get rejections => _rejections.stream;

  /// Pary host:port, dla których zaufanie właśnie się zmieniło (cofnięta zgoda, nowy,
  /// zmieniony albo usunięty urząd lub certyfikat klienta). Otwarte połączenia z tą parą trzeba
  /// zerwać: powstały na starych zasadach, a pula klienta HTTP i gniazdo DDP żyłyby dalej.
  /// Zdarzenie przychodzi synchronicznie, przed powrotem z metody, która je wywołała.
  Stream<String> get revocations => _revocations.stream;

  /// Czy przyjąć certyfikat, który nie przeszedł zwykłego sprawdzenia. Odrzucony zostaje
  /// zapamiętany do okna zgody ([lastRejection]) i zgłoszony w [rejections].
  bool accepts(CertificateDetails details) {
    final pin = _pins[details.hostPort];
    if (pin != null &&
        pin.sha256 == details.sha256 &&
        !_expiredSinceConsent(pin, details)) {
      return true;
    }
    final rejection = CertificateRejection(details, at: _now(), previous: pin);
    _rejected[details.hostPort] = rejection;
    _rejections.add(rejection);
    return false;
  }

  /// Certyfikat był ważny, gdy użytkownik się na niego zgodził, a teraz już nie jest.
  bool _expiredSinceConsent(CertificatePin pin, CertificateDetails details) =>
      !pin.savedAt.isAfter(details.notAfter) &&
      _now().isAfter(details.notAfter);

  /// Czy użytkownik w tym uruchomieniu odmówił zgody dla pary [hostPort].
  bool isDeclined(String hostPort) => _declined.contains(hostPort);

  /// Ostatnio odrzucone certyfikaty par, dla których użytkownik odmówił zgody (lista
  /// w ustawieniach, żeby dało się zmienić zdanie).
  List<CertificateRejection> get declined => [
    for (final hostPort in _declined.toList()..sort()) ?_rejected[hostPort],
  ];

  /// Odmowa dla pary [hostPort] do końca uruchomienia: okno zgody nie wraca samo przy
  /// kolejnych próbach połączenia. Zgoda ([trust]) ją znosi.
  void decline(String hostPort) {
    if (_declined.add(hostPort)) notifyListeners();
  }

  /// Ostatnio odrzucony certyfikat hosta [host] (dowolny port), nie starszy niż [since].
  CertificateRejection? lastRejection({required String host, DateTime? since}) {
    final lower = host.toLowerCase();
    CertificateRejection? found;
    for (final rejection in _rejected.values) {
      if (rejection.details.host.toLowerCase() != lower) continue;
      if (since != null && rejection.at.isBefore(since)) continue;
      if (found == null || rejection.at.isAfter(found.at)) found = rejection;
    }
    return found;
  }

  /// Zapisuje zgodę na [details] (zastępuje poprzednią dla tej pary host:port).
  Future<void> trust(CertificateDetails details) async {
    await _whenReady();
    _pins[details.hostPort] = CertificatePin.of(details, _now());
    _rejected.remove(details.hostPort);
    _declined.remove(details.hostPort);
    notifyListeners();
    await _storage.writePins(pins);
  }

  /// Usuwa zgodę pary [hostPort]; nowe połączenia znów pytają.
  Future<void> forget(String hostPort) async {
    await _whenReady();
    if (_pins.remove(hostPort) == null) return;
    _revocations.add(hostPort);
    notifyListeners();
    await _storage.writePins(pins);
  }

  Future<void> setAuthority(
    String hostPort,
    CertificateAuthorityFile file,
  ) async {
    await _whenReady();
    _authorities[hostPort] = file;
    _revision++;
    _revocations.add(hostPort);
    notifyListeners();
    await _storage.writeAuthorities({..._authorities});
  }

  Future<void> removeAuthority(String hostPort) async {
    await _whenReady();
    if (_authorities.remove(hostPort) == null) return;
    _revision++;
    _revocations.add(hostPort);
    notifyListeners();
    await _storage.writeAuthorities({..._authorities});
  }

  Future<void> setClient(String hostPort, ClientCertificate certificate) async {
    await _whenReady();
    _clients[hostPort] = certificate;
    _revision++;
    _revocations.add(hostPort);
    notifyListeners();
    await _storage.writeClient(hostPort, certificate);
  }

  Future<void> removeClient(String hostPort) async {
    await _whenReady();
    if (_clients.remove(hostPort) == null) return;
    _revision++;
    _revocations.add(hostPort);
    notifyListeners();
    await _storage.writeClient(hostPort, null);
  }

  @override
  void dispose() {
    unawaited(_rejections.close());
    unawaited(_revocations.close());
    super.dispose();
  }
}
