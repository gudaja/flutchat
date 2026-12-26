import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/dialog_titles.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/preferences/theme_editor_controller.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pliki motywów: wybór pliku do importu i zapis eksportu. W testach atrapa.
abstract interface class ThemeFiles {
  /// Treść wybranego pliku; null: okno zamknięte bez wyboru. Plik większy niż
  /// [maxBytes] rzuca [RcThemeFileException] bez czytania treści.
  Future<Uint8List?> pick({required int maxBytes});

  /// Zapisuje [bytes] jako [fileName]; false: anulowano albo nie wyszło.
  Future<bool> save(String fileName, Uint8List bytes);
}

/// [ThemeFiles] przez okna systemu (`file_picker`, w przeglądarce pobranie pliku).
final class PlatformThemeFiles implements ThemeFiles {
  const PlatformThemeFiles();

  @override
  Future<Uint8List?> pick({required int maxBytes}) async {
    final file = await FilePicker.pickFile(
      dialogTitle: DialogTitles.open,
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (file == null) return null;
    final length = file.lengthSync() ?? await file.length();
    if (length != null && length > maxBytes) {
      throw const RcThemeFileException(RcThemeFileError.tooLarge);
    }
    return file.readAsBytes();
  }

  @override
  Future<bool> save(String fileName, Uint8List bytes) async =>
      await FilePicker.saveFile(
        dialogTitle: DialogTitles.save,
        fileName: fileName,
        bytes: bytes,
        mimeType: 'application/json',
      ) !=
      null;
}

/// [ThemeFiles] dla poddrzewa (testy podstawiają atrapę); domyślnie okna systemu.
class ThemeFilesScope extends InheritedWidget {
  const ThemeFilesScope({required this.files, required super.child, super.key});

  final ThemeFiles files;

  static ThemeFiles of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemeFilesScope>()?.files ??
      const PlatformThemeFiles();

  @override
  bool updateShouldNotify(ThemeFilesScope old) => files != old.files;
}

/// Komunikat błędu pliku motywu.
String themeFileErrorText(AppLocalizations l10n, RcThemeFileException e) =>
    switch (e.error) {
      RcThemeFileError.tooLarge => l10n.themeImportTooLarge(
        rcThemeFileMaxBytes ~/ 1024,
      ),
      RcThemeFileError.notJson => l10n.themeImportNotJson,
      RcThemeFileError.notTheme => l10n.themeImportNotTheme,
      RcThemeFileError.newerVersion => l10n.themeImportNewer,
      RcThemeFileError.badName => l10n.themeImportBadName(rcThemeNameMaxLength),
      RcThemeFileError.badBase => l10n.themeImportBadBase(e.detail ?? ''),
      RcThemeFileError.unknownToken => l10n.themeImportUnknownToken(
        e.detail ?? '',
      ),
      RcThemeFileError.badColor => l10n.themeImportBadColor(e.detail ?? ''),
    };

/// Nazwa grupy tokenów.
String themeGroupName(AppLocalizations l10n, RcTokenGroup group) =>
    switch (group) {
      RcTokenGroup.surface => l10n.themeGroupSurface,
      RcTokenGroup.stroke => l10n.themeGroupStroke,
      RcTokenGroup.font => l10n.themeGroupFont,
      RcTokenGroup.status => l10n.themeGroupStatus,
      RcTokenGroup.badge => l10n.themeGroupBadge,
      RcTokenGroup.presence => l10n.themeGroupPresence,
      RcTokenGroup.shadow => l10n.themeGroupShadow,
      RcTokenGroup.button => l10n.themeGroupButton,
      RcTokenGroup.nav => l10n.themeGroupNav,
      RcTokenGroup.code => l10n.themeGroupCode,
    };

/// Otwiera edytor motywu [theme] (THM-03) na całym oknie.
Future<void> openThemeEditor(
  BuildContext context,
  RcCustomTheme theme, {
  ThemeFiles files = const PlatformThemeFiles(),
}) {
  final settings = context.read<SettingsCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: settings,
        child: ThemeEditorPage(theme: theme, files: files),
      ),
    ),
  );
}

/// Edytor motywu własnego: kolory grupami tokenów z podglądem na żywo na przykładowej
/// rozmowie, ostrzeżenia o kontraście, cofanie i ponawianie, przywracanie wartości z motywu
/// bazowego, nazwa, eksport i usunięcie z potwierdzeniem. Zmiany zapisują się same.
class ThemeEditorPage extends StatefulWidget {
  const ThemeEditorPage({
    required this.theme,
    this.files = const PlatformThemeFiles(),
    this.saveDelay = const Duration(milliseconds: 300),
    super.key,
  });

