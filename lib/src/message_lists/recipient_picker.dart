import 'dart:async';

import 'package:flutchat/src/session/account.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Osoba albo pokój do wyboru (członkowie dyskusji, adresaci przekazania).
@immutable
final class Recipient {
  Recipient.user(UserRef user)
    : id = user.id,
      label = user.username ?? user.id,
      username = user.username,
      rid = null;

  Recipient.room(RoomEntry entry, {required bool useRealName})
    : id = entry.rid,
      label = entry.title(useRealName: useRealName),
      username = null,
      rid = entry.rid;

  final String id;
  final String label;

  /// Login osoby; null dla pokoju.
  final String? username;

  /// Pokój z mojej listy; null dla osoby.
  final String? rid;

  @override
  bool operator ==(Object other) => other is Recipient && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Osoby z `spotlight` pasujące do [query] (bez mnie).
Future<List<Recipient>> searchPeople(Account account, String query) async {
  final text = query.trim();
  if (text.isEmpty) return const [];
  final result = await account.api.spotlight(
    text.startsWith('@') ? text : '@$text',
  );
  return [
    for (final user in result.users)
      if (user.id != account.session.userId && user.username != null)
        Recipient.user(user),
  ];
}

/// Pole wyboru osób albo pokoi: podpowiedzi z [search] po [searchDelay] od ostatniej zmiany
/// tekstu i wybrane jako etykiety z usuwaniem.
class RecipientPicker extends StatefulWidget {
  const RecipientPicker({
    required this.label,
    required this.placeholder,
    required this.removeLabel,
    required this.search,
    required this.selected,
    required this.onChanged,
    this.autofocus = false,
    this.searchDelay = const Duration(milliseconds: 300),
    super.key,
  });

  final String label;
  final String placeholder;
  final String Function(String name) removeLabel;
  final Future<List<Recipient>> Function(String query) search;
  final List<Recipient> selected;
  final ValueChanged<List<Recipient>> onChanged;
  final bool autofocus;
  final Duration searchDelay;

  @override
  State<RecipientPicker> createState() => _RecipientPickerState();
}

class _RecipientPickerState extends State<RecipientPicker> {
  final _text = TextEditingController();
  final _field = FocusNode(debugLabel: 'Wybór adresatów');
  Timer? _debounce;
  int _generation = 0;
  List<Recipient> _suggestions = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _field.dispose();
    super.dispose();
  }

  void _onChanged(String query) {
    _debounce?.cancel();
    final generation = ++_generation;
    if (query.trim().isEmpty) {
      setState(() => _suggestions = const []);
      return;
    }
    _debounce = Timer(widget.searchDelay, () async {
      List<Recipient> found;
      try {
        found = await widget.search(query);
      } on RcException catch (error) {
        debugPrint('Podpowiedzi adresatów: ${error.runtimeType}');
        found = const [];
      }
      if (!mounted || generation != _generation) return;
      setState(
        () => _suggestions = [
          for (final r in found)
            if (!widget.selected.contains(r)) r,
        ],
      );
    });
  }

  void _add(Recipient recipient) {
    _generation++;
    _debounce?.cancel();
    _text.clear();
    setState(() => _suggestions = const []);
    widget.onChanged([...widget.selected, recipient]);
    _field.requestFocus();
  }

  void _remove(Recipient recipient) => widget.onChanged([
    for (final r in widget.selected)
      if (r != recipient) r,
  ]);

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: m.spacing(4),
      children: [
        RcTextField(
          controller: _text,
          focusNode: _field,
          label: widget.label,
          placeholder: widget.placeholder,
          autofocus: widget.autofocus,
          onChanged: _onChanged,
          onSubmitted: (_) {
            if (_suggestions.isNotEmpty) _add(_suggestions.first);
          },
        ),
        for (final suggestion in _suggestions.take(6))
          RcTapTarget(
            onTap: () => _add(suggestion),
            semanticLabel: suggestion.label,
            excludeVisualSemantics: true,
            builder: (context, state) => Container(
              color: state.hovered || state.focused || state.pressed
                  ? c.surfaceHover
                  : null,
              padding: EdgeInsets.symmetric(
                horizontal: m.spacing(8),
                vertical: m.spacing(4),
              ),
              child: Row(
                spacing: m.spacing(8),
                children: [
                  Icon(
                    suggestion.rid == null ? RcIcons.user : RcIcons.hash,
                    size: m.iconSizeSmall,
                    color: c.fontSecondaryInfo,
                  ),
                  Expanded(
                    child: Text(
                      suggestion.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.p2.copyWith(color: c.fontDefault),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (widget.selected.isNotEmpty)
          Wrap(
            spacing: m.spacing(8),
            runSpacing: m.spacing(4),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final recipient in widget.selected)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: RcTag(label: recipient.label)),
                    RcIconButton(
                      icon: RcIcons.crossSmall,
                      size: RcIconButtonSize.small,
                      semanticLabel: widget.removeLabel(recipient.label),
                      onPressed: () => _remove(recipient),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}
