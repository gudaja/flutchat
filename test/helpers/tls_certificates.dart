// Certyfikaty do testów TLS (KS-13), tworzone przez `openssl` w katalogu tymczasowym:
// nic nie trafia do repozytorium. Pliki w [createTestCertificates]:
// - `self.crt`/`self.key`, `other.crt`/`other.key`: własne, dla nazwy spoza testu;
// - `ca.crt`: urząd testowy; `leaf.crt`/`leaf.key`: od urzędu, dla IP 127.0.0.1;
// - `client.p12`: certyfikat klienta od urzędu, hasło `tajne`;
// - `inter.crt`: urząd pośredni od `ca`; `deep.crt`/`deep.key`: od pośredniego, dla IP
//   127.0.0.1; `deep-chain.crt`: ten certyfikat z pośrednim (tak wysyła serwer).
import 'dart:io';

/// Czy jest `openssl` (bez niego testy TLS są pomijane).
bool hasOpenssl() {
  try {
    return Process.runSync('openssl', ['version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

Future<void> _run(String dir, List<String> args) async {
  final result = await Process.run('openssl', args, workingDirectory: dir);
  if (result.exitCode != 0) {
    throw StateError('openssl ${args.first}: ${result.stderr}');
  }
}

const _ec = ['-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1'];

Future<void> createTestCertificates(String dir) async {
  Future<void> selfSigned(String name) => _run(dir, [
    'req', '-x509', ..._ec, '-nodes', '-days', '2', //
    '-keyout', '$name.key', '-out', '$name.crt',
    '-subj', '/CN=flutchat-$name',
    '-addext', 'subjectAltName=DNS:flutchat-$name.invalid',
  ]);
  await selfSigned('self');
  await selfSigned('other');
  await _run(dir, [
    'req', '-x509', ..._ec, '-nodes', '-days', '2', //
    '-keyout', 'ca.key', '-out', 'ca.crt', '-subj', '/CN=flutchat test CA',
    '-addext', 'basicConstraints=critical,CA:TRUE',
    '-addext', 'keyUsage=keyCertSign',
  ]);
  await File('$dir/leaf.ext').writeAsString('subjectAltName=IP:127.0.0.1\n');
  await File('$dir/inter.ext').writeAsString(
    'basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign\n',
  );
  Future<void> signed(
    String name,
    String subject, {
    String? ext,
    String issuer = 'ca',
  }) async {
    await _run(dir, [
      'req', ..._ec, '-nodes', '-keyout', '$name.key', '-out', '$name.csr', //
      '-subj', subject,
    ]);
    await _run(dir, [
      'x509', '-req', '-in', '$name.csr', '-CA', '$issuer.crt', //
      '-CAkey', '$issuer.key',
      '-CAcreateserial', '-days', '2', '-out', '$name.crt', //
      if (ext != null) ...['-extfile', ext],
    ]);
  }

  await signed('leaf', '/CN=127.0.0.1', ext: 'leaf.ext');
  await signed('client', '/CN=flutchat-klient');
  await signed('inter', '/CN=flutchat test posredni', ext: 'inter.ext');
  await signed('deep', '/CN=127.0.0.1', ext: 'leaf.ext', issuer: 'inter');
  await File('$dir/deep-chain.crt').writeAsString(
    await File('$dir/deep.crt').readAsString() +
        await File('$dir/inter.crt').readAsString(),
  );
  await _run(dir, [
    'pkcs12', '-export', '-inkey', 'client.key', '-in', 'client.crt', //
    '-out', 'client.p12', '-passout', 'pass:tajne',
  ]);
}

Future<String> certificateFingerprint(String path) async {
  final result = await Process.run('openssl', [
    'x509', '-in', path, '-noout', '-fingerprint', '-sha256', //
  ]);
  final text = '${result.stdout}'.trim();
  return text
      .substring(text.indexOf('=') + 1)
      .replaceAll(':', '')
      .toLowerCase();
}