  final RcCustomTheme theme;
  final ThemeFiles files;
  final Duration saveDelay;

  @override
  State<ThemeEditorPage> createState() => _ThemeEditorPageState();
}

class _ThemeEditorPageState extends State<ThemeEditorPage> {
  late final SettingsCubit _settings = context.read<SettingsCubit>();
  late final _controller = ThemeEditorController(
    widget.theme,
    onSave: _settings.saveCustomTheme,
    saveDelay: widget.saveDelay,
  );
  late final _name = TextEditingController(text: widget.theme.name);
  String? _nameError;
  String? _status;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    // Nowy motyw trafia na listę od razu.
    unawaited(_settings.saveCustomTheme(widget.theme));
  }

  @override
  void dispose() {
    if (_deleted) {
      // Usunięty: czekające zapisy nie mogą go przywrócić.
      _controller.flush().ignore();
    }
    _controller.dispose();
    _name.dispose();
    super.dispose();
  }

  void _rename(String text) {
    final clean = rcCleanThemeName(text);
    setState(() {
      _nameError = clean.isEmpty || clean.length > rcThemeNameMaxLength
          ? context.l10n.themeEditorNameInvalid(rcThemeNameMaxLength)
          : null;
    });
    _controller.rename(text);
  }

  Future<void> _export() async {
    final l10n = context.l10n;
    final theme = _controller.theme;
    final safe = theme.name.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '-');
    bool saved;
    try {
      saved = await widget.files.save(
        '${safe.isEmpty ? 'motyw' : safe}.json',
        Uint8List.fromList(utf8.encode(theme.encode())),
      );
    } on Object {
      saved = false;
      if (mounted) setState(() => _status = l10n.themeEditorExportFailed);
      return;
    }
    if (saved && mounted) setState(() => _status = l10n.themeEditorExported);
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final confirmed = await showRcModal<bool>(
      context: context,
      builder: (dialog) => RcModal(
        title: l10n.themeEditorDeleteTitle(_controller.theme.name),
        closeLabel: l10n.close,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            autofocus: true,
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.cancel),
          ),
          RcButton(
            variant: RcButtonVariant.danger,
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.themeEditorDeleteConfirm),
          ),
        ],
        child: Text(l10n.themeEditorDeleteBody),
      ),
    );
    if (confirmed != true || !mounted) return;
    _deleted = true;
    await _controller.flush();
    await _settings.deleteCustomTheme(_controller.theme.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Scaffold(
      backgroundColor: c.surfaceRoom,
      body: SafeArea(
        child: Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                _UndoIntent(),
            SingleActivator(
              LogicalKeyboardKey.keyZ,
              control: true,
              shift: true,
            ): _RedoIntent(),
            SingleActivator(LogicalKeyboardKey.keyY, control: true):
                _RedoIntent(),
          },
          child: Actions(
            actions: {
              _UndoIntent: CallbackAction<_UndoIntent>(
                onInvoke: (_) => _controller.undo(),
              ),
              _RedoIntent: CallbackAction<_RedoIntent>(
                onInvoke: (_) => _controller.redo(),
              ),
            },
            // Fokus w edytorze od otwarcia: skróty cofania działają od razu.
            child: Focus(
              autofocus: true,
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Toolbar(
                      controller: _controller,
                      onBack: () => Navigator.of(context).maybePop(),
                      onExport: _export,
                      onDelete: _delete,
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= m.spacing(840);
                          final preview = _Preview(bundle: _controller.bundle);
                          final list = _TokenList(
                            controller: _controller,
                            header: [
                              RcTextField(
                                controller: _name,
                                label: l10n.themeEditorName,
                                errorText: _nameError,
                                onChanged: _rename,
                              ),
                              Text(
                                l10n.themeEditorBase(
                                  _baseName(l10n, _controller.theme.base),
                                ),
                                style: t.c1.copyWith(
                                  color: c.fontSecondaryInfo,
                                ),
                              ),
                              if (_status case final status?)
                                Semantics(
                                  container: true,
                                  liveRegion: true,
                                  child: Text(
                                    status,
                                    style: t.p2.copyWith(color: c.fontDefault),
                                  ),
                                ),
                              _ContrastWarnings(issues: _controller.issues),
                              if (!wide) preview,
                            ],
                          );
                          if (!wide) return list;
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: list),
                              SizedBox(
                                width: m.spacing(400),
                                child: SingleChildScrollView(
                                  padding: EdgeInsets.all(m.spacing(16)),
                                  child: preview,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UndoIntent extends Intent {
  const _UndoIntent();
}

class _RedoIntent extends Intent {
  const _RedoIntent();
}

String _baseName(AppLocalizations l10n, String base) => switch (base) {
  'dark' => l10n.themeDark,
  'high-contrast' => l10n.themeHighContrast,
  'black' => l10n.themeBlack,
  _ => l10n.themeLight,
};

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.controller,
    required this.onBack,
    required this.onExport,
    required this.onDelete,
  });

  final ThemeEditorController controller;
  final VoidCallback onBack;
  final VoidCallback onExport;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: m.spacing(8),
        vertical: m.spacing(8),
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: c.strokeExtraLight, width: m.borderDefault),
        ),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: m.spacing(8),
        runSpacing: m.spacing(4),
        children: [
          RcIconButton(
            icon: RcDirectionalIcons.arrowBack,
            semanticLabel: l10n.themeEditorBack,
            onPressed: onBack,
          ),
          Semantics(
            header: true,
            child: Text(
              l10n.themeEditorTitle,
              style: t.h4.copyWith(color: c.fontTitlesLabels),
            ),
          ),
          RcIconButton(
            icon: RcDirectionalIcons.undo,
            semanticLabel: l10n.themeEditorUndo,
            onPressed: controller.canUndo ? controller.undo : null,
          ),
          RcIconButton(
            icon: RcIcons.reload,
            semanticLabel: l10n.themeEditorRedo,
            onPressed: controller.canRedo ? controller.redo : null,
          ),
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.small,
            onPressed: onExport,
            child: Text(l10n.themeEditorExport),
          ),
          RcButton(
            variant: RcButtonVariant.secondaryDanger,
            size: RcButtonSize.small,
            onPressed: onDelete,
            child: Text(l10n.themeEditorDelete),
          ),
        ],
      ),
    );
  }
}

