import 'dart:async';

import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/links/link_queue_cubit.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutchat/src/room/panels/room_panels.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Otwiera adres poza aplikacją (konferencja w przeglądarce); fałsz, gdy się nie udało.
typedef ExternalUrlLauncher = Future<bool> Function(Uri url);

Future<bool> _launchExternal(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Najdłużej czekamy na listę pokoi przy linku z samą nazwą pokoju.
const _roomListWait = Duration(seconds: 10);

enum _Answer { confirm, reject, stale }

/// Linki systemowe (SYS-04) w działającej aplikacji: okna zgody dla bieżącego pytania
/// kolejki, wykonanie gotowych linków (pokój, wiadomość, wątek, zaproszenie, logowanie,
/// konferencja) i krótkie komunikaty (zły link, inny serwer, czekanie na zalogowanie).
///
/// Podaje kolejce listę znanych serwerów (zapamiętane sesje, bieżące konto z `Site_Url`,
/// wybrany serwer logowania) i zmiany konta. Do zakończenia odczytu sesji przy starcie nic
/// nie pokazuje, bo link z zimnego startu bywa wtedy jeszcze nierozpoznany.
///
/// Leży w `MaterialApp.builder`: nad nim [SessionCubit], [ServerCubit] i [InviteFlow],
/// okna otwiera w nawigatorze [router].
class SystemLinks extends StatefulWidget {
  const SystemLinks({
    required this.hub,
    required this.router,
    required this.sessionStore,
    required this.child,
    this.launch = _launchExternal,
    super.key,
  });

  final LinkHub hub;
  final GoRouter router;
  final SessionStore sessionStore;
  final ExternalUrlLauncher launch;
  final Widget child;

  @override
  State<SystemLinks> createState() => _SystemLinksState();
}

class _SystemLinksState extends State<SystemLinks> {
  late final SessionCubit _session;
  late final ServerCubit _server;
  final _subscriptions = <StreamSubscription<Object?>>[];
  StreamSubscription<ServerSettings>? _settings;

  /// Konto, którego ustawień słuchamy, i jego `Site_Url`.
  Account? _account;
  String _siteUrl = '';
  List<Session> _stored = const [];
  bool _storedLoaded = false;

  /// Ile złych linków już zgłoszono.
  int _invalidSeen = 0;

  /// Linki czekające na zalogowanie, o których już powiedzieliśmy.
  final _noticed = <int>{};
  bool _performing = false;

  /// Otwarte okno zgody: dla którego linku i jego kontekst (do zamknięcia, gdy pytanie
  /// przestało być aktualne).
  int? _promptId;
  BuildContext? _promptContext;

  LinkQueueCubit get _queue => widget.hub.queue;

  @override
  void initState() {
    super.initState();
    _session = context.read<SessionCubit>();
    _server = context.read<ServerCubit>();
    _subscriptions
      ..add(_queue.stream.listen((_) => _update()))
      ..add(_session.stream.listen(_onSession))
      ..add(_server.stream.listen((_) => _refreshKnown()));
    unawaited(_loadStored());
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_settings?.cancel());
    super.dispose();
  }

  Future<void> _loadStored() async {
    try {
      _stored = await widget.sessionStore.readAll();
    } on Exception {
      // Bez listy znanym serwerem jest tylko bieżące konto.
    }
    if (!mounted) return;
    _storedLoaded = true;
    _onSession(_session.state);
  }

  void _onSession(SessionState state) {
    if (!mounted || state.status == SessionStatus.restoring) return;
    final account = state.status == SessionStatus.loggedIn
        ? state.account
        : null;
    if (!identical(account, _account)) {
      _account = account;
      _siteUrl = '';
      unawaited(_settings?.cancel());
      _settings = account?.data.watchSettings().listen((settings) {
        final site = settings.text('Site_Url');
        if (site == _siteUrl) return;
        _siteUrl = site;
        _refreshKnown();
      }, onError: (Object _) {});
      // Nowe logowanie dopisało sesję do magazynu.
      if (_storedLoaded) unawaited(_reloadStored());
    }
    _refreshKnown();
    _queue.sessionChanged(account?.session.baseUrl);
    _update();
  }

  Future<void> _reloadStored() async {
    try {
      _stored = await widget.sessionStore.readAll();
    } on Exception {
      return;
    }
    if (mounted) _refreshKnown();
  }

  void _refreshKnown() {
    if (!mounted || !_storedLoaded) return;
    final servers = <String, KnownServer>{};
    void add(Uri baseUrl, [String siteUrl = '']) {
      final key = serverKey(baseUrl);
      final known = servers[key];
      if (known == null || known.siteUrl.isEmpty) {
        servers[key] = KnownServer(baseUrl, siteUrl: siteUrl);
      }
    }

    final account = _account;
    if (account != null) add(account.session.baseUrl, _siteUrl);
    for (final session in _stored) {
      add(session.baseUrl);
    }
    final chosen = _server.state.server;
    if (_server.state.status == ServerStatus.ready && chosen != null) {
      add(chosen.baseUrl);
    }
    widget.hub.setKnownServers(servers.values);
  }

  bool get _settled =>
      mounted &&
      _storedLoaded &&
      _session.state.status != SessionStatus.restoring;

  void _update() {
    if (!_settled) return;
    final state = _queue.state;
    if (state.invalid > _invalidSeen) {
      _invalidSeen = state.invalid;
      _tell(context.l10n.linkInvalid);
    }
    final prompt = state.prompt;
    if (prompt?.id != _promptId) {
      _closeStalePrompt();
      if (prompt != null) unawaited(_ask(prompt));
    }
    for (final request in state.requests) {
      if (request.step == LinkStep.waitingForLogin &&
          _noticed.add(request.id)) {
        unawaited(_waiting(request));
      }
    }
    final ready = state.ready;
    if (ready != null && !_performing) {
      _performing = true;
      unawaited(
        _perform(ready).whenComplete(() {
          _performing = false;
          _queue.complete(ready.id);
          if (mounted) _update();
        }),
      );
    }
  }

  void _tell(String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));

  // --- Okna zgody -------------------------------------------------------------

  void _closeStalePrompt() {
    final dialog = _promptContext;
    _promptId = null;
    _promptContext = null;
    if (dialog != null && dialog.mounted) {
      Navigator.of(dialog).pop(_Answer.stale);
    }
  }

  Future<void> _ask(LinkRequest request) async {
    final navigator = widget.router.routerDelegate.navigatorKey.currentContext;
    if (navigator == null) {
      // Nawigator jeszcze nie istnieje (pierwsza klatka): spróbujemy po niej.
      WidgetsBinding.instance.addPostFrameCallback((_) => _update());
      return;
    }
    _promptId = request.id;
    // Zamknięcie przez użytkownika (przyciski, Esc, tło, krzyżyk) to zawsze zdjęcie okna
    // ze stosu. Przekierowanie routera (np. przy starcie z `/pokoje` na ekran serwera)
    // usuwa okno razem ze stroną bez zdjęcia: to nie jest odmowa.
    var closedByUser = false;
    final answer = await showRcModal<_Answer>(
      context: navigator,
      builder: (dialog) {
        if (_promptId == request.id) _promptContext = dialog;
        return PopScope(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) closedByUser = true;
          },
          child: _LinkPrompt(request: request),
        );
      },
    );
    if (_promptId == request.id) {
      _promptId = null;
      _promptContext = null;
    }
    if (answer == null && !closedByUser) {
      // Pytanie zostaje w kolejce; zadajemy je jeszcze raz na nowej stronie.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _update();
      });
      return;
    }
    switch (answer) {
      case _Answer.confirm:
        _queue.confirm(request.id);
      case _Answer.stale:
        break;
      case _Answer.reject || null:
        _queue.reject(request.id);
    }
  }

  // --- Czekanie na zalogowanie ------------------------------------------------

  Future<void> _waiting(LinkRequest request) async {
    final l10n = context.l10n;
    final host = serverLabel(request.link.target);
    final account = _account;
    if (account != null) {
      // Jedno konto naraz: link do innego serwera nie zostaje cicho w kolejce.
      _tell(l10n.linkOtherServer(host, serverLabel(account.session.baseUrl)));
      _queue.reject(request.id);
      return;
    }
    _tell(l10n.linkWaitingForLogin(host));
    await _signInOn(request.link.target);
  }

  /// Ekran logowania na [server] (najpierw sprawdzenie serwera, jeśli inny niż wybrany).
  Future<void> _signInOn(Uri server) async {
    final current = _server.state.server;
    final ready =
        _server.state.status == ServerStatus.ready &&
        current != null &&
        sameServer(current.baseUrl, server);
    if (!ready) await _server.check(server.toString());
    if (!mounted || _server.state.status != ServerStatus.ready) return;
    if (_session.state.status == SessionStatus.loggedIn) return;
    widget.router.go(Routes.login);
  }

  // --- Wykonanie --------------------------------------------------------------

  Future<void> _perform(LinkRequest request) async {
    final l10n = context.l10n;
    switch (request.link) {
      case final InviteDeepLink link:
        context.read<InviteFlow>().start(
          InviteLink(
            server: link.invite.server,
            token: link.invite.token,
            knownServer: link.knownServer?.baseUrl,
          ),
          // O obcy serwer zapytało już okno zgody kolejki.
          serverConfirmed: true,
        );
        widget.router.go(Routes.invite);
      case final AuthDeepLink link:
        if (_account != null) {
          _tell(l10n.linkLoginWhileSignedIn(serverLabel(link.target)));
          return;
        }
        widget.hub.pendingLogin.value = link;
        await _signInOn(link.target);
      case final ConferenceDeepLink link:
        var opened = false;
        try {
          opened = await widget.launch(link.url);
        } on Exception {
          opened = false;
        }
        if (!opened && mounted) _tell(l10n.linkOpenFailed);
      case final RoomDeepLink link:
        await _openRoom(link);
    }
  }

  Future<void> _openRoom(RoomDeepLink link) async {
    final account = _account;
    if (account == null) return;
    final l10n = context.l10n;
    try {
      final rid = link.rid ?? await _findRoom(account, link);
      if (!mounted) return;
      if (rid == null) {
        _tell(l10n.linkRoomNotFound);
        return;
      }
      var thread = link.threadId;
      final messageId = link.messageId;
      if (thread == null && messageId != null) {
        // Odpowiedź w wątku otwieramy w panelu wątku.
        thread = (await account.api.message(messageId))?.threadId;
        if (!mounted) return;
      }
      final path = thread == null
          ? Routes.room(rid)
          : Routes.roomPanel(rid, RoomPanelIds.thread, thread);
      widget.router.go(
        messageId == null ? path : Routes.withMessage(path, messageId),
      );
    } on RcException {
      if (mounted) _tell(l10n.linkOpenFailed);
    }
  }

  /// Pokój po nazwie z linku: rozmowa bezpośrednia przez serwer, pozostałe z listy pokoi.
  Future<String?> _findRoom(Account account, RoomDeepLink link) async {
    final name = link.name;
    if (name == null || name.isEmpty) return null;
    final List<RoomEntry> rooms;
    try {
      rooms = await account.data.rooms.watchRooms().first.timeout(
        _roomListWait,
      );
    } on TimeoutException {
      return null;
    }
    if (link.kind == RoomLinkKind.direct) {
      // Klient web podaje `direct/<rid>`, starsze linki login rozmówcy.
      for (final entry in rooms) {
        if (entry.type == RoomType.direct &&
            (entry.rid == name || entry.subscription.name == name)) {
          return entry.rid;
        }
      }
      return account.data.rooms.openDirectMessage([name]);
    }
    // Nazwa jest unikalna wśród kanałów i grup prywatnych; typ z linku tylko podpowiada
    // (zdarzają się linki `channel/` do grup prywatnych).
    final wanted = link.kind == RoomLinkKind.group
        ? RoomType.privateGroup
        : RoomType.channel;
    final matches = [
      for (final entry in rooms)
        if (entry.subscription.name == name && entry.type != RoomType.direct)
          entry,
    ];
    for (final entry in matches) {
      if (entry.type == wanted) return entry.rid;
    }
    if (matches.isNotEmpty) return matches.first.rid;
    return null;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Pytanie o link: obcy serwer albo logowanie tokenem z linku. Adres serwera docelowego
/// (tam pójdzie token) z portem i podścieżką, punycode bez zamiany.
class _LinkPrompt extends StatelessWidget {
  const _LinkPrompt({required this.request});

  final LinkRequest request;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final link = request.link;
    final host = serverLabelInline(link.target);
    final login = request.step == LinkStep.confirmLogin;
    return RcModal(
      title: login ? l10n.linkConfirmLoginTitle : l10n.linkConfirmServerTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context, _Answer.reject),
          child: Text(l10n.cancel),
        ),
        RcButton(
          size: RcButtonSize.medium,
          autofocus: true,
          onPressed: () => Navigator.pop(context, _Answer.confirm),
          child: Text(login ? l10n.linkSignIn : l10n.linkOpen),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            login
                ? l10n.linkConfirmLoginBody(host)
                : l10n.linkConfirmServerBody(host),
          ),
          if (login) ...[
            SizedBox(height: m.spacing(8)),
            Text(
              link.isKnownServer
                  ? l10n.linkServerKnown
                  : l10n.linkServerUnknown,
            ),
          ],
        ],
      ),
    );
  }
}
