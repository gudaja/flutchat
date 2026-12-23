import 'package:web_socket_channel/web_socket_channel.dart';

/// W przeglądarce gniazdo otwiera przeglądarka, z jej zasadami TLS.
WebSocketChannel connectWebSocket(Uri uri) => WebSocketChannel.connect(uri);
