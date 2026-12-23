import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_catalog_cubit.dart';
import 'package:flutchat/src/room/content/code_highlight.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutchat/src/room/room_scope.dart';
import 'package:flutchat/src/room/text/message_texts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/rc_ui.dart';

/// Treść (wiadomości, cytatu, opisu pliku) z emoji konta, które zmieniają się na żywo,
/// i kolorowaniem kodu, gdy wczytają się gramatyki.
class ContentBody extends StatefulWidget {
  const ContentBody({required this.blocks, required this.env, super.key});

  final List<MdBlock> blocks;
  final ContentEnv env;

  @override
  State<ContentBody> createState() => _ContentBodyState();
}

class _ContentBodyState extends State<ContentBody> {
  RcMessageBodyOptions? _options;
  List<Object?> _optionsFrom = const [];

  /// Czy treść ma czas względny („za 2 minuty”); tylko taka odświeża się co minutę.
  late bool _relative = _hasRelativeTime(widget.blocks);

  @override
  void initState() {
    super.initState();
    _loadGrammars();
    widget.env.account.me.addListener(_meChanged);
  }

  @override
  void didUpdateWidget(ContentBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.blocks, widget.blocks)) {
      _relative = _hasRelativeTime(widget.blocks);
      _loadGrammars();
    }
    if (!identical(oldWidget.env.account.me, widget.env.account.me)) {
      oldWidget.env.account.me.removeListener(_meChanged);
      widget.env.account.me.addListener(_meChanged);
    }
  }

  @override
  void dispose() {
    widget.env.account.me.removeListener(_meChanged);
    super.dispose();
  }

  /// Nowa własna nazwa (NAP-15): wzmianki podświetlają się według niej.
  void _meChanged() {
    if (mounted) setState(() {});
  }

  /// Bez gramatyk kod zostaje zwykłym tekstem; kolejny blok kodu spróbuje je wczytać
  /// jeszcze raz.
  void _loadGrammars() {
    if (CodeHighlighting.isReady || !hasHighlightableCode(widget.blocks)) {
      return;
    }
    CodeHighlighting.load().then((_) {
      if (mounted) setState(() {});
    }, onError: (Object _) {});
  }

  /// Te same ustawienia, dopóki nie zmieni się nic, od czego zależą: treść nie musi się
  /// wtedy budować od nowa.
  RcMessageBodyOptions _optionsFor(EmojiCatalog catalog) {
    final l10n = context.l10n;
    final env = widget.env;
    final highlighting = CodeHighlighting.isReady;
    final now = _relative ? RoomScope.now(context) : null;
    // Własna nazwa na bieżąco (NAP-15): zmiana nazwy podświetla wzmianki bez ponownego startu.
    final myUsername = env.account.me.value.username;
    final inputs = [l10n, catalog, env, highlighting, now, myUsername];
    final cached = _options;
    if (cached != null && listEquals(inputs, _optionsFrom)) return cached;
    _optionsFrom = inputs;
    final session = env.session;
    final actions = env.actions;
    return _options = RcMessageBodyOptions(
      labels: RcMessageBodyLabels(
        copyCode: l10n.messageBodyCopyCode,
        spoiler: l10n.messageBodySpoiler,
      ),
      myUserId: session.userId,
      myUsername: myUsername,
      useRealName: env.useRealName,
      onLinkTap: (url, label) => env.openLink(url, label: label),
      onUserMentionTap: (mention) => actions.onUserMention(mention.username),
      onChannelMentionTap: (mention) =>
          actions.onRoomMention(mention.channel?.id ?? mention.name),
      emojiResolver: emojiResolverFor(catalog, env.media),
      formatTimestamp: (timestamp) => timestampText(l10n, timestamp, now: now),
      codeHighlighter: highlighting
          ? CodeHighlighting.highlight
          : rcPlainCodeHighlighter,
      highlight: env.highlight,
    );
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<EmojiCatalogCubit, EmojiCatalog>(
        bloc: widget.env.account.emoji,
        buildWhen: customEmojiChanged,
        builder: (context, catalog) =>
            RcMessageBody(blocks: widget.blocks, options: _optionsFor(catalog)),
      );
}

bool _hasRelativeTime(Iterable<MdNode> nodes) {
  final stack = [...nodes];
  while (stack.isNotEmpty) {
    final node = stack.removeLast();
    if (node is MdTimestamp && node.format == MdTimestampFormat.relative) {
      return true;
    }
    stack.addAll(node.childNodes);
  }
  return false;
}
