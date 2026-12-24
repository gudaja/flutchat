import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Nazwa opuszczonego pokoju w listach i wynikach szukania: „general (opuszczony)”.
String leftRoomName(AppLocalizations l10n, String name) =>
    l10n.leftRoomSuffix(name);

/// Chwila opuszczenia pokoju w tekstach.
String leftRoomDate(AppLocalizations l10n, DateTime leftAt) =>
    DateFormat.yMMMd(l10n.localeName).add_Hm().format(leftAt);

/// Pytanie przed usunięciem historii opuszczonego pokoju; usuniętej nie da się odzyskać.
Future<bool> confirmDeleteLeftRoom(BuildContext context, String name) {
  final l10n = context.l10n;
  return confirmAction(
    context,
    title: l10n.leftRoomDeleteTitle,
    body: l10n.leftRoomDeleteBody(name),
    confirm: l10n.leftRoomDeleteConfirm,
  );
}

/// Pasek zamiast pola wiadomości w opuszczonym pokoju, jak pole z blokadą pisania: to kopia
/// historii na urządzeniu, z chwilą opuszczenia (już w czasie lokalnym).
class LeftRoomBar extends StatelessWidget {
  const LeftRoomBar({
    required this.leftAt,
    this.fromFile = false,
    this.onJoin,
    super.key,
  });

  final DateTime leftAt;

  /// Historia z pliku, w którym pokój był dołączony: [leftAt] to chwila zapisu pliku.
  final bool fromFile;

  /// „Dołącz” do kanału publicznego: bez tego opuszczonego kanału nie dałoby się otworzyć
  /// zwykłą drogą (katalog i linki prowadzą do tej kopii).
  final VoidCallback? onJoin;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        m.composerPaddingH,
        m.spacing(2),
        m.composerPaddingH,
        m.spacing(16),
      ),
      child: Container(
        constraints: BoxConstraints(minHeight: m.spacing(48)),
        padding: EdgeInsets.all(m.spacing(8)),
        decoration: BoxDecoration(
          color: c.surfaceTint,
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: Border.all(
            color: RcComponentColors.of(context).inputBorder,
            width: m.borderMedium,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: m.spacing(8),
          children: [
            Semantics(
              container: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: m.spacing(8),
                children: [
                  Icon(RcIcons.history, size: m.iconSize, color: c.fontHint),
                  Flexible(
                    child: Text(
                      (fromFile
                          ? l10n.leftRoomBannerFromFile
                          : l10n.leftRoomBanner)(leftRoomDate(l10n, leftAt)),
                      textAlign: TextAlign.center,
                      style: t.p2.copyWith(color: c.fontDefault),
                    ),
                  ),
                ],
              ),
            ),
            if (onJoin case final onJoin?)
              RcButton(
                size: RcButtonSize.small,
                onPressed: onJoin,
                child: Text(l10n.roomJoin),
              ),
          ],
        ),
      ),
    );
  }
}
