import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutchat/src/server/tls/sha256_bytes.dart';
import 'package:flutter/foundation.dart';

/// Poza przeglądarką zaufanie działa na poziomie gniazd TLS.
const certificateTrustSupported = true;

/// Każdy `HttpClient` w tym izolacie (dio dla REST, plików i obrazów, WebSocket z
/// `web_socket_channel`, `NetworkImage`) stosuje [trust]. Wywołać raz, przed pierwszym
/// połączeniem.
void installCertificateTrust(CertificateTrust trust) {
  HttpOverrides.global = TrustHttpOverrides(trust);
}

/// Opis certyfikatu z gniazda do okna zgody.
CertificateDetails describeCertificate(
  X509Certificate certificate,
  String host,
  int port,
) => CertificateDetails.fromDigest(
  host: host,
  port: port,
  subject: certificate.subject,
  issuer: certificate.issuer,
  notBefore: certificate.startValidity,
  notAfter: certificate.endValidity,
  digest: sha256Bytes(certificate.der),
);

/// Czy połączenie HTTPS z parą [hostPort] pójdzie przez pośrednika sieciowego ze zmiennych
/// środowiska (`HTTPS_PROXY`, `NO_PROXY`), tak jak w każdym `HttpClient` aplikacji.
///
/// Przez pośrednika tunel i TLS tworzy sam `HttpClient`, ze zwykłym kontekstem: zgoda na
/// odcisk działa, ale własny urząd i certyfikat klienta nie. Własny tunel CONNECT
/// (uwierzytelnianie u pośrednika, przejęcie gniazda po odpowiedzi) nie jest prosty, więc
/// zamiast niego ekran certyfikatów mówi o tym wprost.
bool connectionUsesProxy(String hostPort, {Map<String, String>? environment}) {
  final colon = hostPort.lastIndexOf(':');
  final port = colon < 0 ? null : int.tryParse(hostPort.substring(colon + 1));
  if (port == null) return false;
  final uri = Uri(scheme: 'https', host: hostOfKey(hostPort), port: port);
  return HttpClient.findProxyFromEnvironment(uri, environment: environment) !=
      'DIRECT';
}

/// Rzuca [CertificateFileException], gdy [pem] nie zawiera certyfikatu.
void checkAuthorityFile(String pem) {
  if (!pem.contains('-----BEGIN CERTIFICATE-----')) {
    throw const CertificateFileException();
  }
  try {
    SecurityContext().setTrustedCertificatesBytes(utf8.encode(pem));
  } on TlsException {
    throw const CertificateFileException();
  }
}

/// Rzuca [CertificateFileException], gdy plik PKCS#12 jest zły albo hasło nie pasuje.
void checkClientCertificate(Uint8List pkcs12, String password) {
  try {
    SecurityContext()
      ..useCertificateChainBytes(pkcs12, password: password)
      ..usePrivateKeyBytes(pkcs12, password: password);
  } on TlsException catch (error) {
    // Treść błędu nie trafia do dziennika ani do wyjątku.
    final text = '${error.osError?.message} ${error.message}'.toUpperCase();
    throw CertificateFileException(
      badPassword: text.contains('PASSWORD') || text.contains('MAC_VERIFY'),
    );
  }
}

/// Otwarcie gniazda bez TLS i z TLS (podmieniane w testach).
typedef StartPlainConnect = Future<ConnectionTask<Socket>> Function(
  String host,
  int port,
);
typedef StartSecureConnect = Future<ConnectionTask<Socket>> Function(
  String host,
  int port, {
  SecurityContext? context,
  bool Function(X509Certificate certificate)? onBadCertificate,
});

