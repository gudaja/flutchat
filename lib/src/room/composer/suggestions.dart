import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_name_table.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pozycja podpowiedzi nad polem wiadomości.
@immutable
sealed class Suggestion {
  const Suggestion();

  /// Tekst wstawiany w miejsce wpisanego początku (bez spacji za nim).
  String get insertText;
}

/// Osoba; [recent] gdy jest autorem wiadomości widocznych w pokoju.
final class UserSuggestion extends Suggestion {
  const UserSuggestion(this.user, {this.recent = false});

  final UserRef user;
  final bool recent;

  @override
  String get insertText => '@${user.username}';

  @override
  bool operator ==(Object other) =>
      other is UserSuggestion && other.user == user && other.recent == recent;

  @override
  int get hashCode => Object.hash(user, recent);
}

/// `@all` albo `@here`.
final class GroupMentionSuggestion extends Suggestion {
  const GroupMentionSuggestion(this.name);

  static const all = GroupMentionSuggestion('all');
  static const here = GroupMentionSuggestion('here');

  final String name;

  @override
  String get insertText => '@$name';

  @override
  bool operator ==(Object other) =>
      other is GroupMentionSuggestion && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

final class RoomSuggestion extends Suggestion {
  const RoomSuggestion(this.name, this.type);

  final String name;
  final RoomType type;

  @override
  String get insertText => '#$name';

  @override
  bool operator ==(Object other) =>
      other is RoomSuggestion && other.name == name && other.type == type;

  @override
  int get hashCode => Object.hash(name, type);
}

final class EmojiSuggestion extends Suggestion {
  const EmojiSuggestion(this.glyph);

  final EmojiGlyph glyph;

  @override
  String get insertText => glyph.shortcode;

  @override
  bool operator ==(Object other) =>
      other is EmojiSuggestion && other.glyph == glyph;

  @override
  int get hashCode => glyph.hashCode;
}

/// Komenda slash z przetłumaczonymi parametrami i opisem (lista komend nad polem).
final class CommandSuggestion extends Suggestion {
  const CommandSuggestion(this.command, {this.params, this.description});

  final SlashCommand command;
  final String? params;
  final String? description;

  @override
  String get insertText => '/${command.command}';

  @override
  bool operator ==(Object other) =>
      other is CommandSuggestion &&
      other.command == command &&
      other.params == params &&
      other.description == description;

  @override
  int get hashCode => Object.hash(command, params, description);
}

/// Lista podpowiedzi dla początku słowa przed kursorem: `@` osoby, `#` kanały, `:` emoji.
@immutable
final class SuggestionsState {
  const SuggestionsState({
    this.trigger,
    this.start = 0,
    this.query = '',
    this.items = const [],
    this.selected = 0,
  });

  static const closed = SuggestionsState();

  /// `@`, `#` albo `:`; null, gdy przed kursorem nie ma czego podpowiadać.
  final String? trigger;

  /// Położenie znaku [trigger] w tekście.
  final int start;

  /// Tekst za [trigger] do kursora.
  final String query;
  final List<Suggestion> items;
  final int selected;

  /// Lista jest widoczna i przejmuje strzałki, Enter, Tab i Esc.
  bool get isOpen => trigger != null && items.isNotEmpty;

  Suggestion? get current => isOpen ? items[selected] : null;

  SuggestionsState copyWith({List<Suggestion>? items, int? selected}) =>
      SuggestionsState(
        trigger: trigger,
        start: start,
        query: query,
        items: items ?? this.items,
        selected: selected ?? this.selected,
      );

  @override
  bool operator ==(Object other) =>
      other is SuggestionsState &&
      other.trigger == trigger &&
      other.start == start &&
      other.query == query &&
      listEquals(other.items, items) &&
      other.selected == selected;

  @override
  int get hashCode =>
      Object.hash(trigger, start, query, Object.hashAll(items), selected);
}

/// Podpowiedzi pola wiadomości: od razu z tego, co jest na urządzeniu (autorzy widocznych
/// wiadomości, moje pokoje, emoji), a po [debounce] od ostatniej litery także z serwera
/// (`spotlight`). Odpowiedź na starsze zapytanie jest odrzucana.
class SuggestionsCubit extends Cubit<SuggestionsState> {
  SuggestionsCubit({
    required this.spotlight,
    required this.recentAuthors,
    required this.myRooms,
    required this.emoji,
    required this.canMention,
    required this.me,
    this.emojiNames = _noNames,
    this.emojiNamesChanged,
    this.debounce = const Duration(milliseconds: 300),
  }) : super(SuggestionsState.closed) {
    emojiNamesChanged?.addListener(_emojiNamesLoaded);
  }

