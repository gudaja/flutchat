import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/commands/commands_cubit.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/composer/suggestions.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Komendy slash pola pokoju [room] albo jego wątku [threadId]; null, gdy konto ich nie
/// obsługuje. Uprawnienia komend są z reguł pokoju; [syncCommands] dopasowuje resztę.
CommandsCubit? composerCommands(
  Account account,
  RoomCubit room, {
  String? threadId,
  RoomClock clock = const SystemRoomClock(),
}) {
  final api = account.commands;
  if (api == null) return null;
  return CommandsCubit(
    api: api,
    roomId: room.rid,
    threadId: threadId,
    texts: const CommandTexts('en'),
    hasPermission: (permissions) => permissions.any(room.state.rules.has),
    events: account.realtime.events,
    triggers: account.uiKitTriggers,
    clock: clock,
  )..load();
}

/// Ustawienia serwera i pokoju dla komend. W pokoju E2E komendy działają tylko, gdy serwer
/// pozwala na wiadomości nieszyfrowane (jak web). Bez wczytanych ustawień zaszyfrowany pokój
/// nie wykonuje komend; pokój jeszcze nieznany też nie (mógłby być szyfrowany, a komenda idzie
/// do serwera jawnym tekstem).
void syncCommands(
  CommandsCubit? commands,
  ServerSettings settings,
  RoomEntry? entry,
) {
  if (commands == null || commands.isClosed) return;
  final encrypted = entry?.room?.encrypted ?? false;
  commands
    ..allowUnrecognized = settings.flag('Message_AllowUnrecognizedSlashCommand')
    ..setEnabled(
      enabled:
          entry != null && !encrypted ||
          !settings.flag('E2E_Enable', orElse: true) ||
          settings.flag('E2E_Allow_Unencrypted_Messages'),
    );
}

/// Podpowiedzi komend jako lista nad polem (jak `@` i `#`), z tekstami w języku interfejsu.
SuggestionsState commandSuggestionsState(
  CommandsState state,
  CommandTexts texts, {
  required int selected,
}) {
  String? translated(String? key) =>
      key == null || key.isEmpty ? null : texts.translate(key);
  final items = [
    for (final command in state.suggestions)
      CommandSuggestion(
        command,
        params: translated(command.params),
        description: translated(command.description),
      ),
  ];
  return SuggestionsState(
    trigger: '/',
    query: state.filter ?? '',
    items: items,
    selected: items.isEmpty ? 0 : selected.clamp(0, items.length - 1),
  );
}

/// Pozycje podglądu, które da się wybrać ([CommandPreviewStatus.ready] z wynikami).
List<CommandPreviewItem> commandPreviewItems(CommandPreviewState? preview) =>
    preview?.status == CommandPreviewStatus.ready
    ? preview?.preview?.items ?? const []
    : const [];

/// Podgląd wyników komendy nad polem (`ComposerBoxPopupPreview` oryginału): kafelki obrazów
/// albo tekstów w poziomym rzędzie, zaznaczony z ramką `strokeHighlight`. Kafelki nie biorą
/// fokusu: wybiera się strzałkami i Enter w polu, myszą albo dotykiem.
class CommandPreviewPopup extends StatelessWidget {
  const CommandPreviewPopup({
    required this.preview,
    required this.account,
    required this.texts,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final CommandPreviewState preview;
  final Account account;
  final CommandTexts texts;
  final int selected;
  final ValueChanged<CommandPreviewItem> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final shadows = RcShadows.of(context);
    final items = commandPreviewItems(preview);
    final title = switch (preview.preview?.i18nTitle) {
      final key? when key.isNotEmpty => texts.translate(key),
      _ => '/${preview.command}',
    };
    final note = switch (preview.status) {
      CommandPreviewStatus.loading when items.isEmpty =>
        l10n.commandPreviewLoading,
      CommandPreviewStatus.failed => l10n.commandPreviewFailed,
      CommandPreviewStatus.ready when items.isEmpty => l10n.commandNoPreview,
      _ => null,
    };
    final border = Border.all(
      color: shadows.elevationBorder,
      width: m.borderDefault,
    );
    final side = m.commandPreviewItem;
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
              if (note != null)
                Padding(
                  padding: EdgeInsets.all(m.spacing(12)),
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      note,
                      style: t.p2.copyWith(
                        color: preview.status == CommandPreviewStatus.failed
                            ? c.fontDanger
                            : c.fontSecondaryInfo,
                      ),
                    ),
                  ),
                )
              else
                SizedBox(
                  height: side + m.spacing(16),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.all(m.spacing(8)),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => SizedBox(width: m.spacing(8)),
                    itemBuilder: (context, index) => _PreviewTile(
                      item: items[index],
                      account: account,
                      selected: index == selected,
                      onTap: () => onSelected(items[index]),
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

class _PreviewTile extends StatelessWidget {
  const _PreviewTile({
    required this.item,
    required this.account,
    required this.selected,
    required this.onTap,
  });

  final CommandPreviewItem item;
  final Account account;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final image = item.type == CommandPreviewType.image
        ? account.media.attachmentImage(item.value)
        : null;
    final Widget content = image != null
        ? Image(
            image: image,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (context, error, stack) =>
                Icon(RcIcons.image, color: c.fontSecondaryInfo),
          )
        : Padding(
            padding: EdgeInsets.all(m.spacing(4)),
            child: Center(
              child: Text(
                item.value,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: t.c1.copyWith(color: c.fontDefault),
              ),
            ),
          );
    return Semantics(
      button: true,
      selected: selected,
      label: item.value,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ExcludeSemantics(
            child: Container(
              width: m.commandPreviewItem,
              height: m.commandPreviewItem,
              clipBehavior: Clip.antiAlias,
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(m.radiusMedium),
                border: Border.all(
                  color: selected ? c.strokeHighlight : c.strokeExtraLight,
                  width: selected ? m.borderMedium : m.borderDefault,
                ),
              ),
              decoration: BoxDecoration(
                color: c.surfaceNeutral,
                borderRadius: BorderRadius.circular(m.radiusMedium),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
