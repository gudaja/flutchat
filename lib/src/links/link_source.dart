import 'dart:async';

import 'package:app_links/app_links.dart';

/// Skąd przychodzą linki systemowe. Implementacja na `app_links`: [AppLinksSource]; testy
/// podają atrapę.
abstract interface class LinkSource {
  /// Wszystkie linki: ten, którym uruchomiono aplikację (zimny start), i kolejne, gdy już
  /// działa. Na Linuksie i Windowsie link otwarty przy działającej aplikacji uruchamia drugą
  /// kopię, która przekazuje go pierwszej i kończy pracę (zmiany w `linux/runner` i
  /// `windows/runner`).
  Stream<Uri> get links;
}

/// [LinkSource] na `app_links`. Utwórz możliwie wcześnie (przed `runApp` albo w pierwszej
/// klatce), żeby nie zgubić linku z zimnego startu.
///
/// Web daje tylko adres startowy strony (każdy, także zwykły adres aplikacji), więc tam linki
/// systemowe sprowadzają się do adresów serwera wklejonych przez użytkownika.
class AppLinksSource implements LinkSource {
  AppLinksSource([AppLinks? appLinks]) : _appLinks = appLinks ?? AppLinks();

  final AppLinks _appLinks;

  @override
  Stream<Uri> get links => _appLinks.uriLinkStream;
}
