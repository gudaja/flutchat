import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pytanie przed wyjściem z pokoju. Przy włączonym zachowywaniu historii mówi, że historia
/// zostaje na urządzeniu, i pozwala od razu ją usunąć (ARC-09, domyślnie nie). Null:
/// rezygnacja; inaczej czy usunąć też historię z urządzenia.
Future<bool?> confirmLeave(
  BuildContext context, {
  required MessageArchive? archive,
  required String title,
  required String body,
  required String confirm,
}) async {
  final keeps =
      await archive?.watchEnabled().first.catchError((Object _) => false) ??
      false;
  if (!context.mounted) return null;
  if (!keeps) {
    final confirmed = await confirmAction(
      context,
      title: title,
      body: body,
      confirm: confirm,
    );
    return confirmed ? false : null;
  }
  final l10n = context.l10n;
  var forget = false;
  final confirmed = await showRcModal<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => RcModal(
        title: title,
        closeLabel: l10n.close,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.medium,
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          RcButton(
            variant: RcButtonVariant.danger,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirm),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: RcMetrics.of(context).spacing(16),
          children: [
            Text(body),
            Text(l10n.leftRoomKept),
            RcCheckbox(
              value: forget,
              onChanged: (value) => setState(() => forget = value ?? false),
              label: Text(l10n.leftRoomForget),
            ),
          ],
        ),
      ),
    ),
  );
  return confirmed ?? false ? forget : null;
}
