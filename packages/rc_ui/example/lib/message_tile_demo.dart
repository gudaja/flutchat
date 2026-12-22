// Strona przeglądarki: kafelki wiadomości, separatory i pasek akcji.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pokaz komponentów WYG-13.
class MessageTileDemo extends StatefulWidget {
  const MessageTileDemo({super.key});

  @override
  State<MessageTileDemo> createState() => _MessageTileDemoState();
}

class _MessageTileDemoState extends State<MessageTileDemo> {
  String _last = '—';
  int? _menuFor;

  static const _menu = [
    RcMenuSection<String>(
      items: [
        RcMenuItem(value: 'edit', label: 'Edytuj', icon: RcIcons.edit),
        RcMenuItem(value: 'pin', label: 'Przypnij', icon: RcIcons.pin),
        RcMenuItem(
          value: 'delete',
          label: 'Usuń',
          icon: RcIcons.trash,
          danger: true,
        ),
      ],
    ),
  ];

  static const _options = RcMessageBodyOptions(
    labels: RcMessageBodyLabels(
      copyCode: 'Kopiuj kod',
      spoiler: 'Spoiler, naciśnij, żeby odsłonić',
    ),
  );

  void _log(String action) => setState(() => _last = action);

  List<RcMessageAction> get _actions => [
    RcMessageAction(
      icon: RcIcons.emojiPlus,
      label: 'Dodaj reakcję',
      onPressed: () => _log('reakcja'),
    ),
    RcMessageAction(
      icon: RcIcons.quote,
      label: 'Cytuj',
      onPressed: () => _log('cytat'),
    ),
    RcMessageAction(
      icon: RcIcons.thread,
      label: 'Odpowiedz w wątku',
      onPressed: () => _log('wątek'),
    ),
  ];

  RcMessageMenuCallback _onMenu(int id) =>
      (Rect anchor, PointerDeviceKind? kind) async {
        setState(() => _menuFor = id);
        final value = await showRcMenu<String>(
          context: context,
          sections: _menu,
          semanticLabel: 'Akcje wiadomości',
          anchorRect: anchor,
          pointerKind: kind,
        );
        if (!mounted) return;
        setState(() {
          _menuFor = null;
          if (value != null) _last = 'menu: $value';
        });
      };

  Widget _tile(
    int id, {
    required String text,
    bool sequential = false,
    String? editedLabel,
    String? pinnedLabel,
    bool highlighted = false,
    bool editing = false,
    bool pending = false,
    RcMessageFailure? failure,
  }) => RcMessageTile(
    sequential: sequential,
    avatar: sequential
        ? null
        : RcAvatar(name: 'Alice', size: RcMetrics.of(context).messageAvatar),
    name: sequential ? null : 'Alice',
    username: sequential ? null : 'alice',
    roles: sequential ? const [] : const ['Owner'],
    time: '9:39 PM',
    timeTooltip: '22 grudnia 2026 21:39',
    editedLabel: editedLabel,
    pinnedLabel: pinnedLabel,
    highlighted: highlighted,
    editing: editing,
    pending: pending,
    failure: failure,
    semanticLabel: 'Alice, 9:39 PM. $text',
    body: RcMessageBody(
      blocks: [
        MdParagraph([MdText(text)]),
      ],
      options: _options,
    ),
    actions: _actions,
    menuLabel: 'Więcej',
    onMenu: _onMenu(id),
    menuOpen: _menuFor == id,
  );

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final m = RcMetrics.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Ostatnia akcja: $_last',
          style: t.p2.copyWith(color: c.fontSecondaryInfo),
        ),
        SizedBox(height: m.spacing(12)),
        // Pasek akcji nad pierwszym kafelkiem potrzebuje miejsca.
        SizedBox(height: m.spacing(24)),
        const RcDayDivider(label: '22 grudnia 2026'),
        _tile(1, text: 'Cześć Bob! Najedź albo przejdź Tab-em po kafelkach.'),
        _tile(2, text: 'Wiadomość sekwencyjna.', sequential: true),
        _tile(
          3,
          text: 'Poprawiona i przypięta.',
          sequential: true,
          editedLabel: 'edytowano',
          pinnedLabel: 'Przypięta',
        ),
        const RcUnreadDivider(label: 'Nieprzeczytane wiadomości'),
        _tile(4, text: 'Podświetlona wzmianka.', highlighted: true),
        _tile(5, text: 'W trakcie edycji.', sequential: true, editing: true),
        _tile(6, text: 'Czeka na wysłanie.', sequential: true, pending: true),
        _tile(
          7,
          text: 'Nie udało się wysłać.',
          sequential: true,
          failure: RcMessageFailure(
            label: 'Nie wysłano',
            retryLabel: 'Ponów',
            onRetry: () => _log('ponów'),
            deleteLabel: 'Usuń',
            onDelete: () => _log('usuń'),
          ),
        ),
        RcSystemMessageTile(
          text: 'alice dołącza do kanału',
          avatar: RcAvatar(name: 'Alice', size: m.systemMessageAvatar),
          time: '9:40 PM',
        ),
      ],
    );
  }
}
