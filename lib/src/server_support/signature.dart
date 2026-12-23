import 'dart:convert';
import 'dart:typed_data';

import 'package:webcrypto/webcrypto.dart';

/// Sprawdza podpis JWT `supportedVersions`. Implementacja: [RocketChatSignatureVerifier].
abstract interface class SupportedVersionsVerifier {
  /// Czy [signature] (RS256) pasuje do [signingInput]. Nie rzuca: błąd to fałsz.
  Future<bool> verify(Uint8List signingInput, Uint8List signature);
}

/// Klucz publiczny Rocket.Chat Cloud do podpisu listy wspieranych wersji, ten sam co
/// w kliencie mobilnym (`app/lib/constants/supportedVersions.ts`,
/// `SIGNED_SUPPORTED_VERSIONS_PUBLIC_KEY`). To klucz publiczny, nie sekret.
const rocketChatSupportedVersionsKey = '''
-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAvZ/T/RHOr6+yo/iMLUlf
agMiMLFxQR/5Qtc85ykMBvKZqbBGb9zU68VB9n54alrbZG5FdcHkSJXgJIBXF2bk
TGTfBi58JmltZirSWzvXoXnT4ieGNZv+BqnP9zzj9HXOVhVncbRmJPEIJOZfL9AQ
beix3rPgZx3ZepAaoMQnz11dZKDGzkMN75WkTdf324X3DeFgLVmjsYuAcLl/AJMA
uPKSSt0XOQUsfrT7rEqXIrj8rIJcWxIHICMRrwfjw2Qh+3pfIrh7XSzxlW4zCKBN
RpavrrCnpOFRfkC5T9eMKLgyapjufOtbjuzu25N3urBsg6oRFNzsGXWp1C7DwUO2
kwIDAQAB
-----END PUBLIC KEY-----''';

/// RS256 (RSASSA-PKCS1-v1_5 z SHA-256) przez `webcrypto`: BoringSSL natywnie, WebCrypto
/// w przeglądarce (ta sama biblioteka co szyfrowanie E2EE w `rc_e2ee`).
class RocketChatSignatureVerifier implements SupportedVersionsVerifier {
  RocketChatSignatureVerifier({
    String publicKeyPem = rocketChatSupportedVersionsKey,
  }) : _pem = publicKeyPem;

  final String _pem;
  Future<RsassaPkcs1V15PublicKey>? _key;

  @override
  Future<bool> verify(Uint8List signingInput, Uint8List signature) async {
    try {
      final key = await (_key ??= RsassaPkcs1V15PublicKey.importSpkiKey(
        _spki(_pem),
        Hash.sha256,
      ));
      return await key.verifyBytes(signature, signingInput);
    } on Object {
      // Zły klucz, brak implementacji kryptografii: podpisu nie da się potwierdzić.
      _key = null;
      return false;
    }
  }

  static Uint8List _spki(String pem) => base64.decode(
    pem
        .replaceAll(RegExp(r'-----[A-Z ]+-----'), '')
        .replaceAll(RegExp(r'\s'), ''),
  );
}
