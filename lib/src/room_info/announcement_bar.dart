import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Ogłoszenie pokoju nad osią (`RoomAnnouncement` oryginału): jedna linia na tle
/// informacyjnym; kliknięcie pokazuje całość w oknie.
class RoomAnnouncementBar extends StatelessWidget {
  const RoomAnnouncementBar({super.key});

  Future<void> _show(BuildContext context, String text) {
    final l10n = context.l10n;
    return showRcModal<void>(
      context: context,
      builder: (context) => RcModal(
        title: l10n.roomInfoAnnouncement,
        closeLabel: l10n.close,
        actions: [
          RcButton(
            size: RcButtonSize.medium,
            autofocus: true,
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.close),
          ),
        ],
        child: SelectableText(text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.select<RoomCubit, String?>(
      (cubit) => cubit.state.rules.entry?.room?.announcement?.trim(),
    );
    if (text == null || text.isEmpty) return const SizedBox.shrink();
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final line = text.replaceAll(RegExp(r'\s+'), ' ');
    // W ciemnych motywach niebieski tekst ginie na jasnym tle informacji.
    final color =
        contrastRatio(c.statusFontOnInfo, c.statusBackgroundInfo) <
            RcContrastKind.text.threshold
        ? c.fontPureBlack
        : c.statusFontOnInfo;
    return RcTapTarget(
      onTap: () => unawaited(_show(context, text)),
      semanticLabel: context.l10n.roomAnnouncementLabel(line),
      builder: (context, state) => Container(
        constraints: BoxConstraints(minHeight: m.contextPanelHeaderHeight),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(
          horizontal: m.roomHeaderPaddingH,
          vertical: m.spacing(8),
        ),
        decoration: BoxDecoration(
          color: c.statusBackgroundInfo,
          border: state.focused
              ? Border.all(color: c.strokeHighlight, width: m.borderDefault)
              : null,
        ),
        child: ExcludeSemantics(
          child: Text(
            line,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: t.p2m.copyWith(color: color),
          ),
        ),
      ),
    );
  }
}
