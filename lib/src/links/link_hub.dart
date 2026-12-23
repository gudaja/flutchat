import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/link_queue_cubit.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutter/foundation.dart';

/// Kolejka linków systemowych z listą znanych serwerów (SYS-04). Powstaje w `main` przed
/// `runApp`, żeby nie zgubić linku z zimnego startu; listę serwerów i sesję podaje jej potem
/// widżet `SystemLinks`.
class LinkHub {
  LinkHub({LinkSource? source}) {
    queue = LinkQueueCubit(knownServers: () => _known);
    if (source != null) queue.attach(source);
  }

  late final LinkQueueCubit queue;
  List<KnownServer> _known = const [];

  /// Link logowania po zgodzie użytkownika, do wykonania przez ekran logowania na serwerze
  /// [DeepLink.target] (`ExternalLoginCubit.loginWithLink`). Token tylko w pamięci.
  final pendingLogin = ValueNotifier<AuthDeepLink?>(null);

  Iterable<KnownServer> get knownServers => _known;

  /// Nowa lista serwerów dodanych w aplikacji; kolejka rozpoznaje czekające linki od nowa.
  void setKnownServers(Iterable<KnownServer> servers) {
    final next = List<KnownServer>.unmodifiable(servers);
    if (listEquals(next, _known)) return;
    _known = next;
    queue.serversChanged();
  }

  /// Oddaje link logowania dla [server] (i zapomina go); null, gdy żaden nie czeka.
  AuthDeepLink? takeLogin(Uri server) {
    final link = pendingLogin.value;
    if (link == null || !sameServer(link.target, server)) return null;
    pendingLogin.value = null;
    return link;
  }

  Future<void> close() async {
    pendingLogin.dispose();
    await queue.close();
  }
}