  /// Wyszukiwanie na serwerze; zapytanie z przedrostkiem `@` albo `#` jak w oryginale.
  final Future<({List<UserRef> users, List<Room> rooms})> Function(String query)
  spotlight;

  /// Autorzy wiadomości w pokoju, od najnowszej.
  final List<UserRef> Function() recentAuthors;
  final Future<List<RoomEntry>> Function() myRooms;
  final EmojiCatalog Function() emoji;

  /// Nazwy emoji do szukania po nazwie (`EmojiNames.searchTables`); po zmianie
  /// [emojiNamesChanged] otwarta lista emoji liczy się od nowa.
  final List<EmojiNameTable> Function() emojiNames;
  final Listenable? emojiNamesChanged;

  static List<EmojiNameTable> _noNames() => const [];

  /// Czy wolno wspomnieć `all` / `here` (uprawnienia `mention-all`, `mention-here`).
  final bool Function(String group) canMention;

  /// Mój login: siebie się nie podpowiada.
  final String? me;
  final Duration debounce;

  /// Najwięcej pozycji na liście.
  static const limit = 10;

  static final _token = RegExp(r'(?:^|\s)([@#:])([^\s@#:]*)$');

  Timer? _timer;
  int _request = 0;

  /// Położenie początku zamkniętego przez Esc; lista nie wraca, dopóki to ten sam początek.
  int? _dismissed;
  List<Suggestion> _remote = const [];

  /// Wywoływać przy każdej zmianie tekstu albo kursora.
  void update(TextEditingValue value) {
    final selection = value.selection;
    final match = selection.isValid && selection.isCollapsed
        ? _token.firstMatch(value.text.substring(0, selection.baseOffset))
        : null;
    final trigger = match?.group(1);
    final query = match?.group(2) ?? '';
    // Emoji jak w oryginale dopiero od dwóch znaków, żeby nie przeszkadzać przy „:)”.
    if (match == null || (trigger == ':' && query.length < 2)) {
      _dismissed = null;
      return _close();
    }
    final start = match.end - query.length - 1;
    if (_dismissed == start) return;
    _dismissed = null;
    if (trigger == state.trigger &&
        start == state.start &&
        query == state.query) {
      return;
    }
    if (trigger != state.trigger || start != state.start) _remote = const [];
    final next = SuggestionsState(trigger: trigger, start: start, query: query);
    emit(next.copyWith(items: _merge(next, _local(next))));
    _timer?.cancel();
    final request = ++_request;
    if (trigger == '#' && _rooms == null) unawaited(_loadRooms(request));
    if (trigger == ':' || query.isEmpty) return;
    _timer = Timer(debounce, () => _search(trigger!, query, request));
  }

  void _close() {
    _timer?.cancel();
    _request++;
    _remote = const [];
    if (state != SuggestionsState.closed) emit(SuggestionsState.closed);
  }

  List<RoomEntry>? _rooms;

  Future<void> _loadRooms(int request) async {
    try {
      _rooms ??= await myRooms();
    } on Object {
      return;
    }
    if (isClosed || request != _request) return;
    emit(state.copyWith(items: _merge(state, _local(state))));
  }

  void _emojiNamesLoaded() {
    if (isClosed || state.trigger != ':') return;
    emit(state.copyWith(items: _merge(state, _local(state))));
  }

  Future<void> _search(String trigger, String query, int request) async {
    try {
      final found = await spotlight('$trigger$query');
      if (isClosed || request != _request) return;
      _remote = trigger == '@'
          ? [for (final user in found.users) UserSuggestion(user)]
          : [
              for (final room in found.rooms)
                if (room.name case final name? when name.isNotEmpty)
                  RoomSuggestion(name, room.type),
            ];
      emit(state.copyWith(items: _merge(state, _local(state))));
    } on RcException {
      // Bez serwera zostają podpowiedzi z urządzenia.
    }
  }

  static bool _matches(String? text, String query) =>
      text != null && text.toLowerCase().contains(query.toLowerCase());

