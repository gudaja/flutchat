import 'dart:io';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Gniazdo przez nowy `HttpClient()`, czyli z bieżącymi `HttpOverrides` (zaufanie do
/// certyfikatów aplikacji, KS-13).
///
/// `WebSocketChannel.connect` używa wspólnego, statycznego klienta `dart:io`, który powstaje
/// przy pierwszym gnieździe w izolacie i potem nie zmienia już zasad TLS (np. gdy powstał,
/// zanim aplikacja ustawiła `HttpOverrides.global`). Klient jest zamykany po nawiązaniu
/// połączenia: przejęte gniazdo do niego nie należy.
WebSocketChannel connectWebSocket(Uri uri) {
  final client = HttpClient();
  final channel = IOWebSocketChannel.connect(uri, customClient: client);
  channel.ready.whenComplete(client.close).ignore();
  return channel;
}
