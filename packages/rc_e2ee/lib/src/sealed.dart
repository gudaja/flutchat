// Plik zaszyfrowany hasłem (eksport archiwum konta, ARC-04). Konstrukcja STREAM (Hoang,
// Reyhanitabar, Rogaway, Vizár 2015) na AES-256-GCM z `webcrypto`:
//
// - klucz z hasła przez PBKDF2-HMAC-SHA256 z losową solą (16 B) i liczbą iteracji z nagłówka,
//   co najmniej [sealedMinIterations];
// - jawny nagłówek: znacznik formatu, wersja, algorytm klucza, iteracje, sól, przedrostek
//   nonce (7 B) i rozmiar porcji; jest danymi uwierzytelnianymi (AAD) każdej porcji, więc jego
//   zmiana psuje odczyt;
// - za nagłówkiem znacznik sprawdzenia hasła: GCM pustej treści z osobnym nonce, więc złe
//   hasło odróżnia się od uszkodzonej albo uciętej treści także w pliku z jedną porcją;
// - treść w porcjach po [sealedChunkSize] bajtów, każda z własnym znacznikiem GCM i nonce
//   `przedrostek ‖ numer porcji (u32) ‖ znacznik końca (1 B)`: zamiana kolejności, usunięcie
//   albo dopisanie porcji i ucięcie pliku (także na granicy porcji) kończą odczyt błędem.
//
// W pamięci jest tylko bieżąca porcja, więc plik może mieć dowolny rozmiar.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:rc_e2ee/src/crypto.dart';
import 'package:webcrypto/webcrypto.dart';

/// Najmniejsza liczba iteracji PBKDF2 przy zapisie i odczycie (zalecenie OWASP dla
/// PBKDF2-HMAC-SHA256).
const sealedMinIterations = 600000;

/// Największa liczba iteracji przyjmowana przy odczycie: obcy plik nie zablokuje urządzenia
/// na długie minuty.
const sealedMaxIterations = 10000000;

/// Rozmiar porcji jawnej treści.
const sealedChunkSize = 64 * 1024;

const _magic = [0x46, 0x4C, 0x55, 0x54, 0x41, 0x52, 0x43, 0x48]; // FLUTARCH
const _version = 1;
const _kdfPbkdf2Sha256 = 1;
const _saltLength = 16;
const _prefixLength = 7;
const _tagLength = 16;
const _headerLength = 8 + 1 + 1 + 4 + _saltLength + _prefixLength + 4;
const _maxChunkSize = 16 * 1024 * 1024;

/// Dlaczego pliku nie da się odczytać.
enum SealedFileError {
  /// To nie jest plik w tym formacie.
  notSealed,

  /// Nowsza wersja formatu albo nieznany algorytm.
  unsupported,

  /// Znacznik sprawdzenia hasła się nie zgadza: złe hasło (albo uszkodzony nagłówek).
  wrongPassword,

  /// Porcja uszkodzona, w złej kolejności, plik ucięty albo z dopisanymi danymi.
  corrupted,
}

final class SealedFileException implements Exception {
  const SealedFileException(this.error);

  final SealedFileError error;

  @override
  String toString() => 'SealedFileException(${error.name})';
}

/// Szyfruje [plain] hasłem [password]. Strumień wyniku zaczyna się nagłówkiem.
Stream<Uint8List> sealStream(
  Stream<List<int>> plain,
  String password, {
  int iterations = sealedMinIterations,
  int chunkSize = sealedChunkSize,
}) async* {
  if (iterations < sealedMinIterations || iterations > sealedMaxIterations) {
    throw ArgumentError.value(iterations, 'iterations');
  }
  if (chunkSize < 1 || chunkSize > _maxChunkSize) {
    throw ArgumentError.value(chunkSize, 'chunkSize');
  }
  final salt = randomBytes(_saltLength);
  final prefix = randomBytes(_prefixLength);
  final header =
      (BytesBuilder(copy: false)
            ..add(_magic)
            ..addByte(_version)
            ..addByte(_kdfPbkdf2Sha256)
            ..add(_u32(iterations))
            ..add(salt)
            ..add(prefix)
            ..add(_u32(chunkSize)))
          .takeBytes();
  final key = await _key(password, salt, iterations);
  yield header;
  yield await key.encryptBytes(
    const [],
    _checkNonce(prefix),
    additionalData: header,
  );
  final queue = _ByteQueue();
  var counter = 0;
  await for (final data in plain) {
    queue.add(data);
    // Ostatnia porcja musi zostać na koniec (ze znacznikiem końca), więc pełną porcję
    // wysyłamy dopiero, gdy za nią jest coś jeszcze.
    while (queue.length > chunkSize) {
      yield await _seal(key, header, prefix, counter++, queue.take(chunkSize));
    }
  }
  yield await _seal(
    key,
    header,
    prefix,
    counter,
    queue.take(queue.length),
    last: true,
  );
}