  List<Suggestion> _local(SuggestionsState at) {
    final q = at.query;
    switch (at.trigger) {
      case '@':
        return [
          for (final user in recentAuthors())
            if (_matches(user.username, q) || _matches(user.name, q))
              UserSuggestion(user, recent: true),
          for (final group in const [
            GroupMentionSuggestion.all,
            GroupMentionSuggestion.here,
          ])
            if (group.name.startsWith(q.toLowerCase()) &&
                canMention(group.name))
              group,
        ];
      case '#':
        return [
          for (final entry in _rooms ?? const <RoomEntry>[])
            if (entry.type != RoomType.direct &&
                _matches(entry.subscription.name, q))
              RoomSuggestion(entry.subscription.name, entry.type),
        ];
      case ':':
        return [
          for (final glyph in emoji().search(
            q,
            limit: limit,
            names: emojiNames(),
          ))
            EmojiSuggestion(glyph),
        ];
    }
    return const [];
  }

  /// Najpierw lokalne, potem z serwera; bez powtórzeń i bez siebie.
  List<Suggestion> _merge(SuggestionsState at, List<Suggestion> local) {
    final seen = <String>{};
    final items = <Suggestion>[];
    // Wyniki serwera z poprzedniej litery zostają, dopóki pasują: lista nie miga.
    final remote = _remote.where(
      (item) => switch (item) {
        UserSuggestion(:final user) =>
          _matches(user.username, at.query) || _matches(user.name, at.query),
        RoomSuggestion(:final name) => _matches(name, at.query),
        _ => true,
      },
    );
    for (final item in [...local, ...remote]) {
      if (item is UserSuggestion &&
          ((item.user.username ?? '').isEmpty || item.user.username == me)) {
        continue;
      }
      if (!seen.add(item.insertText)) continue;
      items.add(item);
      if (items.length == limit) break;
    }
    return items;
  }

  /// Strzałki: zaznaczenie o [delta], dookoła listy.
  void move(int delta) {
    if (!state.isOpen) return;
    final count = state.items.length;
    emit(state.copyWith(selected: (state.selected + delta) % count));
  }

  void select(int index) {
    if (state.isOpen && index >= 0 && index < state.items.length) {
      emit(state.copyWith(selected: index));
    }
  }

  /// Esc: zamyka listę dla tego słowa.
  void dismiss() {
    if (state.trigger == null) return;
    _dismissed = state.start;
    _close();
  }

  /// Tekst z zaznaczoną podpowiedzią w miejscu wpisanego początku i spacją za nią, kursor
  /// za spacją; null, gdy lista jest zamknięta.
  TextEditingValue? apply(TextEditingValue value, {int? index}) {
    final item = index == null
        ? state.current
        : state.isOpen
        ? state.items[index]
        : null;
    final end = value.selection.baseOffset;
    if (item == null || end < state.start || end > value.text.length) {
      return null;
    }
    final start = state.start;
    final inserted = '${item.insertText} ';
    _close();
    return TextEditingValue(
      text: value.text.replaceRange(start, end, inserted),
      selection: TextSelection.collapsed(offset: start + inserted.length),
    );
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    emojiNamesChanged?.removeListener(_emojiNamesLoaded);
    return super.close();
  }
}

/// Lista podpowiedzi nad polem (`ComposerPopup` oryginału): nagłówek rodzaju i wiersze 28
/// (dotyk 48), zaznaczony z ramką `strokeHighlight`. Wiersze nie biorą fokusu: zostaje
/// w polu, a wybiera się strzałkami, Enter albo Tab, myszą lub dotykiem.
class ComposerSuggestionsList extends StatefulWidget {
  const ComposerSuggestionsList({
    required this.state,
    required this.account,
    required this.onSelected,
    super.key,
  });

  final SuggestionsState state;
  final Account account;
  final ValueChanged<int> onSelected;

