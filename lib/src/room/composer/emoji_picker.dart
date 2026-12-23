import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_catalog_cubit.dart';
import 'package:flutchat/src/emoji/emoji_names.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/emoji.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wybrany odcień skóry: 0 bez odcienia, 1–5 od najjaśniejszego. Wspólny dla wszystkich
/// wyborów emoji do końca działania aplikacji.
final emojiSkinTone = ValueNotifier<int>(0);

/// Wybór emoji jak w oryginale: na desktopie okienko przy [anchor] (prostokąt w układzie
/// globalnym, np. przycisku), na dotyku i w wąskim oknie arkusz od dołu.
///
/// Zwraca kod z dwukropkami (`:smile:`, `:thumbsup_tone2:`, własne `:parrot:`), który nadaje
/// się do tekstu i jako klucz reakcji, albo null, gdy nic nie wybrano. Wybór trafia do
/// ostatnio używanych konta.
Future<String?> showEmojiPicker(
  BuildContext context, {
  required Rect anchor,
  required Account account,
}) async {
  final l10n = context.l10n;
  Widget picker(BuildContext context) => EmojiPicker(
    account: account,
    onPicked: (code) => Navigator.of(context).pop(code),
  );
  final String? code;
  if (resolveRcMenuPresentation(context) == RcMenuPresentation.sheet) {
    code = await showRcActionSheet<String>(
      context: context,
      semanticLabel: l10n.emojiPicker,
      builder: picker,
    );
  } else {
    final overlay =
        Navigator.of(
              context,
              rootNavigator: true,
            ).overlay!.context.findRenderObject()!
            as RenderBox;
    code = await showRcPopover<String>(
      context: context,
      anchorRect: Rect.fromPoints(
        overlay.globalToLocal(anchor.topLeft),
        overlay.globalToLocal(anchor.bottomRight),
      ),
      builder: (context) => _Panel(child: picker(context)),
    );
  }
  if (code != null) account.emoji.markUsed(code);
  return code;
}

/// Okienko 340×480 z ramką i cieniem jak menu.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final shadows = RcShadows.of(context);
    final border = Border.all(
      color: shadows.elevationBorder,
      width: m.borderDefault,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: m.emojiPickerWidth,
        maxHeight: m.emojiPickerHeight,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceLight,
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: border,
          boxShadow: shadows.elevation2,
        ),
        child: Padding(
          padding: border.dimensions,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(m.radiusMedium),
            // Okienko leży w warstwie nad ekranem, poza jego Material.
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}

/// Zakładki wyboru w kolejności oryginału; „smileys” obejmuje też ludzi.
enum _Tab {
  recent,
  smileys,
  nature,
  food,
  activities,
  travel,
  objects,
  symbols,
  flags,
  custom,
}

IconData _tabIcon(_Tab tab) => switch (tab) {
  _Tab.recent => RcIcons.clock,
  _Tab.smileys => RcIcons.emoji,
  _Tab.nature => RcIcons.leaf,
  _Tab.food => RcIcons.burger,
  _Tab.activities => RcIcons.ball,
  _Tab.travel => RcIcons.airplane,
  _Tab.objects => RcIcons.lampBulb,
  _Tab.symbols => RcIcons.percentage,
  _Tab.flags => RcIcons.flag,
  _Tab.custom => RcIcons.stars,
};

String _tabTitle(AppLocalizations l10n, _Tab tab) => switch (tab) {
  _Tab.recent => l10n.emojiRecent,
  _Tab.smileys => l10n.emojiGroupSmileys,
  _Tab.nature => l10n.emojiGroupNature,
  _Tab.food => l10n.emojiGroupFood,
  _Tab.activities => l10n.emojiGroupActivities,
  _Tab.travel => l10n.emojiGroupTravel,
  _Tab.objects => l10n.emojiGroupObjects,
  _Tab.symbols => l10n.emojiGroupSymbols,
  _Tab.flags => l10n.emojiGroupFlags,
  _Tab.custom => l10n.emojiCustom,
};