/// Odszyfrowuje plik z [sealStream]. Rzuca [SealedFileException]; treść przed błędem jest
/// już uwierzytelniona, ale wywołujący nie powinien jej używać, dopóki strumień nie skończy
/// się bez błędu.
Stream<Uint8List> openSealedStream(
  Stream<List<int>> sealed,
  String password,
) async* {
  final queue = _ByteQueue();
  Uint8List? header;
  AesGcmSecretKey? key;
  late Uint8List prefix;
  late int chunkSize;
  var counter = 0;

  Future<Uint8List> open(Uint8List chunk, {required bool last}) async {
    try {
      return await key!.decryptBytes(
        chunk,
        _nonce(prefix, counter, last: last),
        additionalData: header,
      );
    } on Object {
      throw const SealedFileException(SealedFileError.corrupted);
    } finally {
      counter++;
    }
  }

  await for (final data in sealed) {
    queue.add(data);
    if (header == null) {
      if (queue.length < _headerLength + _tagLength) {
        if (!_startsLikeMagic(queue.peek(queue.length))) {
          throw const SealedFileException(SealedFileError.notSealed);
        }
        continue;
      }
      final current = header = queue.take(_headerLength);
      final parsed = _parseHeader(current);
      prefix = parsed.prefix;
      chunkSize = parsed.chunkSize;
      final derived = key = await _key(
        password,
        parsed.salt,
        parsed.iterations,
      );
      try {
        await derived.decryptBytes(
          queue.take(_tagLength),
          _checkNonce(prefix),
          additionalData: current,
        );
      } on Object {
        throw const SealedFileException(SealedFileError.wrongPassword);
      }
    }
    while (queue.length > chunkSize + _tagLength) {
      yield await open(queue.take(chunkSize + _tagLength), last: false);
    }
  }
  if (header == null) {
    throw SealedFileException(
      _startsLikeMagic(queue.peek(queue.length)) && queue.length > 0
          ? SealedFileError.corrupted
          : SealedFileError.notSealed,
    );
  }
  if (queue.length < _tagLength) {
    throw const SealedFileException(SealedFileError.corrupted);
  }
  yield await open(queue.take(queue.length), last: true);
}

bool _startsLikeMagic(Uint8List bytes) {
  for (var i = 0; i < bytes.length && i < _magic.length; i++) {
    if (bytes[i] != _magic[i]) return false;
  }
  return true;
}

({int iterations, Uint8List salt, Uint8List prefix, int chunkSize})
_parseHeader(Uint8List header) {
  if (!_startsLikeMagic(header)) {
    throw const SealedFileException(SealedFileError.notSealed);
  }
  final data = ByteData.sublistView(header);
  var offset = _magic.length;
  final version = header[offset++];
  final kdf = header[offset++];
  if (version != _version || kdf != _kdfPbkdf2Sha256) {
    throw const SealedFileException(SealedFileError.unsupported);
  }
  final iterations = data.getUint32(offset);
  offset += 4;
  final salt = Uint8List.sublistView(header, offset, offset + _saltLength);
  offset += _saltLength;
  final prefix = Uint8List.sublistView(header, offset, offset + _prefixLength);
  offset += _prefixLength;
  final chunkSize = data.getUint32(offset);
  if (iterations < sealedMinIterations ||
      iterations > sealedMaxIterations ||
      chunkSize < 1 ||
      chunkSize > _maxChunkSize) {
    throw const SealedFileException(SealedFileError.corrupted);
  }
  return (
    iterations: iterations,
    salt: salt,
    prefix: prefix,
    chunkSize: chunkSize,
  );
}

Future<AesGcmSecretKey> _key(
  String password,
  List<int> salt,
  int iterations,
) async => AesGcmSecretKey.importRawKey(
  await pbkdf2Sha256(utf8.encode(password), salt, iterations),
);

Future<Uint8List> _seal(
  AesGcmSecretKey key,
  Uint8List header,
  Uint8List prefix,
  int counter,
  Uint8List chunk, {
  bool last = false,
}) => key.encryptBytes(
  chunk,
  _nonce(prefix, counter, last: last),
  additionalData: header,
);

/// Nonce znacznika sprawdzenia hasła: numer porcji, którego porcje nie używają.
Uint8List _checkNonce(Uint8List prefix) =>
    (BytesBuilder(copy: false)
          ..add(prefix)
          ..add(_u32(0xffffffff))
          ..addByte(2))
        .takeBytes();

Uint8List _nonce(Uint8List prefix, int counter, {required bool last}) {
  if (counter >= 0xffffffff) {
    throw const SealedFileException(SealedFileError.corrupted);
  }
  return (BytesBuilder(copy: false)
        ..add(prefix)
        ..add(_u32(counter))
        ..addByte(last ? 1 : 0))
      .takeBytes();
}

Uint8List _u32(int value) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, value);

/// Kolejka bajtów z kawałków strumienia: [take] zwraca dokładnie tyle, ile trzeba.
final class _ByteQueue {
  final _parts = <Uint8List>[];
  var _offset = 0;
  int length = 0;

  void add(List<int> data) {
    if (data.isEmpty) return;
    _parts.add(data is Uint8List ? data : Uint8List.fromList(data));
    length += data.length;
  }

  Uint8List peek(int count) {
    final out = Uint8List(count);
    var filled = 0;
    var offset = _offset;
    for (final part in _parts) {
      if (filled == count) break;
      final n = (part.length - offset).clamp(0, count - filled);
      out.setRange(filled, filled + n, part, offset);
      filled += n;
      offset = 0;
    }
    return out;
  }

  Uint8List take(int count) {
    final out = Uint8List(count);
    var filled = 0;
    while (filled < count) {
      final part = _parts.first;
      final n = (part.length - _offset).clamp(0, count - filled);
      out.setRange(filled, filled + n, part, _offset);
      filled += n;
      _offset += n;
      if (_offset == part.length) {
        _parts.removeAt(0);
        _offset = 0;
      }
    }
    length -= count;
    return out;
  }
}
