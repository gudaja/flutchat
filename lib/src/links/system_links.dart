import 'dart:async';

import 'package:flutchat/src/account_access/invite_flow.dart';
import 'package:flutchat/src/account_access/invite_link.dart';
import 'package:flutchat/src/app/account_switcher.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/link_hub.dart';
import 'package:flutchat/src/links/link_queue_cubit.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutchat/src/rooms/room_links.dart';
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

  /// Otwarte konta (KS-06), ich ustawienia i `Site_Url`.
  final _accounts = <Account, StreamSubscription<ServerSettings>>{};
  final _siteUrls = <Account, String>{};

  /// Aktywne konto (ekrany).
  Account? get _account => _session.state.status == SessionStatus.loggedIn
      ? _session.state.account
      : null;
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
    for (final subscription in _accounts.values) {
      unawaited(subscription.cancel());
    }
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
    final open = state.openAccounts.toList();
    var changed = false;
    for (final account in _accounts.keys.toList()) {
      if (open.contains(account)) continue;
      unawaited(_accounts.remove(account)!.cancel());
      _siteUrls.remove(account);
      changed = true;
    }
    for (final account in open) {
      if (_accounts.containsKey(account)) continue;
      changed = true;
      _accounts[account] = account.data.watchSettings().listen((settings) {
        final site = settings.text('Site_Url');
        if (site == _siteUrls[account]) return;
        _siteUrls[account] = site;
        _refreshKnown();
      }, onError: (Object _) {});
    }
    // Nowe logowanie dopisało sesję do magazynu.
    if (changed && _storedLoaded) unawaited(_reloadStored());
    _refreshKnown();
    _queue.sessionsChanged([for (final a in open) a.session.baseUrl]);
    _update();
  }

  /// Otwarte konto na serwerze [target] (także pod adresem `Site_Url`); przy kilku kontach na
  /// tym serwerze aktywne ma pierwszeństwo.
  Account? _accountFor(Uri target) {
    final known = findKnownServer(target, _known());
    bool matches(Account account) =>
        sameServer(account.session.baseUrl, target) ||
        (known != null && sameServer(account.session.baseUrl, known.baseUrl));
    final active = _account;
    if (active != null && matches(active)) return active;
    return _session.state.openAccounts.where(matches).firstOrNull;
  }

  /// Wpis listy kont (także otwierany albo z odrzuconym tokenem) na serwerze [target].
  AccountEntry? _entryFor(Uri target) {
    final known = findKnownServer(target, _known());
    return _session.state.accounts
        .where(
          (entry) =>
              sameServer(entry.session.baseUrl, target) ||
              (known != null &&
                  sameServer(entry.session.baseUrl, known.baseUrl)),
        )
        .firstOrNull;
  }

  Iterable<KnownServer> _known() => [
    for (final account in _accounts.keys)
      KnownServer(account.session.baseUrl, siteUrl: _siteUrls[account] ?? ''),
  ];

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

    for (final account in _accounts.keys) {
      add(account.session.baseUrl, _siteUrls[account] ?? '');
    }
    for (final session in _stored) {
      add(session.baseUrl);
    }
    // Konta otwierane w tle i z odrzuconym tokenem (sesji odrzuconej nie ma już w magazynie).
    for (final entry in _session.state.accounts) {
      add(entry.session.baseUrl);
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
    final entry = _entryFor(request.link.target);
    switch (entry?.status) {
      case AccountEntryStatus.opening:
        // Zimny start: konto z linku otwiera się w tle. Link wykona się, gdy będzie gotowe;
        // jeśli się nie otworzy, przy następnej zmianie kont zapytamy o logowanie.
        _noticed.remove(request.id);
        return;
      case AccountEntryStatus.rejected:
        // Konto jest, ale token odrzucono: ponowne logowanie na nim, nie drugie konto.
        _tell(l10n.linkWaitingForLogin(host));
        _session.activate(entry!.key);
        return;
      case AccountEntryStatus.open || null:
        break;
    }
    if (_session.state.openAccounts.isNotEmpty) {
      // Serwer bez konta: dodanie konta obok obecnych, a nie zastąpienie (KS-06).
      _tell(l10n.linkAddAccount(host));
      _session.startAdding();
    } else {
      _tell(l10n.linkWaitingForLogin(host));
    }
    await _signInOn(request.link.target);
  }

  /// Ekran logowania na [server] (najpierw sprawdzenie serwera, jeśli inny niż wybrany).
  /// Fałsz, gdy do niego nie doszło (serwer nie odpowiada, konto już otwarte).
  Future<bool> _signInOn(Uri server) async {
    final current = _server.state.server;
    final ready =
        _server.state.status == ServerStatus.ready &&
        current != null &&
        sameServer(current.baseUrl, server);
    if (!ready) await _server.check(server.toString());
    if (!mounted || _server.state.status != ServerStatus.ready) return false;
    if (_session.state.status == SessionStatus.loggedIn &&
        !_session.state.adding) {
      return false;
    }
    widget.router.go(Routes.login);
    return true;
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
        // Przy otwartych kontach link logowania dodaje konto obok nich (KS-06).
        if (_session.state.openAccounts.isNotEmpty) _session.startAdding();
        widget.hub.pendingLogin.value = link;
        if (!await _signInOn(link.target)) {
          // Token nie czeka w pamięci na późniejszy, ręczny wybór tego serwera.
          if (identical(widget.hub.pendingLogin.value, link)) {
            widget.hub.pendingLogin.value = null;
          }
          if (mounted) _tell(l10n.linkOpenFailed);
        }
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
    final account = _accountFor(link.target) ?? _account;
    if (account == null) return;
    final name = link.name;
    final rid =
        link.rid ??
        (name == null ? null : await findLinkedRoom(account, link.kind, name));
    if (!mounted) return;
    if (rid == null) {
      _tell(context.l10n.linkRoomNotFound);
      return;
    }
    // Odpowiedź w wątku, wiadomość usuniętą albo niedostępną rozpoznaje ekran pokoju po
    // `?msg=` (tak samo jak adres web), więc tu nie pytamy o nią serwera.
    final location = roomLinkLocation(
      rid,
      messageId: link.messageId,
      threadId: link.threadId,
    );
    final switcher = context.read<AccountSwitcher?>();
    if (switcher == null || identical(account, _account)) {
      widget.router.go(
        switcher?.locationFor(account.session.accountKey, location) ?? location,
      );
    } else {
      // Konto z serwera linku, choć aktywne było inne.
      switcher.open(account.session.accountKey, location);
    }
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
    final login = request.step == LinkStep.confirmLogin;
    final t = RcTypography.of(context);
    final c = RcColors.of(context);
    final gap = SizedBox(height: m.spacing(8));
    // Najpierw to, co ostrzega (serwer spoza aplikacji), potem adres w osobnym wierszu: przy
    // wąskim oknie i dużym tekście ostrzeżenie jest widoczne bez przewijania, a adres łamie
    // się w czytelnych miejscach.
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
        // Bez autofocus: okno wyskakuje samo (link z cudzej strony), a Enter albo spacja
        // wciśnięte w tej chwili w innym polu nie mogą go potwierdzić.
        RcButton(
          size: RcButtonSize.medium,
          onPressed: () => Navigator.pop(context, _Answer.confirm),
          child: Text(login ? l10n.linkSignIn : l10n.linkOpen),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (login) ...[
            Text(
              link.isKnownServer
                  ? l10n.linkServerKnown
                  : l10n.linkServerUnknown,
              style: link.isKnownServer
                  ? null
                  : t.p2b.copyWith(color: c.fontDefault),
            ),
            gap,
          ],
          Text(login ? l10n.linkConfirmLoginLead : l10n.linkConfirmServerLead),
          gap,
          Text(
            serverLabelBreakable(link.target),
            semanticsLabel: serverLabel(link.target),
            style: t.p2b.copyWith(color: c.fontDefault),
          ),
          gap,
          Text(login ? l10n.linkConfirmLoginHint : l10n.linkConfirmServerHint),
        ],
      ),
    );
  }
}