/// `HttpClient` z zasadami [CertificateTrust].
///
/// Połączenie bezpośrednie z hostem HTTPS tworzy własne gniazdo ([HttpClient.connectionFactory]):
/// kontekst z urzędem i certyfikatem klienta tylko dla pary host:port, do której należą,
/// a dla certyfikatu, który nie przeszedł sprawdzenia, decyduje [CertificateTrust.accepts]
/// z hostem i portem tego gniazda. Przez pośrednika HTTP (`HTTPS_PROXY`) tunel tworzy sam
/// `HttpClient` ze zwykłym kontekstem, ale zgody działają przez [HttpClient.badCertificateCallback]
/// (ten też dostaje host i port celu).
///
/// Gniazda HTTPS (także tunele przez pośrednika) są zapamiętane według pary host:port
/// celu. Gdy zaufanie do pary się zmieni ([CertificateTrust.revocations]: cofnięta zgoda,
/// usunięty urząd albo certyfikat klienta), wszystkie otwarte połączenia z nią są zrywane,
/// także bezczynne w puli klienta i gniazdo DDP: następne połączenie przechodzi sprawdzenie
/// na nowych zasadach.
final class TrustHttpOverrides extends HttpOverrides {
  TrustHttpOverrides(
    this.trust, {
    @visibleForTesting this._startPlain = Socket.startConnect,
    @visibleForTesting this._startSecure = SecureSocket.startConnect,
  }) {
    trust.revocations.listen(closeConnections);
  }

  final CertificateTrust trust;
  final StartPlainConnect _startPlain;
  final StartSecureConnect _startSecure;
  final _contexts = <String, ({int revision, SecurityContext? context})>{};
  final _open = <String, Set<Socket>>{};

  /// Liczba otwartych gniazd z parą [hostPort] (testy).
  @visibleForTesting
  int openConnections(String hostPort) => _open[hostPort]?.length ?? 0;

  /// Zrywa otwarte połączenia z parą [hostPort].
  void closeConnections(String hostPort) {
    final sockets = _open.remove(hostPort);
    if (sockets == null) return;
    for (final socket in sockets) {
      socket.destroy();
    }
  }

  ConnectionTask<Socket> _tracked(
    String hostPort,
    ConnectionTask<Socket> task,
  ) {
    task.socket.then((socket) {
      final open = _open.putIfAbsent(hostPort, () => <Socket>{})..add(socket);
      void forget() {
        open.remove(socket);
        if (open.isEmpty && identical(_open[hostPort], open)) {
          _open.remove(hostPort);
        }
      }

      socket.done.then((_) => forget(), onError: (Object _) => forget());
    }, onError: (Object _) {});
    return task;
  }

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context)
      ..badCertificateCallback = (certificate, host, port) =>
          trust.accepts(describeCertificate(certificate, host, port));
    client.connectionFactory = (uri, proxyHost, proxyPort) =>
        _connect(uri, proxyHost, proxyPort, context);
    return client;
  }

  Future<ConnectionTask<Socket>> _connect(
    Uri uri,
    String? proxyHost,
    int? proxyPort,
    SecurityContext? base,
  ) async {
    final host = uri.host;
    final port = portOf(uri);
    final key = hostPortKey(host, port);
    final secure = uri.isScheme('https');
    if (proxyHost != null && proxyPort != null) {
      final task = await Socket.startConnect(proxyHost, proxyPort);
      // Tunel do serwera HTTPS: zerwanie gniazda pośrednika zrywa i tunel.
      return secure ? _tracked(key, task) : task;
    }
    if (!secure) return _startPlain(host, port);
    await trust.ready;
    return _tracked(
      key,
      await _startSecure(
        host,
        port,
        context: contextFor(key) ?? base,
        onBadCertificate: (certificate) =>
            trust.accepts(describeCertificate(certificate, host, port)),
      ),
    );
  }

  /// Kontekst z urzędem i certyfikatem klienta pary [hostPort]; null: zwykły.
  @visibleForTesting
  SecurityContext? contextFor(String hostPort) {
    final cached = _contexts[hostPort];
    if (cached != null && cached.revision == trust.revision) {
      return cached.context;
    }
    final context = _build(hostPort);
    _contexts[hostPort] = (revision: trust.revision, context: context);
    return context;
  }

  SecurityContext? _build(String hostPort) {
    final authority = trust.authorityFor(hostPort);
    final client = trust.clientFor(hostPort);
    if (authority == null && client == null) return null;
    final context = SecurityContext(withTrustedRoots: true);
    if (authority != null) {
      try {
        context.setTrustedCertificatesBytes(utf8.encode(authority.pem));
      } on TlsException {
        debugPrint('TLS: zły plik urzędu certyfikacji dla $hostPort');
      }
    }
    if (client != null) {
      try {
        context
          ..useCertificateChainBytes(client.pkcs12, password: client.password)
          ..usePrivateKeyBytes(client.pkcs12, password: client.password);
      } on TlsException {
        debugPrint('TLS: nie da się użyć certyfikatu klienta dla $hostPort');
      }
    }
    return context;
  }
}
