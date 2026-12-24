import 'dart:typed_data';

import 'package:flutchat/src/server/tls/certificate_trust.dart';

/// W przeglądarce certyfikatami zarządza przeglądarka.
const certificateTrustSupported = false;

void installCertificateTrust(CertificateTrust trust) {}

void checkAuthorityFile(String pem) => throw const CertificateFileException();

void checkClientCertificate(Uint8List pkcs12, String password) =>
    throw const CertificateFileException();

/// W przeglądarce pośrednikiem zarządza przeglądarka.
bool connectionUsesProxy(String hostPort) => false;
