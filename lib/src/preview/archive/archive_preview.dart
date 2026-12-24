import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/archive/archive_listing.dart';
import 'package:flutchat/src/preview/archive/archive_names.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutchat/src/room/composer/uploads.dart' show formatFileSize;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const folder = RcIcons.folder;
  static const file = RcIcons.file;
  static const expanded = RcIcons.chevronDown;
  static const collapsed = RcDirectionalIcons.chevronRight;
  static const lock = RcIcons.lock;
  static const warning = RcIcons.warning;
  static const info = RcIcons.info;
  static const expandAll = RcIcons.chevronDoubleDown;
  static const collapseAll = RcIcons.chevronDoubleUp;
}

/// Największe archiwum do pokazania spisu (zip ma spis na końcu, więc trzeba mieć cały
/// plik).
const maxArchivePreviewBytes = kIsWeb ? 16 << 20 : 64 << 20;

/// Archiwa (MED-18): zip i pochodne (jar, apk…), tar, tar.gz, gz. Tylko spis
/// zawartości jako drzewo folderów; niczego nie wypakowuje.
final class ArchivePreviewFormat extends PreviewFormat {
  const ArchivePreviewFormat();

  @override
  bool matches(String extension, String? mimeType) =>
      archiveKindFor(extension, mimeType, '') != null;

  @override
  int get maxBytes => maxArchivePreviewBytes;

  @override
  Widget build(BuildContext context, PreviewContent content) =>
      ArchivePreview(content: content);
}

ArchiveListing _read(
  ({Uint8List bytes, ArchiveKind kind, String name, bool cp852}) job,
) => readArchive(job.bytes, job.kind, fileName: job.name, cp852: job.cp852);

/// Odczyt spisu w osobnym wątku; na web (bez wątków) w kawałkach po kilka
/// milisekund, między którymi interfejs rysuje klatki.
abstract final class ArchiveWork {
  /// Uruchamianie pracy w tle; testy widżetów podają wykonanie od razu.
  @visibleForTesting
  static ComputeImpl runner = compute;

  /// Kawałki zamiast wątku (web); testy mogą to wymusić.
  @visibleForTesting
  static bool chunked = kIsWeb;

  /// [cp852]: nazwy zip bez UTF-8 w stronie kodowej 852 (polski interfejs).
  static Future<ArchiveListing> open(
    Uint8List bytes,
    ArchiveKind kind,
    String name, {
    bool cp852 = false,
  }) {
    if (chunked) return _chunks(bytes, kind, name, cp852);
    return runner(_read, (bytes: bytes, kind: kind, name: name, cp852: cp852));
  }

  static Future<ArchiveListing> _chunks(
    Uint8List bytes,
    ArchiveKind kind,
    String name,
    bool cp852,
  ) async {
    ArchiveListing? last;
    final watch = Stopwatch()..start();
    try {
      for (final step in archiveSteps(
        bytes,
        kind,
        fileName: name,
        cp852: cp852,
      )) {
        if (step != null) last = step;
        if (watch.elapsedMilliseconds >= 8) {
          await Future<void>.delayed(Duration.zero);
          watch.reset();
        }
      }
    } on Object catch (error) {
      debugPrint('Podgląd archiwum: ${error.runtimeType}');
    }
    return last ?? ArchiveListing.failed(ArchiveProblem.corrupted, kind);
  }
}

/// Wiersze widoczne w drzewie: węzły w kolejności rysowania przy danych rozwinięciach.
@visibleForTesting
Int32List archiveVisibleRows(ArchiveListing listing, Uint8List expanded) {
  // Nieudany odczyt nie ma nawet korzenia; samo puste archiwum ma tylko korzeń.
  if (listing.length <= 1) return Int32List(0);
  final out = <int>[];
  // Bez rekurencji: folder w folderze tysiące razy nie wyczerpie stosu.
  final stack = <(int, int)>[(0, 0)];
  while (stack.isNotEmpty) {
    final (node, index) = stack.removeLast();
    if (index >= listing.childCount(node)) continue;
    stack.add((node, index + 1));
    final child = listing.child(node, index);
    out.add(child);
    if (listing.isFolder(child) && expanded[child] != 0) {
      stack.add((child, 0));
    }
  }
  return Int32List.fromList(out);
}

/// Spis zawartości archiwum: podsumowanie, uwagi i drzewo folderów, w którym
/// rysowane są tylko widoczne wiersze.
class ArchivePreview extends StatefulWidget {
  const ArchivePreview({required this.content, super.key});

  final PreviewContent content;

  @override
  State<ArchivePreview> createState() => _ArchivePreviewState();
}

