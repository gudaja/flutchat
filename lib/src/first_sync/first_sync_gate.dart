import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Najdłużej czekamy na pierwsze dane konta, zanim pokażemy błąd.
const firstSyncTimeout = Duration(seconds: 30);

/// Pierwsza synchronizacja nowego konta. Lista pokoi czeka na nią bez końca (z kręciołkiem),
/// więc gdy połączenie nie wychodzi (stan `waiting` przed pierwszymi danymi) albo trwa
/// dłużej niż [timeout], zamiast [child] jest błąd z „Spróbuj ponownie” i „Wyloguj”.
///
/// Synchronizacja dalej ponawia sama: jeśli dane dojdą w czasie pokazywania błędu, [child]
/// wraca od razu. Konto, które ma już dane w bazie, przechodzi bez zmian (lista pokoi
/// przychodzi od razu).
class FirstSyncGate extends StatefulWidget {
  const FirstSyncGate({
    required this.account,
    required this.child,
    this.timeout = firstSyncTimeout,
    super.key,
  });

  final Account account;
  final Widget child;
  final Duration timeout;

  @override
  State<FirstSyncGate> createState() => _FirstSyncGateState();
}

class _FirstSyncGateState extends State<FirstSyncGate> {
  bool _synced = false;
  bool _failed = false;
  bool _retrying = false;
  StreamSubscription<List<RoomEntry>>? _rooms;
  StreamSubscription<RealtimeStatus>? _status;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(FirstSyncGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.account, widget.account)) {
      _stop();
      _synced = false;
      _failed = false;
      _watch();
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _watch() {
    final account = widget.account;
    _rooms = account.data.rooms.watchRooms().listen(
      (_) => _done(),
      // Błąd bazy pokazuje sama lista pokoi.
      onError: (Object _) => _done(),
    );
    _status = account.realtime.statusChanges.listen((status) {
      if (status == RealtimeStatus.waiting) _fail();
    }, onError: (Object _) {});
    _restartTimer();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer(widget.timeout, _fail);
  }

  void _stop() {
    unawaited(_rooms?.cancel());
    unawaited(_status?.cancel());
    _timer?.cancel();
    _rooms = null;
    _status = null;
  }

  void _done() {
    if (_synced || !mounted) return;
    _stop();
    setState(() {
      _synced = true;
      _failed = false;
    });
  }

  void _fail() {
    if (_synced || _failed || _retrying || !mounted) return;
    _timer?.cancel();
    setState(() => _failed = true);
  }

  Future<void> _retry() async {
    final account = widget.account;
    setState(() {
      _failed = false;
      _retrying = true;
    });
    account.realtime.reconnectNow();
    try {
      await account.data.stop();
      await account.data.start();
    } on RcUnauthorizedException {
      // Odrzucony token obsługuje sesja (powrót do logowania).
    } on RcException {
      // Synchronizacja ponawia sama; błąd pokaże stan połączenia albo licznik czasu.
    }
    if (!mounted) return;
    _retrying = false;
    if (!_synced) _restartTimer();
  }

  @override
  Widget build(BuildContext context) {
    if (_synced || !_failed) return widget.child;
    return FirstSyncFailed(
      server: widget.account.session.baseUrl,
      onRetry: _retry,
      onLogout: () => context.read<SessionCubit>().logOut(),
    );
  }
}

/// Błąd pierwszej synchronizacji (osobno, do testów i goldenów).
class FirstSyncFailed extends StatelessWidget {
  const FirstSyncFailed({
    required this.server,
    required this.onRetry,
    required this.onLogout,
    super.key,
  });

  final Uri server;
  final VoidCallback onRetry;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return ColoredBox(
      color: c.surfaceRoom,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(m.spacing(24)),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: m.modalWidth),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      RcIcons.warning,
                      size: m.iconSize * 2,
                      color: c.fontSecondaryInfo,
                    ),
                  ),
                  SizedBox(height: m.spacing(16)),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.firstSyncFailedTitle,
                      textAlign: TextAlign.center,
                      style: t.h4.copyWith(color: c.fontTitlesLabels),
                    ),
                  ),
                  SizedBox(height: m.spacing(8)),
                  Text(
                    l10n.firstSyncFailedBody(serverLabelInline(server)),
                    textAlign: TextAlign.center,
                    style: t.p2.copyWith(color: c.fontDefault),
                  ),
                  SizedBox(height: m.spacing(24)),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: m.modalButtonGap,
                    runSpacing: m.modalButtonGap,
                    children: [
                      RcButton(
                        autofocus: true,
                        onPressed: onRetry,
                        child: Text(l10n.retry),
                      ),
                      RcButton(
                        variant: RcButtonVariant.secondary,
                        onPressed: onLogout,
                        child: Text(l10n.logout),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