/// Pary poniżej progu z ich kontrastem.
class _ContrastWarnings extends StatelessWidget {
  const _ContrastWarnings({required this.issues});

  final List<ThemeContrastIssue> issues;

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final number = NumberFormat('0.0#', l10n.localeName);
    // Opisy par są po polsku (`contrast.dart`); w innych językach nazwa pary.
    String label(RcContrastPair pair) =>
        l10n.localeName == 'pl' ? pair.usage : pair.id;
    return Container(
      padding: EdgeInsets.all(m.spacing(12)),
      decoration: BoxDecoration(
        color: c.statusBackgroundWarning,
        borderRadius: BorderRadius.circular(m.radiusMedium),
      ),
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: m.spacing(4),
          children: [
            Row(
              spacing: m.spacing(8),
              children: [
                Icon(
                  RcIcons.warning,
                  size: m.iconSize,
                  color: c.statusFontOnWarning,
                ),
                Flexible(
                  child: Text(
                    l10n.themeEditorContrastTitle,
                    style: t.p2b.copyWith(color: c.statusFontOnWarning),
                  ),
                ),
              ],
            ),
            for (final issue in issues)
              Text(
                l10n.themeEditorContrastPair(
                  label(issue.pair),
                  number.format(issue.ratio),
                  number.format(issue.pair.kind.threshold),
                ),
                style: t.p2.copyWith(color: c.statusFontOnWarning),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tokeny grupami (zwijane sekcje) pod nagłówkiem [header].
class _TokenList extends StatelessWidget {
  const _TokenList({required this.controller, required this.header});

  final ThemeEditorController controller;
  final List<Widget> header;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    return ListView(
      padding: EdgeInsets.all(m.spacing(16)),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: m.spacing(12),
          children: header,
        ),
        SizedBox(height: m.spacing(12)),
        for (final group in RcTokenGroup.values)
          PreferenceSection(
            title: themeGroupName(l10n, group),
            initiallyExpanded: group == RcTokenGroup.surface,
            children: [
              for (final token in rcThemeTokens)
                if (token.group == group)
                  _TokenRow(controller: controller, token: token),
            ],
          ),
      ],
    );
  }
}

class _TokenRow extends StatelessWidget {
  const _TokenRow({required this.controller, required this.token});

