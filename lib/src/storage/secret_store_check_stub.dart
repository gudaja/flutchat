import 'dart:js_interop';

/// W przeglądarce magazyn (`flutter_secure_storage` na WebCrypto) działa tylko w bezpiecznym
/// kontekście (https albo localhost). Na zwykłym http wtyczka rzuca `UnsupportedError` przy
/// zapisie i przy odczycie istniejącego wpisu, więc blokady nie da się wtedy włączyć, a sesje
/// są tylko w pamięci karty. Ten plik dostaje tylko przeglądarka (na pozostałych systemach
/// jest `secret_store_check_io.dart`).
Future<bool> systemSecretStoreUsable() async => secureContext;

/// `window.isSecureContext`.
bool get secureContext => _isSecureContext ?? false;

@JS('isSecureContext')
external bool? get _isSecureContext;

/// W przeglądarce klucza bazy nie ma gdzie trzymać; sprawdzenie od nowa nic nie zmienia.
Future<bool> recheckSystemSecretStore() async => secureContext;