  @override
  State<ComposerSuggestionsList> createState() =>
      _ComposerSuggestionsListState();
}

class _ComposerSuggestionsListState extends State<ComposerSuggestionsList> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ComposerSuggestionsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.selected != widget.state.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  void _reveal() {
    if (!mounted || !_scroll.hasClients) return;
    final row = RcMetrics.of(context).menuItemHeight;
    final top = widget.state.selected * row;
    final position = _scroll.position;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (top + row > position.pixels + position.viewportDimension) {
      _scroll.jumpTo(top + row - position.viewportDimension);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final shadows = RcShadows.of(context);
    final state = widget.state;
    final title = switch (state.trigger) {
      '#' => l10n.composerSuggestionsRooms,
      ':' => l10n.composerSuggestionsEmoji,
      '/' => l10n.commandsTitle,
      _ => l10n.composerSuggestionsPeople,
    };
    final row = m.menuItemHeight;
    final border = Border.all(
      color: shadows.elevationBorder,
      width: m.borderDefault,
    );
    return Semantics(
      container: true,
      label: title,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceLight,
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: border,
          boxShadow: shadows.elevation2,
        ),
        child: Padding(
          padding: border.dimensions,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: c.surfaceTint,
                padding: EdgeInsets.symmetric(
                  horizontal: m.spacing(12),
                  vertical: m.spacing(8),
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: t.c2.copyWith(
                      color: c.fontSecondaryInfo,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                // Pięć wierszy jak w oryginale, reszta po przewinięciu.
                constraints: BoxConstraints(maxHeight: row * 5 + m.spacing(8)),
                child: ListView.builder(
                  controller: _scroll,
                  shrinkWrap: true,
                  padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
                  itemExtent: row,
                  itemCount: state.items.length,
                  itemBuilder: (context, index) => _Row(
                    item: state.items[index],
                    account: widget.account,
                    selected: index == state.selected,
                    onTap: () => widget.onSelected(index),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({
    required this.item,
    required this.account,
    required this.selected,
    required this.onTap,
  });

  final Suggestion item;
  final Account account;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final item = widget.item;
    final icon = m.roomAvatarCondensed;
    final (
      Widget leading,
      String label,
      String? detail,
      String? hint,
    ) = switch (item) {
      UserSuggestion(:final user, :final recent) => (
        RcAvatar(
          name: user.username!,
          size: icon,
          image: widget.account.media.userAvatar(
            user.username!,
            size: icon,
            devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          ),
        ),
        user.username!,
        user.name,
        recent ? l10n.composerSuggestionRecent : null,
      ),
      GroupMentionSuggestion(:final name) => (
        Icon(RcIcons.team, size: icon, color: c.fontSecondaryInfo),
        name,
        null,
        name == 'all' ? l10n.composerMentionAll : l10n.composerMentionHere,
      ),
      RoomSuggestion(:final name, :final type) => (
        Icon(
          type == RoomType.privateGroup ? RcIcons.hashtagLock : RcIcons.hash,
          size: icon,
          color: c.fontSecondaryInfo,
        ),
        name,
        null,
        null,
      ),
      EmojiSuggestion(:final glyph) => (
        RcEmojiGlyph(
          shortCode: glyph.code,
          size: icon,
          resolver: RcEmojiResolver(
            (_) => switch (glyph) {
              UnicodeEmojiGlyph(:final char) => RcUnicodeEmoji(char),
              CustomEmojiGlyph(:final emoji) => RcImageEmoji(
                widget.account.media.customEmoji(emoji),
              ),
            },
          ),
        ),
        glyph.shortcode,
        null,
        null,
      ),
      CommandSuggestion(:final command, :final params, :final description) => (
        const SizedBox.shrink(),
        '/${command.command}',
        params,
        description,
      ),
    };
    return Semantics(
      button: true,
      selected: widget.selected,
      label: [label, ?detail, ?hint].join(', '),
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: ExcludeSemantics(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: m.spacing(12)),
              decoration: BoxDecoration(
                color: _hovered ? c.surfaceHover : null,
                border: widget.selected
                    ? Border.all(
                        color: c.strokeHighlight,
                        width: m.borderMedium,
                      )
                    : null,
              ),
              child: Row(
                spacing: m.spacing(8),
                children: [
                  leading,
                  Expanded(
                    // Dopisek przy końcu wiersza, nazwa przy ikonie.
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      spacing: m.spacing(8),
                      children: [
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              text: label,
                              children: [
                                if (detail != null && detail != label)
                                  TextSpan(
                                    text: '  $detail',
                                    style: t.c1.copyWith(color: c.fontHint),
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.p2.copyWith(color: c.fontDefault),
                          ),
                        ),
                        if (hint != null)
                          Flexible(
                            child: Text(
                              hint,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: t.c1.copyWith(color: c.fontSecondaryInfo),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
