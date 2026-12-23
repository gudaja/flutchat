import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/text/message_texts.dart';
import 'package:flutchat/src/room/text/system_messages.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Cytowane wiadomości nad polem (`ComposerState.quotes`): autor i początek treści, przycisk
/// usunięcia cytatu. Wiadomość szuka [findMessage] po id z linku.
class ComposerQuotes extends StatefulWidget {
  const ComposerQuotes({
    required this.quotes,
    required this.findMessage,
    required this.onRemove,
    required this.useRealName,
    super.key,
  });

  /// Linki do cytowanych wiadomości (`?msg=<id>`).
  final List<String> quotes;
  final Future<Message?> Function(String messageId) findMessage;
  final ValueChanged<String> onRemove;
  final bool useRealName;

  @override
  State<ComposerQuotes> createState() => _ComposerQuotesState();
}

class _ComposerQuotesState extends State<ComposerQuotes> {
  final _messages = <String, Future<Message?>>{};

  Future<Message?> _message(String link) => _messages[link] ??= () async {
    final id = Uri.tryParse(link)?.queryParameters['msg'];
    if (id == null) return null;
    try {
      return await widget.findMessage(id);
    } on RcException {
      return null;
    }
  }();

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: m.spacing(4)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: m.spacing(4),
        children: [
          for (final link in widget.quotes)
            FutureBuilder<Message?>(
              key: ValueKey(link),
              future: _message(link),
              builder: (context, snapshot) => _Quote(
                message: snapshot.data,
                loading: snapshot.connectionState != ConnectionState.done,
                useRealName: widget.useRealName,
                onRemove: () => widget.onRemove(link),
              ),
            ),
        ],
      ),
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote({
    required this.message,
    required this.loading,
    required this.useRealName,
    required this.onRemove,
  });

  final Message? message;
  final bool loading;
  final bool useRealName;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final message = this.message;
    final author = message == null
        ? null
        : authorName(message, useRealName: useRealName);
    final text = message == null
        ? (loading ? '' : l10n.composerQuoteUnavailable)
        : messagePlainText(l10n, message);
    return Semantics(
      container: true,
      label: [l10n.a11yQuote, ?author, text].join(', '),
      child: RcQuote(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
          child: Row(
            spacing: m.spacing(8),
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (author != null)
                        Text(
                          author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.p2b.copyWith(color: c.fontTitlesLabels),
                        ),
                      Text.rich(
                        rcTextWithEmoji(
                          text,
                          t.p2.copyWith(color: c.fontDefault),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              RcIconButton(
                icon: RcIcons.cross,
                semanticLabel: l10n.composerRemoveQuote,
                onPressed: onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
