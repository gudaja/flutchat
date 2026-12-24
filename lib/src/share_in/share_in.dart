import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/media/file_media_source.dart';
import 'package:flutchat/src/room/composer/uploads.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/share_in/share_inbox.dart';
import 'package:flutchat/src/share_in/share_sheet.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Udostępnienia z innych aplikacji w działającej aplikacji (SYS-05): okno udostępniania dla
/// każdej paczki ze skrzynki, po kolei.
///
/// Paczka czeka, aż sesja się wczyta i otworzy się choć jedno konto; bez konta raz mówi,
/// że trzeba się zalogować, i otwiera okno po zalogowaniu. Po wysłaniu do jednego pokoju
/// otwiera ten pokój (także na innym koncie niż aktywne). Raz po starcie sprząta stare kopie.
///
/// Leży w `MaterialApp.builder` pod blokadą (paczki i tak czekają na odblokowanie w
/// [ShareInbox]); okna otwiera w nawigatorze [router].
class ShareIn extends StatefulWidget {
  const ShareIn({
    required this.inbox,
    required this.router,
    required this.onOpen,
    required this.child,
    this.openFile = fileMediaSource,
    this.chooseUploads = showUploadDialog,
    super.key,
  });

  /// Co ile sprzątać kopie wysyłek wznowionych po restarcie, dopóki jakieś trwają.
  static const resweepAfter = Duration(minutes: 2);

  final ShareInbox inbox;
  final GoRouter router;

  /// Otwiera adres `location` na koncie `accountKey` (przełącza konto, jeśli trzeba).
  final void Function(String accountKey, String location) onOpen;
  final ShareFileOpener openFile;
  final ShareUploadChooser chooseUploads;
  final Widget child;

  @override
  State<ShareIn> createState() => _ShareInState();
}

class _ShareInState extends State<ShareIn> {
  late final SessionCubit _session;
  StreamSubscription<SessionState>? _changes;
  bool _showing = false;
  bool _swept = false;
  Timer? _resweep;

  /// Paczka, przy której już powiedziano, że trzeba się zalogować.
  String? _noticed;

  @override
  void initState() {
    super.initState();
    _session = context.read<SessionCubit>();
    _changes = _session.stream.listen((_) => _schedule());
    widget.inbox.addListener(_schedule);
    _schedule();
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    _resweep?.cancel();
    widget.inbox.removeListener(_schedule);
    super.dispose();
  }

  bool _scheduled = false;

  /// Sprawdzenie po klatce: zmiana sesji przestawia ekrany, a zamknięte okno kończy się
  /// zdejmować z nawigatora dopiero po swoim wyniku. Okno otwarte w trakcie by przepadło.
  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _scheduled = false;
        _update();
      })
      ..scheduleFrame();
  }

  bool get _opening => _session.state.accounts.any(
    (entry) => entry.status == AccountEntryStatus.opening,
  );

  void _update() {
    if (!mounted) return;
    final state = _session.state;
    if (state.status == SessionStatus.restoring) return;
    _sweepOnce();
    if (_showing) return;
    final batch = widget.inbox.next;
    if (batch == null) return;
    final accounts = state.openAccounts.toList();
    if (accounts.isEmpty) {
      if (_opening || _noticed == batch.id) return;
      _noticed = batch.id;
      _tell(context.l10n.shareNeedsAccount);
      return;
    }
    final dialogContext =
        widget.router.routerDelegate.navigatorKey.currentContext;
    if (dialogContext == null) {
      _schedule();
      return;
    }
    final taken = widget.inbox.take();
    if (taken == null) return;
    _showing = true;
    final active = state.account;
    unawaited(
      showShareSheet(
            dialogContext,
            batch: taken,
            accounts: accounts,
            initial: active != null && accounts.contains(active)
                ? active
                : accounts.first,
            inbox: widget.inbox,
            openFile: widget.openFile,
            chooseUploads: widget.chooseUploads,
          )
          .then((outcome) {
            if (!mounted) return;
            if (outcome != null) {
              _tell(context.l10n.shareSent);
              if (outcome.rids case [final rid]) {
                widget.onOpen(
                  outcome.account.session.accountKey,
                  Routes.room(rid),
                );
              }
            }
          })
          .whenComplete(() {
            _showing = false;
            if (mounted) _schedule();
          }),
    );
  }

  /// Kopie sprzed startu, gdy wszystkie konta są już otwarte (ich wysyłki odwołują się
  /// do swoich kopii, a otwierane konto wznawia wysyłki z dysku).
  void _sweepOnce() {
    if (_swept || _opening) return;
    _swept = true;
    unawaited(_sweep());
  }

  Future<void> _sweep() async {
    final keep = <String>{};
    for (final account in _session.state.openAccounts) {
      if (account.data case final PendingUploadRepository pending) {
        try {
          for (final upload in (await pending.readPendingUploads()).values) {
            if (upload['path'] case final String path) keep.add(path);
          }
        } on Object catch (error) {
          // Bez listy nie wiadomo, co jest potrzebne: sprzątanie przy następnym starcie.
          debugPrint('Udostępnianie, sprzątanie: ${error.runtimeType}');
          return;
        }
      }
    }
    await widget.inbox.sweep(keepPaths: keep);
    // Wysyłki sprzed restartu jeszcze trwają: ich kopie znikną przy kolejnym sprzątaniu.
    if (mounted && widget.inbox.hasReferenced) {
      _resweep = Timer(ShareIn.resweepAfter, () => unawaited(_sweep()));
    }
  }

  void _tell(String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => widget.child;
}
