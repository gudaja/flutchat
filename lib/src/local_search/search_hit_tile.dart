import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/text/texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Znaki przed pierwszym trafieniem, gdy treść jest długa.
const _snippetLead = 60;

/// Fragment [text] wokół pierwszego z [ranges]: długi początek zastępuje „…”. Zakresy są
/// przesunięte do fragmentu, a znaki nowej linii zamienione na spacje (długość bez zmian).
({String text, List<(int, int)> ranges}) searchSnippet(
  String text,
  List<(int, int)> ranges,
) {
  final flat = text.replaceAll('\n', ' ');
  final first = ranges.isEmpty
      ? 0
      : ranges.map((r) => r.$1).reduce((a, b) => a < b ? a : b);
  if (first <= _snippetLead) return (text: flat, ranges: ranges);
  var cut = first - _snippetLead;
  final space = flat.indexOf(' ', cut);
  if (space >= 0 && space < first) cut = space + 1;
  // Nie rozcinamy pary zastępczej (emoji).
  if (cut > 0 &&
      flat.codeUnitAt(cut - 1) >= 0xD800 &&
      flat.codeUnitAt(cut - 1) <= 0xDBFF) {
    cut--;
  }
  return (
    text: '…${flat.substring(cut)}',
    ranges: [
      for (final (start, end) in ranges)
        if (end > cut) (start < cut ? 1 : start - cut + 1, end - cut + 1),
    ],
  );
}

