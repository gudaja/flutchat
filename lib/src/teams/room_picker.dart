import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pole wyboru pokoi albo zespołów z podpowiedziami serwera (`AutoComplete` oryginału):
/// [search] po [delay] od ostatniej zmiany tekstu, spóźnione odpowiedzi są odrzucane.
/// Wybrane pozycje są pod polem jako znaczniki z usunięciem. Przy [single] wybór
/// zastępuje poprzedni.
class RoomPicker extends StatefulWidget {
  const RoomPicker({
    required this.label,
    required this.placeholder,
    required this.emptyText,
    required this.search,
    required this.selected,
    required this.onChanged,
    required this.media,
    this.single = false,
    this.autofocus = false,
    this.delay = const Duration(milliseconds: 300),
    super.key,
  });

  final String label;
  final String placeholder;

  /// Tekst, gdy serwer nic nie znalazł.
  final String emptyText;
  final Future<List<RoomSuggestion>> Function(String text) search;
  final List<RoomSuggestion> selected;
  final ValueChanged<List<RoomSuggestion>> onChanged;
  final AccountMedia media;
  final bool single;
  final bool autofocus;
  final Duration delay;

  @override
  State<RoomPicker> createState() => _RoomPickerState();
}

class _RoomPickerState extends State<RoomPicker> {
  final _text = TextEditingController();
  final _focus = FocusNode(debugLabel: 'Wybór pokoju');
  Timer? _debounce;
  int _generation = 0;
  bool _searching = false;
  List<RoomSuggestion>? _results;
  Failure? _failure;

  @override
  void initState() {
    super.initState();
    // Jak w oryginale lista podpowiedzi jest od razu, także bez tekstu.
    unawaited(_run(''));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onText(String text) {
    _generation++;
    _debounce?.cancel();
    _debounce = Timer(widget.delay, () => unawaited(_run(text)));
  }

  Future<void> _run(String text) async {
    final generation = ++_generation;
    setState(() {
      _searching = true;
      _failure = null;
    });
    try {
      final results = await widget.search(text.trim());
      if (!mounted || generation != _generation) return;
      setState(() {
        _searching = false;
        _results = results;
      });
    } on RcException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _searching = false;
        _failure = Failure.fromRc(error);
      });
    }
  }

  void _toggle(RoomSuggestion room) {
    final chosen = widget.selected.any((r) => r.id == room.id);
    if (chosen) {
      widget.onChanged([
        for (final r in widget.selected)
          if (r.id != room.id) r,
      ]);
    } else {
      widget.onChanged(widget.single ? [room] : [...widget.selected, room]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final results = _results;
    final chosen = {for (final r in widget.selected) r.id};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RcTextField(
          controller: _text,
          focusNode: _focus,
          autofocus: widget.autofocus,
          label: widget.label,
          semanticLabel: widget.label,
          placeholder: widget.placeholder,
          onChanged: _onText,
          trailing: _searching
              ? SizedBox.square(
                  dimension: m.iconSizeSmall,
                  child: RcLoadingIndicator(label: context.l10n.loading),
                )
              : null,
        ),
        if (_failure case final failure?)
          Padding(
            padding: EdgeInsets.only(top: m.fieldHintGap),
            child: Text(
              failureMessage(l10n, failure),
              style: t.c1.copyWith(color: c.fontDanger),
            ),
          )
        else if (results != null && results.isEmpty && !_searching)
          Padding(
            padding: EdgeInsets.only(top: m.fieldHintGap),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                widget.emptyText,
                style: t.c1.copyWith(color: c.fontSecondaryInfo),
              ),
            ),
          ),
        if (results != null)
          for (final room in results)
            _SuggestionRow(
              room: room,
              media: widget.media,
              selected: chosen.contains(room.id),
              onTap: () => _toggle(room),
            ),
        if (widget.selected.isNotEmpty) ...[
          SizedBox(height: m.spacing(8)),
          Wrap(
            spacing: m.spacing(4),
            runSpacing: m.spacing(4),
            children: [
              for (final room in widget.selected)
                RcTag(
                  label: '${room.title}  ✕',
                  semanticLabel: l10n.teamAddExistingUnselect(room.title),
                  onPressed: () => _toggle(room),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Ikona pokoju z podpowiedzi: zespół, grupa prywatna albo kanał.
IconData suggestionIcon(RoomSuggestion room) =>
    switch ((room.teamMain, room.type)) {
      (true, RoomType.privateGroup) => RcIcons.teamLock,
      (true, _) => RcIcons.team,
      (false, RoomType.privateGroup) => RcIcons.hashLock,
      _ => RcIcons.hash,
    };

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({
    required this.room,
    required this.media,
    required this.selected,
    required this.onTap,
  });

  final RoomSuggestion room;
  final AccountMedia media;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Semantics(
      selected: selected,
      child: RcTapTarget(
        onTap: onTap,
        semanticLabel: room.title,
        builder: (context, interaction) => ExcludeSemantics(
          child: Container(
            constraints: BoxConstraints(minHeight: m.memberRowHeight),
            color: selected
                ? c.surfaceSelected
                : interaction.hovered || interaction.focused
                ? c.surfaceHover
                : null,
            padding: EdgeInsets.symmetric(horizontal: m.spacing(8)),
            child: Row(
              children: [
                RcAvatar(
                  name: room.name,
                  size: m.memberAvatar,
                  kind: room.teamMain ? RcAvatarKind.group : RcAvatarKind.room,
                  image: room.avatarETag == null
                      ? null
                      : media.roomAvatar(
                          room.id,
                          size: m.memberAvatar,
                          devicePixelRatio: MediaQuery.devicePixelRatioOf(
                            context,
                          ),
                          etag: room.avatarETag,
                        ),
                ),
                SizedBox(width: m.spacing(8)),
                Icon(
                  suggestionIcon(room),
                  size: m.iconSizeSmall,
                  color: c.fontSecondaryInfo,
                ),
                SizedBox(width: m.spacing(4)),
                Expanded(
                  child: Text(
                    room.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.p2.copyWith(color: c.fontDefault),
                  ),
                ),
                if (selected)
                  Icon(RcIcons.check, size: m.iconSizeSmall, color: c.fontInfo),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
