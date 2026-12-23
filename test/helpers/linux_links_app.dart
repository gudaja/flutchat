/// Aplikacja do sprawdzenia linków systemowych na Linuksie (test/helpers/linux_links_check.sh):
/// każdy link z `app_links` i wynik kolejki [LinkQueueCubit] dopisuje do pliku
/// `FLUTCHAT_LINKS_OUT`. Tylko do testów, bez prawdziwych tokenów.
///
///   flutter build linux --debug -t test/helpers/linux_links_app.dart
library;

import 'dart:io';

import 'package:flutchat/src/links/link_queue_cubit.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutter/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final out = File(Platform.environment['FLUTCHAT_LINKS_OUT']!);
  final queue = LinkQueueCubit(
    knownServers: () => [KnownServer(Uri.parse('https://chat.firma.pl'))],
  );
  var seen = 0;
  queue.stream.listen((state) {
    for (final request in state.requests.skip(seen)) {
      out.writeAsStringSync(
        '${request.link.action.name} ${request.step.name}\n',
        mode: FileMode.append,
        flush: true,
      );
    }
    seen = state.requests.length;
  });
  queue.attach(AppLinksSource());
  out.writeAsStringSync('started\n', mode: FileMode.append, flush: true);
  runApp(const SizedBox.shrink());
}