/// [text] z wyróżnionymi zakresami [ranges] (jak trafienia w panelu szukania oryginału).
TextSpan highlightedText(
  BuildContext context,
  String text,
  List<(int, int)> ranges,
  TextStyle style,
) {
  if (ranges.isEmpty) return TextSpan(text: text, style: style);
  final c = RcColors.of(context);
  // Tło ostrzeżenia jest jasne we wszystkich motywach, więc tekst zawsze ciemny.
  final marked = style.copyWith(
    backgroundColor: c.statusBackgroundWarning,
    color: c.fontPureBlack,
  );
  final sorted = [...ranges]..sort((a, b) => a.$1.compareTo(b.$1));
  final spans = <TextSpan>[];
  var at = 0;
  for (final (start, end) in sorted) {
    final from = start.clamp(at, text.length);
    final to = end.clamp(from, text.length);
    if (from > at) spans.add(TextSpan(text: text.substring(at, from)));
    if (to > from) {
      spans.add(TextSpan(text: text.substring(from, to), style: marked));
    }
    at = to;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return TextSpan(style: style, children: spans);
}

List<(int, int)> _ranges(
  List<SearchHighlight> highlights,
  SearchField field, [
  int index = 0,
]) => [
  for (final h in highlights)
    if (h.field == field && h.index == index) (h.start, h.end),
];

/// Data i godzina wyniku, np. „12 marca 2026, 14:05”.
String searchHitDate(
  AppLocalizations l10n,
  DateTime ts, {
  MessageDateFormats formats = const MessageDateFormats(),
  LocalTime toLocal = deviceLocalTime,
}) =>
    '${messageDateText(l10n, CalendarDay.of(toLocal(ts)), formats: formats)}, '
    '${messageTimeText(l10n, ts, formats: formats, toLocal: toLocal)}';

/// Wynik szukania: awatar, autor, pokój ([roomName], gdy szukanie obejmuje kilka pokoi), data
/// i fragment treści z wyróżnionymi trafieniami, a pod nim pasujące pliki i załączniki.
/// Wiadomość, której serwer już nie ma, ma znak archiwum. Kliknięcie i Enter: [onOpen].
class SearchHitTile extends StatelessWidget {
  const SearchHitTile({
    required this.message,
    required this.highlights,
    required this.media,
    required this.roomName,
    required this.onOpen,
    this.roomIcon,
    this.showRoom = true,
    this.useRealName = false,
    this.formats = const MessageDateFormats(),
    this.toLocal = deviceLocalTime,
    this.leftAt,
    super.key,
  });

  final Message message;

  /// Chwila opuszczenia pokoju wiadomości (ARC-09): zachowana wtedy nie jest „usunięta przez
  /// serwer po terminie”.
  final DateTime? leftAt;
  final List<SearchHighlight> highlights;
  final AccountMedia media;

  /// Nazwa pokoju wiadomości (także w etykiecie czytnika ekranu).
  final String roomName;
  final IconData? roomIcon;

  /// Pokazuje pokój w nagłówku (szukanie we wszystkich pokojach).
  final bool showRoom;
  final VoidCallback onOpen;
  final bool useRealName;
  final MessageDateFormats formats;
  final LocalTime toLocal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final author = message.author;
    final realName = useRealName && (author.name ?? '').isNotEmpty;
    final name = authorName(message, useRealName: useRealName);
    // Trafienie w autorze wyróżniamy, gdy nazwa na ekranie to pole, w którym je znaleziono.
    final nameRanges = message.alias == null
        ? _ranges(highlights, SearchField.author, realName ? 1 : 0)
        : const <(int, int)>[];
    final date = searchHitDate(
      l10n,
      message.ts,
      formats: formats,
      toLocal: toLocal,
    );
    final snippet = searchSnippet(
      message.text,
      _ranges(highlights, SearchField.text),
    );
    final secondary = t.c1.copyWith(color: c.fontSecondaryInfo);
    final archived = archivedByServer(message, leftAt: leftAt);
    final extras = _extras();
    final username = author.username;
    return RcTapTarget(
      onTap: onOpen,
      semanticLabel: [
        l10n.localSearchHitLabel(
          name,
          roomName,
          date,
          [
            message.text.replaceAll('\n', ' '),
            for (final (text, _) in extras) text,
          ].where((s) => s.trim().isNotEmpty).join(', '),
        ),
        if (archived) l10n.messageTileArchived,
      ].join('. '),
      excludeVisualSemantics: true,
      builder: (context, state) => Container(
        padding: m.messagePadding,
        decoration: BoxDecoration(
          color: state.hovered || state.pressed ? c.surfaceHover : null,
          border: state.focused
              ? Border.all(color: c.strokeHighlight, width: m.focusRingWidth)
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RcAvatar(
              name: username ?? name,
              size: m.messageAvatar,
              image: username == null
                  ? null
                  : media.userAvatar(
                      username,
                      size: m.messageAvatar,
                      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                    ),
            ),
            SizedBox(width: m.messageAvatarGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: m.spacing(2),
                children: [
                  Wrap(
                    spacing: m.spacing(8),
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text.rich(
                        highlightedText(
                          context,
                          name,
                          nameRanges,
                          t.p2b.copyWith(color: c.fontTitlesLabels),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (showRoom)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: m.spacing(2),
                          children: [
                            if (roomIcon case final icon?)
                              Icon(
                                icon,
                                size: m.iconSizeSmall,
                                color: c.fontSecondaryInfo,
                              ),
                            Flexible(
                              child: Text(
                                roomName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: secondary,
                              ),
                            ),
                          ],
                        ),
                      Text(date, style: secondary),
                      if (archived)
                        RcTooltip(
                          message: l10n.messageTileArchived,
                          child: Icon(
                            RcIcons.archive,
                            size: m.iconSizeSmall,
                            color: c.fontSecondaryInfo,
                          ),
                        ),
                    ],
                  ),
                  if (snippet.text.trim().isNotEmpty)
                    Text.rich(
                      highlightedText(
                        context,
                        snippet.text,
                        snippet.ranges,
                        t.p2.copyWith(color: c.fontDefault),
                      ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  for (final (text, ranges) in extras)
                    Row(
                      spacing: m.spacing(4),
                      children: [
                        Icon(
                          RcIcons.attachmentFile,
                          size: m.iconSizeSmall,
                          color: c.fontSecondaryInfo,
                        ),
                        Expanded(
                          child: Text.rich(
                            highlightedText(context, text, ranges, secondary),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Pliki i załączniki z trafieniem; bez treści i trafień pierwszy plik albo załącznik,
  /// żeby wynik nie był pusty.
  List<(String, List<(int, int)>)> _extras() {
    final found = <(String, List<(int, int)>)>[];
    for (final (i, file) in message.files.indexed) {
      final ranges = _ranges(highlights, SearchField.fileName, i);
      if (ranges.isNotEmpty) found.add((file.name, ranges));
    }
    for (final (i, attachment) in message.attachments.indexed) {
      for (final (field, text) in [
        (SearchField.attachmentTitle, attachment.title),
        (SearchField.attachmentDescription, attachment.description),
      ]) {
        final ranges = _ranges(highlights, field, i);
        if (text != null && ranges.isNotEmpty) found.add((text, ranges));
      }
    }
    if (found.isNotEmpty || message.text.trim().isNotEmpty) return found;
    final first =
        message.files.firstOrNull?.name ??
        message.attachments.map((a) => a.title).nonNulls.firstOrNull;
    return [if (first != null) (first, const [])];
  }
}
