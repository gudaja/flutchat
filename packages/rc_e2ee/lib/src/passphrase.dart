import 'dart:typed_data';

import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_e2ee/src/wordlist.dart';

/// Losowe hasło E2E jak w kliencie web (`generatePassphrase`): 12 słów BIP-39 oddzielonych
/// spacją, bez obciążenia (losowanie z odrzucaniem na liczbach 32-bitowych).
///
/// [random] podaje bajty losowe; domyślnie systemowy CSPRNG.
String generatePassphrase({Uint8List Function(int length)? random}) {
  final source = random ?? randomBytes;
  const wordCount = 12;
  const maxUint32 = 0xffffffff;
  final range = bip39English.length;
  final threshold = (maxUint32 ~/ range) * range;
  final words = <String>[];
  while (words.length < wordCount) {
    final bytes = source(4);
    final value = ByteData.sublistView(bytes).getUint32(0, Endian.little);
    if (value >= threshold) continue;
    words.add(bip39English[value % range]);
  }
  return words.join(' ');
}
