// Strona przeglądarki: kompozytor i wiersz „pisze…”.
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

String _counter(int length, int max) => '$length / $max';

const _labels = RcComposerLabels(
  send: 'Send',
  cancelEditing: 'Cancel',
  editing: 'Editing message',
  editingHint: 'esc to cancel · enter to save',
  toolbar: 'Formatting',
  moreFormatting: 'More formatting',
  bold: 'Bold',
  italic: 'Italic',
  strike: 'Strikethrough',
  inlineCode: 'Inline code',
  codeBlock: 'Multi-line code',
  bulletedList: 'Bulleted list',
  numberedList: 'Numbered list',
  link: 'Link',
  counter: _counter,
);

/// Pokaz RcComposer: wysyłanie, edycja ostatniej (strzałka w górę), limit
/// 40 znaków i blokada.
class ComposerDemo extends StatefulWidget {
  const ComposerDemo({super.key});

  @override
  State<ComposerDemo> createState() => _ComposerDemoState();
}

class _ComposerDemoState extends State<ComposerDemo> {
  static const _maxLength = 40;

  final _controller = TextEditingController();
  final _focusNode = FocusNode(debugLabel: 'ComposerDemo');
  final _sent = <String>[];
  int? _editing;
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  bool get _canSend {
    final text = _controller.text.trim();
    return text.isNotEmpty && text.length <= _maxLength;
  }

  void _send() => setState(() {
    final text = _controller.text.trim();
    if (_editing case final i?) {
      _sent[i] = text;
    } else {
      _sent.add(text);
    }
    _editing = null;
    _controller.clear();
  });

  void _editLast() {
    if (_sent.isEmpty) return;
    setState(() => _editing = _sent.length - 1);
    _controller.text = _sent.last;
  }

  void _cancel() {
    setState(() => _editing = null);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: m.modalWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: m.spacing(8),
        children: [
          for (final text in _sent)
            Text(text, style: t.p2.copyWith(color: c.fontDefault)),
          RcComposer(
            controller: _controller,
            focusNode: _focusNode,
            labels: _labels,
            placeholder: 'Message #general',
            onSend: _canSend ? _send : null,
            editing: _editing != null,
            onCancelEditing: _cancel,
            onEditLast: _editLast,
            maxLength: _maxLength,
            blockedReason: _blocked ? 'This room is read only' : null,
            leadingActions: [
              RcIconButton(
                icon: RcIcons.emoji,
                semanticLabel: 'Emoji',
                onPressed: () {},
              ),
            ],
            trailingActions: [
              RcIconButton(
                icon: RcIcons.clip,
                semanticLabel: 'Attach',
                onPressed: () {},
              ),
            ],
          ),
          RcTypingIndicator(
            text: _controller.text.isEmpty ? null : 'anna is typing…',
          ),
          Row(
            spacing: m.spacing(8),
            children: [
              RcToggle(
                value: _blocked,
                onChanged: (v) => setState(() => _blocked = v),
                semanticLabel: 'Blocked',
              ),
              Text('Blocked', style: t.p2.copyWith(color: c.fontDefault)),
            ],
          ),
        ],
      ),
    );
  }
}