class _ArchivePreviewState extends State<ArchivePreview> {
  ArchiveListing? _listing;
  Uint8List _expanded = Uint8List(0);
  Int32List _rows = Int32List(0);
  int _selected = 0;

  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'ArchivePreview');
  final _headerKey = GlobalKey(debugLabel: 'ArchivePreview.header');
  double _rowExtent = 48;

  bool _opened = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Odczyt raz, gdy znany jest język (strona kodowa starych nazw zip).
    if (_opened) return;
    _opened = true;
    unawaited(_open());
  }

  /// Ramka fokusu na zaznaczonym wierszu tylko wtedy, gdy drzewo ma fokus.
  void _focusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final name = widget.content.fileName;
    final kind =
        archiveKindFor(fileExtension(name), widget.content.mimeType, name) ??
        ArchiveKind.zip;
    // Polski interfejs: stare nazwy zip (bez UTF-8) w stronie kodowej 852, jak
    // w polskim Windows i w unzip w polskim systemie.
    final cp852 = Localizations.localeOf(context).languageCode == 'pl';
    final listing = await ArchiveWork.open(
      widget.content.bytes,
      kind,
      name,
      cp852: cp852,
    );
    if (!mounted) return;
    final expanded = Uint8List(listing.length);
    // Jeden folder na wierzchu (typowe archiwum projektu): od razu rozwinięty.
    if (listing.length > 1 &&
        listing.childCount(0) == 1 &&
        listing.isFolder(listing.child(0, 0))) {
      expanded[listing.child(0, 0)] = 1;
    }
    setState(() {
      _listing = listing;
      _expanded = expanded;
      _rows = archiveVisibleRows(listing, expanded);
      _selected = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focus.context != null) _focus.requestFocus();
    });
  }

  // Rozwijanie.

  void _setExpanded(int node, bool value) {
    final listing = _listing;
    if (listing == null || !listing.isFolder(node)) return;
    if ((_expanded[node] != 0) == value) return;
    final selectedNode = _rows.isEmpty ? -1 : _rows[_selected];
    setState(() {
      _expanded[node] = value ? 1 : 0;
      _rows = archiveVisibleRows(listing, _expanded);
      _selected = math.max(0, _rowOf(selectedNode));
    });
  }

  void _setAll(bool value) {
    final listing = _listing;
    if (listing == null) return;
    final selectedNode = _rows.isEmpty ? -1 : _rows[_selected];
    setState(() {
      for (var n = 1; n < listing.length; n++) {
        if (listing.isFolder(n)) _expanded[n] = value ? 1 : 0;
      }
      _rows = archiveVisibleRows(listing, _expanded);
      var row = _rowOf(selectedNode);
      if (row < 0 && selectedNode > 0) {
        // Zaznaczony wiersz schował się w zwiniętym folderze: jego przodek na wierzchu.
        var n = selectedNode;
        while (n > 0 && listing.parents[n] > 0) {
          n = listing.parents[n];
        }
        row = _rowOf(n);
      }
      _selected = math.max(0, row);
    });
  }

  int _rowOf(int node) {
    if (node < 0) return -1;
    for (var i = 0; i < _rows.length; i++) {
      if (_rows[i] == node) return i;
    }
    return -1;
  }

  // Klawiatura.

  void _select(int row) {
    if (_rows.isEmpty) return;
    final target = row.clamp(0, _rows.length - 1);
    setState(() => _selected = target);
    _reveal(target);
    // Lista mogła się właśnie wydłużyć (rozwinięcie folderów) i zasięg przewijania
    // jest jeszcze stary: drugie przewinięcie po układzie nowej klatki.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _selected == target) _reveal(target);
    });
  }

  /// Przewija tak, żeby wiersz [row] był widoczny.
  void _reveal(int row) {
    if (!_scroll.hasClients) return;
    final header = _headerKey.currentContext?.size?.height ?? 0;
    final top = header + row * _rowExtent;
    final position = _scroll.position;
    final view = position.viewportDimension;
    var target = position.pixels;
    if (top < target) target = top;
    if (top + _rowExtent > target + view) target = top + _rowExtent - view;
    _scroll.jumpTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  int get _page {
    if (!_scroll.hasClients) return 10;
    return math.max(
      1,
      (_scroll.position.viewportDimension / _rowExtent).floor() - 1,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final listing = _listing;
    if (listing == null || _rows.isEmpty) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final current = _rows[_selected];
    final key = event.logicalKey;
    var forward = LogicalKeyboardKey.arrowRight;
    var back = LogicalKeyboardKey.arrowLeft;
    if (rtl) (forward, back) = (back, forward);
    if (key == LogicalKeyboardKey.arrowDown) {
      _select(_selected + 1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _select(_selected - 1);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _select(_selected + _page);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _select(_selected - _page);
    } else if (key == LogicalKeyboardKey.home) {
      _select(0);
    } else if (key == LogicalKeyboardKey.end) {
      _select(_rows.length - 1);
    } else if (key == forward) {
      if (!listing.isFolder(current)) return KeyEventResult.handled;
      if (_expanded[current] == 0) {
        _setExpanded(current, true);
      } else if (listing.childCount(current) > 0) {
        _select(_selected + 1);
      }
    } else if (key == back) {
      if (listing.isFolder(current) && _expanded[current] != 0) {
        _setExpanded(current, false);
      } else {
        final parent = listing.parents[current];
        if (parent > 0) _select(_rowOf(parent));
      }
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      if (!listing.isFolder(current)) return KeyEventResult.ignored;
      _setExpanded(current, _expanded[current] == 0);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // Widok.

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final listing = _listing;
    final Widget body;
    if (listing == null) {
      body = Center(child: RcLoadingIndicator(label: l10n.archivePreparing));
    } else if (listing.problem != null) {
      body = _Notice(
        text: switch (listing.problem!) {
          ArchiveProblem.corrupted => l10n.archiveCorrupted,
          ArchiveProblem.multipart => l10n.archiveMultipart,
        },
      );
    } else if (listing.length <= 1) {
      body = _Notice(text: l10n.archiveEmpty);
    } else {
      body = _tree(context, listing);
    }
    final ready = listing != null && listing.problem == null;
    final m = RcMetrics.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: m.spacing(8),
            vertical: m.spacing(4),
          ),
          child: Wrap(
            spacing: m.spacing(4),
            runSpacing: m.spacing(4),
            children: [
              RcIconButton(
                icon: _Icons.expandAll,
                semanticLabel: l10n.archiveExpandAll,
                onPressed: ready && listing.folderCount > 0
                    ? () => _setAll(true)
                    : null,
              ),
              RcIconButton(
                icon: _Icons.collapseAll,
                semanticLabel: l10n.archiveCollapseAll,
                onPressed: ready && listing.folderCount > 0
                    ? () => _setAll(false)
                    : null,
              ),
            ],
          ),
        ),
        const RcDivider(),
        Expanded(
          child: ColoredBox(color: c.surfaceLight, child: body),
        ),
      ],
    );
  }

  /// Wysokość wiersza: dwa wiersze tekstu (nazwa, rozmiar i data) przy bieżącej skali
  /// tekstu, nie mniej niż cel dotyku.
  double _measureRow(BuildContext context) {
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: 'Ąg', style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final h = painter.height;
      painter.dispose();
      return h;
    }

    final height = line(t.p2) + line(t.c1) + m.spacing(8) * 2;
    return math.max(height, math.max(m.minTapTarget, m.iconButtonSize));
  }

  Widget _tree(BuildContext context, ArchiveListing listing) {
    final l10n = context.l10n;
    _rowExtent = _measureRow(context);
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: Semantics(
        container: true,
        label: l10n.archiveContent,
        child: Scrollbar(
          controller: _scroll,
          child: LayoutBuilder(
            builder: (context, constraints) => CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
                  child: KeyedSubtree(
                    key: _headerKey,
                    child: _header(context, listing),
                  ),
                ),
                SliverFixedExtentList(
                  itemExtent: _rowExtent,
                  delegate: SliverChildBuilderDelegate(
                    (context, i) =>
                        _row(context, listing, i, constraints.maxWidth),
                    childCount: _rows.length,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, ArchiveListing listing) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final locale = l10n.localeName;
    final summary = l10n.archiveSummary(
      l10n.archiveFiles(listing.fileCount),
      l10n.archiveFolders(listing.folderCount),
      formatFileSize(listing.totalSize.round(), locale),
    );
    final declared = listing.declaredEntries;
    final notes = [
      if (kIsWeb) l10n.archiveListOnlyWeb else l10n.archiveListOnly,
      for (final notice in ArchiveNotice.values)
        if (listing.notices.contains(notice))
          switch (notice) {
            ArchiveNotice.tooManyEntries =>
              declared != null
                  ? l10n.archiveNoticeTooManyOf(declared, listing.entryCount)
                  : l10n.archiveNoticeTooMany(listing.entryCount),
            ArchiveNotice.truncated => l10n.archiveNoticeTruncated,
            ArchiveNotice.unpackLimit => l10n.archiveNoticeUnpackLimit,
            ArchiveNotice.encrypted => l10n.archiveNoticeEncrypted,
            ArchiveNotice.unsafeNames => l10n.archiveNoticeUnsafe,
            ArchiveNotice.gzSizeModulo => l10n.archiveNoticeGzSize,
          },
    ];
    return Padding(
      padding: EdgeInsets.all(m.spacing(12)),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: m.spacing(8),
          children: [
            Text(summary, style: t.p2b.copyWith(color: c.fontTitlesLabels)),
            Container(
              padding: EdgeInsets.all(m.spacing(8)),
              decoration: BoxDecoration(
                color: c.surfaceTint,
                borderRadius: BorderRadius.circular(m.radiusMedium),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: m.spacing(8),
                children: [
                  Icon(
                    _Icons.info,
                    size: m.iconSizeSmall,
                    color: c.fontSecondaryInfo,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: m.spacing(2),
                      children: [
                        for (final note in notes)
                          Text(
                            note,
                            style: t.c1.copyWith(color: c.fontSecondaryInfo),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _info(BuildContext context, ArchiveListing listing, int node) {
    final l10n = context.l10n;
    final locale = l10n.localeName;
    final size = formatFileSize(listing.sizes[node].round(), locale);
    final parts = <String>[];
    final flags = listing.flags[node];
    if (listing.isFolder(node)) {
      parts
        ..add(l10n.archiveFiles(listing.fileCounts[node]))
        ..add(size);
    } else if (flags & ArchiveFlag.link != 0) {
      parts.add(l10n.archiveLink);
    } else if (flags & ArchiveFlag.special != 0) {
      parts.add(l10n.archiveSpecial);
    } else {
      parts.add(size);
    }
    final time = listing.times[node];
    if (!time.isNaN) {
      parts.add(
        DateFormat.yMd(locale)
            .add_Hm()
            .format(DateTime.fromMillisecondsSinceEpoch(time.round())),
      );
    }
    return parts.join(' · ');
  }

  Widget _row(
    BuildContext context,
    ArchiveListing listing,
    int row,
    double width,
  ) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final node = _rows[row];
    final folder = listing.isFolder(node);
    final open = folder && _expanded[node] != 0;
    final flags = listing.flags[node];
    final encrypted = flags & ArchiveFlag.encrypted != 0;
    final unsafe = flags & ArchiveFlag.unsafe != 0;
    final level = listing.depths[node];
    final name = visibleName(listing.names[node]);
    final info = _info(context, listing, node);
    final selected = row == _selected;
    final focused = selected && _focus.hasFocus;
    // Wcięcie poziomów najwyżej do 40% szerokości; głębszy poziom podaje opis.
    final step = m.spacing(16);
    final maxLevels = math.max(1, (width * 0.4 / step).floor());
    final indent = step * math.min(level - 1, maxLevels);
    final label = [
      name,
      if (folder) l10n.archiveFolderLabel,
      if (encrypted) l10n.archiveEncrypted,
      if (unsafe) l10n.archiveUnsafeName,
      info,
      l10n.archiveLevel(level),
    ].join(', ');
    return Semantics(
      container: true,
      label: label,
      expanded: folder ? open : null,
      selected: selected,
      button: folder,
      excludeSemantics: true,
      onTap: folder ? () => _setExpanded(node, !open) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _focus.requestFocus();
          setState(() => _selected = row);
          if (folder) _setExpanded(node, !open);
        },
        child: Container(
          decoration: BoxDecoration(
            color: selected ? c.surfaceSelected : c.surfaceLight,
            border: focused
                ? Border.all(color: c.strokeHighlight, width: m.focusRingWidth)
                : null,
          ),
          padding: EdgeInsetsDirectional.only(
            start: m.spacing(8) + indent,
            end: m.spacing(12),
          ),
          child: Row(
            spacing: m.spacing(6),
            children: [
              SizedBox(
                width: m.iconSizeSmall,
                child: folder
                    ? Icon(
                        open ? _Icons.expanded : _Icons.collapsed,
                        size: m.iconSizeSmall,
                        color: c.fontSecondaryInfo,
                      )
                    : null,
              ),
              Icon(
                folder ? _Icons.folder : _Icons.file,
                size: m.iconSize,
                color: folder ? c.fontInfo : c.fontSecondaryInfo,
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.p2.copyWith(
                        color: unsafe ? c.fontDanger : c.fontDefault,
                      ),
                    ),
                    Text(
                      info,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.c1.copyWith(color: c.fontSecondaryInfo),
                    ),
                  ],
                ),
              ),
              if (encrypted)
                Icon(
                  _Icons.lock,
                  size: m.iconSizeSmall,
                  color: c.fontSecondaryInfo,
                ),
              if (unsafe)
                Icon(
                  _Icons.warning,
                  size: m.iconSizeSmall,
                  color: c.fontDanger,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Komunikat zamiast spisu.
class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(m.spacing(24)),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: t.p2.copyWith(color: c.fontDefault),
          ),
        ),
      ),
    );
  }
}
