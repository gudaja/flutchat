import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/text/room_texts.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Stopka pokoju: [RcComposer] spięty z [ComposerCubit] i wiersz „pisze…”.
///
/// Wymaga [ComposerCubit] i [RoomCubit] tego pokoju w kontekście. Tekst
/// trzyma kontroler pola; do cubitu idzie każda zmiana tekstu, a z cubitu do
/// pola tylko tekst inny niż w polu (szkic, wysłanie, edycja), więc kursor
/// zostaje na miejscu i nie ma pętli.
class ComposerBar extends StatefulWidget {
  const ComposerBar({super.key});

  @override
  State<ComposerBar> createState() => _ComposerBarState();
}

class _ComposerBarState extends State<ComposerBar> {
  late final ComposerCubit _composer = context.read<ComposerCubit>();
  late final TextEditingController _controller = TextEditingController(
    text: _composer.state.text,
  )..addListener(_onTextChanged);
  final _focusNode = FocusNode(debugLabel: 'ComposerBar');

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_controller.text != _composer.state.text) {
      _composer.setText(_controller.text);
    }
  }

  void _showText(String text) {
    if (text == _controller.text) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _submit() async {
    final editing = _composer.state.isEditing;
    final result = await _composer.submit();
    // Błąd edycji pokazuje ekran pokoju z RoomCubit.failures.
    if (result == ComposerResult.failed && !editing && mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(context.l10n.composerSendFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final paddingH = m.composerPaddingH;
    return Padding(
      padding: EdgeInsets.fromLTRB(paddingH, m.spacing(2), paddingH, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BlocConsumer<ComposerCubit, ComposerState>(
            listenWhen: (previous, current) => previous.text != current.text,
            // Stan bieżący, nie dostarczony: przy kilku zmianach naraz
            // starszy stan cofnąłby pole i cubit odbijałby je w nieskończoność.
            listener: (context, _) => _showText(_composer.state.text),
            builder: (context, state) => RcComposer(
              controller: _controller,
              focusNode: _focusNode,
              labels: _labels(l10n),
              placeholder: _placeholder(context),
              onSend: state.canSubmit ? _submit : null,
              editing: state.isEditing,
              onCancelEditing: _composer.cancelEditing,
              onEditLast: _composer.editLast,
              blockedReason: switch (state.block) {
                final block? => writeBlockText(l10n, block),
                null => null,
              },
              maxLength: state.maxLength,
            ),
          ),
          BlocSelector<RoomCubit, RoomState, List<String>>(
            selector: (state) => state.typing,
            builder: (context, names) =>
                RcTypingIndicator(text: typingText(l10n, names)),
          ),
        ],
      ),
    );
  }

  /// „Wiadomość do #kanał”, w rozmowie bezpośredniej „@osoba”, jak oryginał.
  String _placeholder(BuildContext context) {
    final room = context.select<RoomCubit, (RoomEntry?, bool)>(
      (cubit) => (cubit.state.entry, cubit.state.useRealName),
    );
    final (entry, useRealName) = room;
    final title = entry?.title(useRealName: useRealName) ?? '';
    final prefix = entry?.type == RoomType.direct ? '@' : '#';
    return context.l10n.composerPlaceholder('$prefix$title');
  }
}

RcComposerLabels _labels(AppLocalizations l10n) => RcComposerLabels(
  send: l10n.composerSend,
  cancelEditing: l10n.cancel,
  editing: l10n.composerEditing,
  editingHint: l10n.composerEditingHint,
  toolbar: l10n.composerToolbar,
  moreFormatting: l10n.composerMoreFormatting,
  bold: l10n.composerBold,
  italic: l10n.composerItalic,
  strike: l10n.composerStrike,
  inlineCode: l10n.composerInlineCode,
  codeBlock: l10n.composerCodeBlock,
  bulletedList: l10n.composerBulletedList,
  numberedList: l10n.composerNumberedList,
  link: l10n.composerLink,
  counter: (length, max) => l10n.composerCounter(length, max),
);