  final ThemeEditorController controller;
  final RcThemeToken token;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final color = controller.color(token);
    final hex = rcColorHex(color);
    final changed = controller.isChanged(token.name);
    final swatch = m.spacing(24);
    return Row(
      spacing: m.spacing(8),
      children: [
        Expanded(
          child: RcTapTarget(
            semanticLabel: [
              l10n.themeEditorColor(token.name, hex),
              if (changed) l10n.themeEditorChanged,
            ].join(', '),
            excludeVisualSemantics: true,
            onTap: () async {
              final picked = await showRcModal<Color>(
                context: context,
                builder: (_) => ColorPickerDialog(
                  title: l10n.themeEditorPickTitle(token.name),
                  initial: color,
                ),
              );
              if (picked != null) controller.setColor(token, picked);
            },
            builder: (context, state) => Container(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: m.spacing(8),
                vertical: m.spacing(6),
              ),
              decoration: BoxDecoration(
                color: state.hovered ? c.surfaceHover : null,
                borderRadius: BorderRadius.circular(m.radiusMedium),
              ),
              child: Row(
                spacing: m.spacing(12),
                children: [
                  Container(
                    width: swatch,
                    height: swatch,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(m.radiusSmall),
                      border: Border.all(
                        color: c.strokeDark,
                        width: m.borderDefault,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      token.name,
                      style: (changed ? t.p2b : t.p2).copyWith(
                        color: c.fontDefault,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(hex, style: t.c1.copyWith(color: c.fontSecondaryInfo)),
                ],
              ),
            ),
          ),
        ),
        // Miejsce przycisku zostaje, więc kolumna wartości się nie przesuwa.
        SizedBox.square(
          dimension: m.iconButtonSize,
          child: changed
              ? RcIconButton(
                  icon: RcDirectionalIcons.undo,
                  semanticLabel: l10n.themeEditorReset(token.name),
                  onPressed: () => controller.reset(token),
                )
              : null,
        ),
      ],
    );
  }
}

/// Wybór koloru bez biblioteki: odcień, nasycenie, jasność, krycie i kod `#RRGGBB(AA)`.
class ColorPickerDialog extends StatefulWidget {
  const ColorPickerDialog({
    required this.title,
    required this.initial,
    super.key,
  });

  final String title;
  final Color initial;

  @override
  State<ColorPickerDialog> createState() => _ColorPickerDialogState();
}

/// Kolor wybrany przez użytkownika w składowych suwaków.
HSVColor _toHsv(Color c) =>
    HSVColor.fromColor(c); // rc-token-ok: kolor użytkownika

class _ColorPickerDialogState extends State<ColorPickerDialog> {
  late HSVColor _hsv = _toHsv(widget.initial);
  late final _hex = TextEditingController(text: rcColorHex(widget.initial));
  String? _hexError;

  Color get _color => _hsv.toColor();

  void _setHsv(HSVColor hsv) => setState(() {
    _hsv = hsv;
    _hexError = null;
    _hex.text = rcColorHex(_color);
  });

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final number = NumberFormat.decimalPattern(l10n.localeName);
    Widget slider(
      String label,
      double value,
      double max,
      String text,
      ValueChanged<double> onChanged,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('$label: $text', style: t.p2m.copyWith(color: c.fontDefault)),
        // Okno nie leży na Material, a suwak go wymaga (bez własnego tła).
        Material(
          type: MaterialType.transparency,
          child: Slider(
            value: value.clamp(0, max),
            max: max,
            label: text,
            semanticFormatterCallback: (_) => text,
            onChanged: onChanged,
          ),
        ),
      ],
    );
    String percent(double v) => '${number.format((v * 100).round())}%';
    return RcModal(
      title: widget.title,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        RcButton(
          onPressed: () => Navigator.of(context).pop(_color),
          child: Text(l10n.themeEditorApply),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: m.spacing(8),
        children: [
          ExcludeSemantics(
            child: Container(
              height: m.spacing(48),
              decoration: BoxDecoration(
                color: _color,
                borderRadius: BorderRadius.circular(m.radiusMedium),
                border: Border.all(color: c.strokeDark, width: m.borderDefault),
              ),
            ),
          ),
          slider(
            l10n.themeEditorHue,
            _hsv.hue,
            360,
            '${number.format(_hsv.hue.round())}°',
            (v) => _setHsv(_hsv.withHue(v)),
          ),
          slider(
            l10n.themeEditorSaturation,
            _hsv.saturation,
            1,
            percent(_hsv.saturation),
            (v) => _setHsv(_hsv.withSaturation(v)),
          ),
          slider(
            l10n.themeEditorBrightness,
            _hsv.value,
            1,
            percent(_hsv.value),
            (v) => _setHsv(_hsv.withValue(v)),
          ),
          slider(
            l10n.themeEditorOpacity,
            _hsv.alpha,
            1,
            percent(_hsv.alpha),
            (v) => _setHsv(_hsv.withAlpha(v)),
          ),
          RcTextField(
            controller: _hex,
            label: l10n.themeEditorHex,
            placeholder: l10n.themeEditorHexHint,
            errorText: _hexError,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (text) {
              final color = rcParseColorHex(text);
              setState(() {
                _hexError = color == null ? l10n.themeEditorHexInvalid : null;
                if (color != null) _hsv = _toHsv(color);
              });
            },
          ),
        ],
      ),
    );
  }
}

