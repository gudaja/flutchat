/// W przeglądarce plik odtwarza przeglądarka, z jej zasadami TLS.
Future<(Uri, Map<String, String>)> relayedSource(
  Uri url,
  Map<String, String> headers,
) async => (url, headers);

void releaseRelayedSource(Uri source) {}