_Tab? _tabOf(EmojiGroup? group) => switch (group) {
  EmojiGroup.smileys || EmojiGroup.people => _Tab.smileys,
  EmojiGroup.nature => _Tab.nature,
  EmojiGroup.food => _Tab.food,
  EmojiGroup.activities => _Tab.activities,
  EmojiGroup.travel => _Tab.travel,
  EmojiGroup.objects => _Tab.objects,
  EmojiGroup.symbols => _Tab.symbols,
  EmojiGroup.flags => _Tab.flags,
  // Same odcienie skóry i litery flag nie są do wyboru.
  EmojiGroup.component || null => null,
};

/// Emoji Unicode w odcieniu [tone], gdy go ma.
Emoji _toned(Emoji emoji, int tone) =>
    tone > 0 && emoji.tones.length >= tone ? emoji.tones[tone - 1] : emoji;

/// Wiersz listy: tytuł sekcji, wiersz emoji albo uwaga (pusta sekcja, brak wyników).
sealed class _Row {
  const _Row();
}

final class _TitleRow extends _Row {
  const _TitleRow(this.title);

  final String title;
}

final class _NoteRow extends _Row {
  const _NoteRow(this.text);

  final String text;
}

final class _GlyphRow extends _Row {
  const _GlyphRow(this.start, this.glyphs);

  /// Indeks pierwszego emoji wiersza w [_Grid.glyphs].
  final int start;
  final List<EmojiGlyph> glyphs;
}

/// Sekcje ułożone w wiersze o stałej wysokości, z położeniem każdego wiersza: dzięki temu
/// zakładka i klawiatura przewijają listę bez mierzenia.
final class _Grid {
  _Grid({
    required List<(_Tab?, String?, List<EmojiGlyph>, String?)> sections,
    required this.columns,
    required this.cell,
    required this.titleHeight,
  }) {
    var offset = 0.0;
    void add(_Row row, double height) {
      rows.add(row);
      offsets.add(offset);
      heights.add(height);
      offset += height;
    }

    for (final (tab, title, list, empty) in sections) {
      if (tab != null) tabOffsets[tab] = offset;
      if (title != null) add(_TitleRow(title), titleHeight);
      if (list.isEmpty && empty != null) add(_NoteRow(empty), titleHeight);
      for (var i = 0; i < list.length; i += columns) {
        final end = i + columns < list.length ? i + columns : list.length;
        rowOf.addAll(List.filled(end - i, rows.length));
        add(_GlyphRow(glyphs.length + i, list.sublist(i, end)), cell);
      }
      glyphs.addAll(list);
    }
  }

  final int columns;
  final double cell;
  final double titleHeight;
  final rows = <_Row>[];
  final offsets = <double>[];
  final heights = <double>[];
  final glyphs = <EmojiGlyph>[];

  /// Wiersz każdego emoji z [glyphs].
  final rowOf = <int>[];
  final tabOffsets = <_Tab, double>{};

  /// Emoji w tej samej kolumnie [step] wierszy emoji dalej; bez zmiany na brzegu listy.
  int vertical(int index, int step) {
    var row = rowOf[index];
    final column = index - (rows[row] as _GlyphRow).start;
    do {
      row += step;
      if (row < 0 || row >= rows.length) return index;
    } while (rows[row] is! _GlyphRow);
    final target = rows[row] as _GlyphRow;
    final last = target.glyphs.length - 1;
    return target.start + (column < last ? column : last);
  }
}

/// Wybór emoji: szukanie, zakładki kategorii, ostatnio używane, własne emoji serwera
/// i odcień skóry. Pole szukania ma fokus (poza dotykiem); strzałki przesuwają zaznaczenie
/// po siatce, Enter wybiera zaznaczone (przy szukaniu pierwsze trafienie), Esc zamyka okno.
class EmojiPicker extends StatefulWidget {
  const EmojiPicker({required this.account, required this.onPicked, super.key});

  final Account account;

  /// Kod wybranego emoji z dwukropkami.
  final ValueChanged<String> onPicked;