/// Przykładowa rozmowa w barwach edytowanego motywu: nawigacja z pokojami, nagłówek,
/// wiadomości z kodem i odnośnikiem, plakietki i przyciski.
class _Preview extends StatelessWidget {
  const _Preview({required this.bundle});

  final RcThemeBundle bundle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final outer = RcMetrics.of(context);
    final outerColors = RcColors.of(context);
    final outerType = RcTypography.of(context);
    // Wymiary jak w aplikacji, kolory z edytowanego motywu.
    final data = buildThemeData(bundle.copyWith(metrics: outer));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: outer.spacing(8),
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.themeEditorPreview,
            style: outerType.p2b.copyWith(color: outerColors.fontTitlesLabels),
          ),
        ),
        Theme(
          data: data,
          child: Builder(
            builder: (context) {
              final c = RcColors.of(context);
              final m = RcMetrics.of(context);
              final t = RcTypography.of(context);
              final nav = RcNavTheme.of(context);
              final code = RcCodeColors.of(context);
              return ClipRRect(
                borderRadius: BorderRadius.circular(m.radiusMedium),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: c.strokeLight,
                      width: m.borderDefault,
                    ),
                    borderRadius: BorderRadius.circular(m.radiusMedium),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ColoredBox(
                        color: nav.surfaceDefault,
                        child: Padding(
                          padding: EdgeInsets.all(m.spacing(8)),
                          child: Row(
                            spacing: m.spacing(8),
                            children: [
                              Icon(
                                RcIcons.hash,
                                size: m.iconSizeSmall,
                                color: nav.fontActive,
                              ),
                              Expanded(
                                child: Text(
                                  l10n.themePreviewRoom,
                                  style: t.p2b.copyWith(color: nav.fontActive),
                                ),
                              ),
                              const RcBadge(
                                label: '3',
                                variant: RcBadgeVariant.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      ColoredBox(
                        color: c.surfaceRoom,
                        child: Padding(
                          padding: EdgeInsets.all(m.spacing(12)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: m.spacing(12),
                            children: [
                              _sample(
                                context,
                                name: 'Anna',
                                time: '10:00',
                                text: l10n.themePreviewFirst,
                              ),
                              _sample(
                                context,
                                name: 'Ewa',
                                time: '10:01',
                                text: l10n.themePreviewSecond,
                              ),
                              Container(
                                padding: EdgeInsets.all(m.spacing(8)),
                                decoration: BoxDecoration(
                                  color: code.background,
                                  borderRadius: BorderRadius.circular(
                                    m.radiusSmall,
                                  ),
                                  border: Border.all(
                                    color: code.border,
                                    width: m.borderDefault,
                                  ),
                                ),
                                child: Text.rich(
                                  TextSpan(
                                    style: t.p2.copyWith(color: code.text),
                                    children: [
                                      TextSpan(
                                        text: 'final ',
                                        style: t.p2.copyWith(
                                          color: code.keyword,
                                        ),
                                      ),
                                      const TextSpan(text: 'x = '),
                                      TextSpan(
                                        text: "'flutchat'",
                                        style: t.p2.copyWith(
                                          color: code.string,
                                        ),
                                      ),
                                      TextSpan(
                                        text: '; // 42',
                                        style: t.p2.copyWith(
                                          color: code.comment,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Wrap(
                                spacing: m.spacing(8),
                                runSpacing: m.spacing(8),
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    l10n.themePreviewLink,
                                    style: t.p2.copyWith(
                                      color: c.fontInfo,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                  RcTag(label: l10n.themePreviewMention),
                                  ExcludeFocus(
                                    child: RcButton(
                                      size: RcButtonSize.small,
                                      onPressed: () {},
                                      child: Text(l10n.themePreviewSend),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sample(
    BuildContext context, {
    required String name,
    required String time,
    required String text,
  }) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(8),
      children: [
        RcAvatar(name: name, size: m.spacing(32)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: name,
                      style: t.p2b.copyWith(color: c.fontTitlesLabels),
                    ),
                    TextSpan(
                      text: '  $time',
                      style: t.c1.copyWith(color: c.fontAnnotation),
                    ),
                  ],
                ),
              ),
              Text(text, style: t.p2.copyWith(color: c.fontDefault)),
            ],
          ),
        ),
      ],
    );
  }
}
