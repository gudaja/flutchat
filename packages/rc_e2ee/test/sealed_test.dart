// ARC-04: plik archiwum zaszyfrowany hasłem.

import 'dart:typed_data';

import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:test/test.dart';

void main() {
  const password = 'dobre hasło';
  // Mała porcja, żeby kilka porcji powstało z kilkuset bajtów.
  const chunk = 64;

  final plain = Uint8List.fromList([for (var i = 0; i < 300; i++) i % 251]);

  Future<Uint8List> seal(List<int> data, {int chunkSize = chunk}) async {
    final out = BytesBuilder();
    // Treść w kawałkach innych niż porcje: kolejka musi je składać.
    await for (final part in sealStream(
      Stream.fromIterable([
        for (var i = 0; i < data.length; i += 37)
          data.sublist(i, (i + 37).clamp(0, data.length)),
      ]),
      password,
      chunkSize: chunkSize,
    )) {
      out.add(part);
    }
    return out.takeBytes();
  }

  Future<Uint8List> open(List<int> sealed, [String pass = password]) async {
    final out = BytesBuilder();
    await for (final part in openSealedStream(
      Stream.fromIterable([
        for (var i = 0; i < sealed.length; i += 50)
          sealed.sublist(i, (i + 50).clamp(0, sealed.length)),
      ]),
      pass,
    )) {
      out.add(part);
    }
    return out.takeBytes();
  }

  Matcher fails(SealedFileError error) => throwsA(
    isA<SealedFileException>().having((e) => e.error, 'error', error),
  );

  // Nagłówek i znacznik sprawdzenia hasła.
  const header = 8 + 1 + 1 + 4 + 16 + 7 + 4 + 16;
  const sealedChunk = chunk + 16;

  test('zapis i odczyt: treść wraca, pusty plik też', () async {
    expect(await open(await seal(plain)), plain);
    expect(await open(await seal(const [])), isEmpty);
    // Treść równa wielokrotności porcji: ostatnia porcja pełna, nie pusta.
    expect(await open(await seal(plain.sublist(0, chunk * 2))), hasLength(128));
  });

  test(
    'nagłówek: znacznik formatu, iteracje co najmniej 600 000, losowa sól',
    () async {
      final a = await seal(plain);
      final b = await seal(plain);
      expect(String.fromCharCodes(a.sublist(0, 8)), 'FLUTARCH');
      expect(a[8], 1, reason: 'wersja formatu');
      final iterations = ByteData.sublistView(a).getUint32(10);
      expect(iterations, greaterThanOrEqualTo(600000));
      expect(sealedMinIterations, 600000);
      expect(a.sublist(14, 30), isNot(b.sublist(14, 30)), reason: 'sól');
      expect(a.sublist(header), isNot(b.sublist(header)));
      // 300 B w porcjach po 64 B: 4 pełne i ostatnia z 44 B, każda ze znacznikiem GCM.
      expect(a.length, header + 4 * sealedChunk + 44 + 16);
      expect(
        () => sealStream(
          const Stream.empty(),
          password,
          iterations: 1000,
        ).toList(),
        throwsArgumentError,
      );
    },
  );

  test('złe hasło, także w pliku z jedną porcją; ucięta jedyna porcja to '
      'uszkodzenie, nie złe hasło', () async {
    expect(
      open(await seal(plain), 'inne hasło'),
      fails(SealedFileError.wrongPassword),
    );
    final small = await seal(plain.sublist(0, 10));
    expect(open(small, 'inne hasło'), fails(SealedFileError.wrongPassword));
    expect(
      open(small.sublist(0, small.length - 3)),
      fails(SealedFileError.corrupted),
    );
  });

  test('obcy plik i plik za krótki na nagłówek', () async {
    expect(
      open(Uint8List.fromList('PK\x03\x04 zip'.codeUnits)),
      fails(SealedFileError.notSealed),
    );
    expect(open(const []), fails(SealedFileError.notSealed));
    expect(open('{"rooms":[]}'.codeUnits), fails(SealedFileError.notSealed));
    final sealed = await seal(plain);
    expect(open(sealed.sublist(0, 20)), fails(SealedFileError.corrupted));
  });

  test('nowsza wersja formatu', () async {
    final sealed = await seal(plain)
      ..[8] = 2;
    expect(open(sealed), fails(SealedFileError.unsupported));
  });

  test('zmieniony nagłówek (uwierzytelniony) psuje odczyt', () async {
    final sealed = await seal(plain);
    // Przedrostek nonce i rozmiar porcji są w nagłówku: każda zmiana to błąd.
    final prefix = Uint8List.fromList(sealed)..[31] ^= 1;
    expect(open(prefix), throwsA(isA<SealedFileException>()));
    final size = Uint8List.fromList(sealed)..[40] = chunk + 1;
    expect(open(size), throwsA(isA<SealedFileException>()));
  });

  test('ucięcie na granicy porcji, zamiana i dopisanie porcji', () async {
    final sealed = await seal(plain);
    final body = sealed.sublist(header);
    List<int> chunkAt(int i) =>
        body.sublist(i * sealedChunk, (i + 1) * sealedChunk);

    // Ucięty po pełnych porcjach: brak porcji ze znacznikiem końca.
    expect(
      open(sealed.sublist(0, header + 2 * sealedChunk)),
      fails(SealedFileError.corrupted),
    );
    // Ucięty w środku ostatniej porcji.
    expect(
      open(sealed.sublist(0, sealed.length - 5)),
      fails(SealedFileError.corrupted),
    );
    // Zamienione porcje 1 i 2.
    expect(
      open([
        ...sealed.sublist(0, header),
        ...chunkAt(0),
        ...chunkAt(2),
        ...chunkAt(1),
        ...body.sublist(3 * sealedChunk),
      ]),
      fails(SealedFileError.corrupted),
    );
    // Dopisane bajty za ostatnią porcją.
    expect(open([...sealed, 1, 2, 3]), fails(SealedFileError.corrupted));
    // Zmieniony bajt w środku.
    expect(
      open(Uint8List.fromList(sealed)..[header + sealedChunk + 3] ^= 0x80),
      fails(SealedFileError.corrupted),
    );
  });

  test('duży plik idzie porcjami, bez składania całości w pamięci', () async {
    // 1 MiB w domyślnych porcjach: odczyt oddaje treść kawałkami po porcji.
    final big = Uint8List(1024 * 1024 + 3)..fillRange(0, 1024 * 1024 + 3, 7);
    final sealed = await sealStream(Stream.value(big), password).toList();
    final parts = await openSealedStream(
      Stream.fromIterable(sealed),
      password,
    ).toList();
    expect(parts.length, 17);
    expect(parts.every((p) => p.length <= sealedChunkSize), isTrue);
    expect(parts.fold<int>(0, (n, p) => n + p.length), big.length);
  });
}