  @override
  State<EmojiPicker> createState() => _EmojiPickerState();
}

// Szukanie i etykiety komórek także po nazwach emoji, wczytywanych przy pierwszej potrzebie.
class _EmojiPickerState extends State<EmojiPicker> with EmojiNamesListener {
  final _search = TextEditingController();
  late final _searchFocus = FocusNode(
    debugLabel: 'EmojiPicker',
    onKeyEvent: _onKey,
  );
  final _scroll = ScrollController();
  _Grid? _grid;
  int _active = -1;
  _Tab _tab = _Tab.recent;
  bool _choosingTone = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    emojiSkinTone.addListener(_rebuild);
  }

  @override
  void dispose() {
    emojiSkinTone.removeListener(_rebuild);
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _rebuild() => setState(() {});

  String get _query => _search.text.trim();

  void _onQuery(String _) {
    setState(() => _active = _query.isEmpty ? -1 : 0);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _onScroll() {
    final grid = _grid;
    if (grid == null || _query.isNotEmpty) return;
    var tab = _Tab.recent;
    for (final MapEntry(:key, :value) in grid.tabOffsets.entries) {
      if (value <= _scroll.offset + 1) tab = key;
    }
    if (tab != _tab) setState(() => _tab = tab);
  }

  void _showTab(_Tab tab) {
    if (_search.text.isNotEmpty) _search.clear();
    setState(() {
      _active = -1;
      _tab = tab;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final grid = _grid;
      final offset = grid?.tabOffsets[tab];
      if (grid == null || offset == null || !_scroll.hasClients) return;
      // Koniec listy liczony z siatki: lista zna go dopiero po ułożeniu ostatnich wierszy.
      final end =
          grid.offsets.last +
          grid.heights.last -
          _scroll.position.viewportDimension;
      _scroll.jumpTo(offset < end ? offset : end);
    });
  }

  void _pick(EmojiGlyph glyph) => widget.onPicked(glyph.shortcode);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final grid = _grid;
    if (event is KeyUpEvent || grid == null || grid.glyphs.isEmpty) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final last = grid.glyphs.length - 1;
    // Siatka od prawej do lewej: następne emoji leży na lewo.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final forward = rtl
        ? LogicalKeyboardKey.arrowLeft
        : LogicalKeyboardKey.arrowRight;
    final back = rtl
        ? LogicalKeyboardKey.arrowRight
        : LogicalKeyboardKey.arrowLeft;
    int? next;
    if (key == LogicalKeyboardKey.arrowDown) {
      next = _active < 0 ? 0 : grid.vertical(_active, 1);
    } else if (key == LogicalKeyboardKey.arrowUp && _active >= 0) {
      next = grid.vertical(_active, -1);
    } else if (key == forward && _active >= 0) {
      next = _active < last ? _active + 1 : last;
    } else if (key == back && _active >= 0) {
      next = _active > 0 ? _active - 1 : 0;
    } else if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        _active >= 0 &&
        event is KeyDownEvent) {
      _pick(grid.glyphs[_active]);
      return KeyEventResult.handled;
    }
    if (next == null) return KeyEventResult.ignored;
    setState(() => _active = next!);
    _reveal(grid, grid.rowOf[next]);
    return KeyEventResult.handled;
  }

  /// Przewija tak, żeby wiersz [row] był cały widoczny.
  void _reveal(_Grid grid, int row) {
    if (!_scroll.hasClients) return;
    final top = grid.offsets[row];
    final bottom = top + grid.heights[row];
    final position = _scroll.position;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (bottom > position.pixels + position.viewportDimension) {
      _scroll.jumpTo(bottom - position.viewportDimension);
    }
  }

  List<(_Tab?, String?, List<EmojiGlyph>, String?)> _sections(
    AppLocalizations l10n,
    EmojiCatalog catalog,
    int tone,
  ) {
    if (_query.isNotEmpty) {
      final found = catalog.search(
        _query,
        limit: 200,
        names: EmojiNames.instance.searchTables(l10n.localeName),
      );
      return [
        (
          null,
          null,
          [
            for (final glyph in found)
              switch (glyph) {
                UnicodeEmojiGlyph(:final emoji) => UnicodeEmojiGlyph(
                  _toned(emoji, tone),
                ),
                CustomEmojiGlyph() => glyph,
              },
          ],
          l10n.emojiSearchEmpty,
        ),
      ];
    }
    final groups = <_Tab, List<EmojiGlyph>>{};
    for (final emoji in EmojiTable.all) {
      final tab = _tabOf(emoji.group);
      if (tab == null) continue;
      (groups[tab] ??= []).add(UnicodeEmojiGlyph(_toned(emoji, tone)));
    }
    final custom = catalog.customGlyphs;
    return [
      (_Tab.recent, l10n.emojiRecent, catalog.recent, l10n.emojiRecentEmpty),
      for (final tab in _Tab.values)
        if (groups[tab] case final list?)
          (tab, _tabTitle(l10n, tab), list, null),
      if (custom.isNotEmpty) (_Tab.custom, l10n.emojiCustom, custom, null),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final gap = m.spacing(8);
    final edge = m.spacing(16);
    return BlocBuilder<EmojiCatalogCubit, EmojiCatalog>(
      bloc: widget.account.emoji,
      builder: (context, catalog) {
        final hasCustom = catalog.customGlyphs.isNotEmpty;
        return SizedBox(
          height: m.emojiPickerHeight,
          child: Semantics(
            label: l10n.emojiPicker,
            explicitChildNodes: true,
            child: ColoredBox(
              color: c.surfaceLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(edge, edge, edge, 0),
                    child: RcSearchField(
                      controller: _search,
                      focusNode: _searchFocus,
                      // Na dotyku klawiatura ekranowa zasłoniłaby siatkę arkusza.
                      autofocus: !m.isTouch,
                      label: l10n.emojiSearch,
                      placeholder: l10n.emojiSearch,
                      clearLabel: l10n.directoryClearSearch,
                      onChanged: _onQuery,
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: edge,
                      vertical: gap,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: m.spacing(4),
                        children: [
                          for (final tab in _Tab.values)
                            if (tab != _Tab.custom || hasCustom)
                              RcIconButton(
                                icon: _tabIcon(tab),
                                semanticLabel: _tabTitle(l10n, tab),
                                active: _query.isEmpty && tab == _tab,
                                onPressed: () => _showTab(tab),
                              ),
                        ],
                      ),
                    ),
                  ),
                  const RcDivider(),
                  Expanded(child: _list(context, catalog)),
                  _footer(context),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _list(BuildContext context, EmojiCatalog catalog) {
    final m = RcMetrics.of(context);
    final padding = m.spacing(12);
    return ValueListenableBuilder<int>(
      valueListenable: emojiSkinTone,
      builder: (context, tone, _) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth - 2 * padding;
          final columns = m.isTouch
              ? (width / m.emojiButtonTouch).floor().clamp(1, 1000)
              : 9;
          final grid = _grid = _Grid(
            sections: _sections(context.l10n, catalog, tone),
            columns: columns,
            cell: width / columns,
            titleHeight: m.groupHeaderHeight,
          );
          return ListView.builder(
            controller: _scroll,
            padding: EdgeInsets.symmetric(horizontal: padding),
            itemCount: grid.rows.length,
            itemExtentBuilder: (index, _) =>
                index < grid.heights.length ? grid.heights[index] : null,
            itemBuilder: (context, index) => switch (grid.rows[index]) {
              _TitleRow(:final title) => _Title(title),
              _NoteRow(:final text) => _Note(text),
              _GlyphRow(:final start, :final glyphs) => Row(
                children: [
                  for (final (i, glyph) in glyphs.indexed)
                    SizedBox.square(
                      dimension: grid.cell,
                      child: _Cell(
                        glyph: glyph,
                        account: widget.account,
                        active: start + i == _active,
                        onTap: () => _pick(glyph),
                      ),
                    ),
                ],
              ),
            },
          );
        },
      ),
    );
  }

  /// „Odcień skóry” z dłonią; po jej wyborze sześć dłoni do wyboru odcienia.
  Widget _footer(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final hand = EmojiTable.byCode('raised_hand')!;
    final tone = emojiSkinTone.value;
    Widget handButton(int value, VoidCallback onTap, {bool active = false}) =>
        _ToneButton(
          char: _toned(hand, value).char,
          label: value == 0
              ? l10n.emojiSkinToneDefault
              : l10n.emojiSkinToneValue(value),
          active: active,
          onTap: onTap,
        );
    return ColoredBox(
      color: c.surfaceTint,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: m.spacing(16),
          vertical: m.spacing(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: m.spacing(8),
          children: _choosingTone
              ? [
                  for (var value = 0; value <= 5; value++)
                    handButton(value, active: value == tone, () {
                      emojiSkinTone.value = value;
                      setState(() => _choosingTone = false);
                    }),
                ]
              : [
                  Flexible(
                    child: ExcludeSemantics(
                      child: Text(
                        l10n.emojiSkinTone,
                        overflow: TextOverflow.ellipsis,
                        style: t.c2.copyWith(
                          color: c.fontSecondaryInfo,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Semantics(
                    label: l10n.emojiSkinTone,
                    child: handButton(
                      tone,
                      () => setState(() => _choosingTone = true),
                    ),
                  ),
                ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Semantics(
        header: true,
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.c2.copyWith(color: c.fontDefault),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    return Center(
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: t.c1.copyWith(color: c.fontHint),
      ),
    );
  }
}

/// Jedno emoji: tło przy najechaniu, ramka zaznaczenia z klawiatury. Nie bierze fokusu
/// (fokus zostaje w polu szukania), więc po siatce chodzi się strzałkami.
class _Cell extends StatefulWidget {
  const _Cell({
    required this.glyph,
    required this.account,
    required this.active,
    required this.onTap,
  });

  final EmojiGlyph glyph;
  final Account account;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_Cell> createState() => _CellState();
}

class _CellState extends State<_Cell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final glyph = widget.glyph;
    final media = widget.account.media;
    return Semantics(
      container: true,
      button: true,
      selected: widget.active,
      label:
          switch (glyph) {
            UnicodeEmojiGlyph(:final char) => EmojiNames.instance.nameOf(
              char,
              context.l10n.localeName,
            ),
            CustomEmojiGlyph() => null,
          } ??
          glyph.code.replaceAll('_', ' '),
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _hovered || widget.active ? c.surfaceHover : null,
              borderRadius: BorderRadius.circular(m.radiusMedium),
              border: widget.active
                  ? Border.all(color: c.strokeHighlight, width: m.borderDefault)
                  : null,
            ),
            child: Center(
              child: ExcludeSemantics(
                child: RcEmojiGlyph(
                  shortCode: glyph.code,
                  size: m.emojiSize,
                  resolver: RcEmojiResolver(
                    (_) => switch (glyph) {
                      UnicodeEmojiGlyph(:final char) => RcUnicodeEmoji(char),
                      CustomEmojiGlyph(:final emoji) => RcImageEmoji(
                        media.customEmoji(emoji),
                      ),
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToneButton extends StatelessWidget {
  const _ToneButton({
    required this.char,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final String char;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return RcTapTarget(
      onTap: onTap,
      semanticLabel: label,
      selected: active,
      builder: (context, state) => Container(
        width: m.iconButtonSize,
        height: m.iconButtonSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active || state.hovered ? c.surfaceHover : null,
          borderRadius: BorderRadius.circular(m.radiusMedium),
          border: state.focused
              ? Border.all(color: c.strokeHighlight, width: m.borderDefault)
              : null,
        ),
        child: ExcludeSemantics(
          child: RcEmojiGlyph(
            shortCode: char,
            size: m.emojiSize,
            resolver: RcEmojiResolver((_) => RcUnicodeEmoji(char)),
          ),
        ),
      ),
    );
  }
}
