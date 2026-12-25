import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pasek „łączenie…” albo „brak połączenia”; przy działającym połączeniu nic nie zajmuje.
class ConnectionBar extends StatelessWidget {
  const ConnectionBar({required this.status, this.offlineText, super.key});

  final RealtimeStatus status;

  /// Tekst braku połączenia; domyślnie ten z pokoju, z obietnicą wysłania wiadomości.
  final String? offlineText;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = switch (status) {
      RealtimeStatus.connecting => l10n.roomConnecting,
      RealtimeStatus.waiting => offlineText ?? l10n.roomOffline,
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final color = c.statusFontOnWarning2;
    return Semantics(
      container: true,
      liveRegion: true,
      child: ColoredBox(
        color: c.statusBackgroundWarning2,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: m.roomHeaderPaddingH,
            vertical: m.spacing(4),
          ),
          child: Row(
            children: [
              Icon(
                status == RealtimeStatus.waiting
                    ? RcIcons.signal
                    : RcIcons.loading,
                size: m.iconSizeSmall,
                color: color,
              ),
              SizedBox(width: m.spacing(8)),
              Expanded(
                child: Text(
                  text,
                  style: RcTypography.of(context).c1.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [ConnectionBar] nad listą pokoi. Pokazuje się dopiero po [delay] bez połączenia, żeby
/// zwykły start i krótkie wznowienie nie przesuwały listy; znika od razu.
class RoomListConnectionBar extends StatefulWidget {
  const RoomListConnectionBar({
    required this.realtime,
    this.delay = const Duration(seconds: 1),
    super.key,
  });

  final RcRealtime realtime;
  final Duration delay;

  @override
  State<RoomListConnectionBar> createState() => _RoomListConnectionBarState();
}

class _RoomListConnectionBarState extends State<RoomListConnectionBar> {
  StreamSubscription<RealtimeStatus>? _subscription;
  Timer? _timer;
  RealtimeStatus _status = RealtimeStatus.stopped;
  bool _shown = false;

  static bool _missing(RealtimeStatus status) =>
      status == RealtimeStatus.connecting || status == RealtimeStatus.waiting;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(RoomListConnectionBar old) {
    super.didUpdateWidget(old);
    if (identical(old.realtime, widget.realtime)) return;
    _stop();
    _status = RealtimeStatus.stopped;
    _shown = false;
    _listen();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _listen() =>
      _subscription = widget.realtime.statusChanges.listen(_onStatus);

  void _stop() {
    unawaited(_subscription?.cancel());
    _timer?.cancel();
    _timer = null;
  }

  void _onStatus(RealtimeStatus status) {
    final wasShown = _shown;
    _status = status;
    if (!_missing(status)) {
      _timer?.cancel();
      _timer = null;
      _shown = false;
    } else if (!_shown) {
      _timer ??= Timer(widget.delay, () {
        _timer = null;
        setState(() => _shown = true);
      });
    }
    if (wasShown) setState(() {});
  }

  @override
  Widget build(BuildContext context) => _shown
      ? ConnectionBar(
          status: _status,
          offlineText: context.l10n.roomListOffline,
        )
      : const SizedBox.shrink();
}
