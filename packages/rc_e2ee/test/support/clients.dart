import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

import 'fake_server.dart';

/// Klient na atrapie, bez timera rozdawania (testy wołają `distributeKeys` same).
E2eClient fakeClient(
  FakeE2eServer server,
  String uid, {
  E2eKeyStore? store,
  List<String>? log,
  E2eKeyRequestSender? requestRoomKey,
  E2eSettings settings = const E2eSettings(enabled: true),
  FakeE2eApi? api,
  Duration serverWait = const Duration(seconds: 3),
}) => E2eClient(
  api: api ?? server.api(uid),
  store: store ?? MemoryE2eKeyStore(),
  settings: settings,
  logger: log?.add,
  requestRoomKey: requestRoomKey,
  secureContext: true,
  distributionInterval: Duration.zero,
  serverWait: serverWait,
);

/// Klient z kluczami, po potwierdzeniu zapisania hasła. Zwraca też losowe hasło.
Future<(E2eClient, String)> readyClient(
  FakeE2eServer server,
  String uid, {
  E2eKeyStore? store,
  List<String>? log,
  FakeE2eApi? api,
}) async {
  final events = log ?? <String>[];
  final client = fakeClient(server, uid, store: store, log: events, api: api);
  await client.start();
  final password =
      client.passwordToSave ??
      (throw StateError('start: ${client.state.name} $events'));
  await client.confirmPasswordSaved();
  return (client, password);
}

/// Odszyfrowany tekst wiadomości albo wyjątek testu, gdy się nie udało.
Future<String> decryptedText(E2eClient client, Json raw) async {
  final result = await client.decryptMessage(raw);
  if (result is! E2eDecrypted) {
    throw StateError(
      'nie odszyfrowano: $result ${switch (result) {
        E2eUndecryptable(:final reason) => reason.name,
        _ => '',
      }}',
    );
  }
  return result.message['msg']! as String;
}
