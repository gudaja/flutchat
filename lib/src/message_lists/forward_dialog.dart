import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutchat/src/room_create/user_picker_cubit.dart';
import 'package:flutchat/src/room_create/user_picker_field.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Okno „Przekaż wiadomość” (`ForwardMessageModal` w oryginale): adresaci to pokoje z mojej
/// listy i osoby; każdy dostaje wiadomość z samym cytatem [permalink].
Future<void> showForwardDialog(
  BuildContext context, {
  required Account account,
  required String permalink,
}) async {
  final rooms = await account.data.rooms.watchRooms().first;
  final settings = await account.data.watchSettings().first;
  if (!context.mounted) return;
  final sent = await showRcModal<bool>(
    context: context,
    builder: (_) => ForwardForm(
      account: account,
      permalink: permalink,
      rooms: rooms,
      useRealName: settings.useRealName,
    ),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(context.l10n.forwardSent)));
  }
}

/// Treść okna przekazania; zamyka się z `true` po wysłaniu do wszystkich.
class ForwardForm extends StatefulWidget {
  const ForwardForm({
    required this.account,
    required this.permalink,
    required this.rooms,
    required this.useRealName,
    super.key,
  });

  final Account account;
  final String permalink;
  final List<RoomEntry> rooms;
  final bool useRealName;

  @override
  State<ForwardForm> createState() => _ForwardFormState();
}

class _ForwardFormState extends State<ForwardForm> {
  late final _picker = UserPickerCubit(
    rest: widget.account.api,
    myId: widget.account.session.userId,
    rooms: _rooms,
  );
  bool _busy = false;
  List<String> _failed = const [];

  @override
  void dispose() {
    unawaited(_picker.close());
    super.dispose();
  }

  /// Pokoje z mojej listy po nazwie; osoby dopisuje [UserPickerCubit] (bez tych, z którymi
  /// mam już rozmowę na liście). Bez pokoi z nieprzyjętym zaproszeniem (RL-15): do nich
  /// nic nie wysyłamy przed przyjęciem.
  List<Recipient> _rooms(String query) {
    final text = query.trim().toLowerCase();
    return [
      for (final entry in widget.rooms)
        if (!entry.subscription.isInvite)
          if (entry
                  .title(useRealName: widget.useRealName)
                  .toLowerCase()
                  .contains(text) ||
              entry.subscription.name.toLowerCase().contains(text))
            Recipient.room(entry, useRealName: widget.useRealName),
    ];
  }

  Future<void> _send() async {
    final to = _picker.state.selected;
    if (to.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _failed = const [];
    });
    final text = quoteText([widget.permalink], '');
    final failed = <Recipient>[];
    for (final recipient in to) {
      try {
        final rid =
            recipient.rid ??
            await widget.account.data.rooms.openDirectMessage([
              recipient.username!,
            ]);
        await widget.account.data.messages.send(rid, text);
      } on RcException catch (error) {
        debugPrint('Przekazanie wiadomości: ${error.runtimeType}');
        failed.add(recipient);
      }
    }
    if (!mounted) return;
    if (failed.isEmpty) {
      Navigator.of(context).pop(true);
      return;
    }
    _picker.setSelected(failed);
    setState(() {
      _busy = false;
      _failed = [for (final r in failed) r.label];
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return RcModal(
      title: l10n.forwardTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        BlocSelector<UserPickerCubit, UserPickerState, bool>(
          bloc: _picker,
          selector: (state) => state.selected.isEmpty,
          builder: (context, empty) => RcButton(
            onPressed: empty || _busy ? null : _send,
            child: Text(l10n.forwardSend),
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: m.spacing(16),
        children: [
          UserPickerField(
            cubit: _picker,
            media: widget.account.media,
            label: l10n.forwardTo,
            placeholder: l10n.forwardToHint,
            autofocus: true,
          ),
          if (_failed.isNotEmpty)
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                l10n.forwardFailed(_failed.join(', ')),
                style: t.p2.copyWith(color: c.fontDanger),
              ),
            ),
        ],
      ),
    );
  }
}
