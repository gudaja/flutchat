import 'package:flutchat/src/app/account_services.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/notifications/app_notifications.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/preferences/app_lock_section.dart';
import 'package:flutchat/src/preferences/appearance_sync.dart';
import 'package:flutchat/src/preferences/database_encryption_section.dart';
import 'package:flutchat/src/preferences/media_download_section.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/preferences/preferences_cubit.dart';
import 'package:flutchat/src/preferences/theme_editor_controller.dart';
import 'package:flutchat/src/preferences/theme_editor_page.dart';
import 'package:flutchat/src/server/tls/certificates_section.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Dźwięki Rocket.Chat do wyboru (`CustomSounds` w kliencie web, bez dźwięków połączeń).
const notificationSounds = [
  'chime',
  'door',
  'beep',
  'chelle',
  'ding',
  'droplet',
  'highbell',
  'seasons',
];

/// Czas bezczynności do „zaraz wracam”, w sekundach.
const idleLimits = [60, 300, 600, 900, 1800, 3600];

/// Strona preferencji konta (`/konto/preferencje`), jak „Preferences” oryginału: sekcje
/// wyglądu, języka, statusu, wiadomości, powiadomień, dźwięku i listy pokoi. Każda zmiana
/// działa od razu; preferencje konta trafiają na serwer, ustawienia urządzenia zostają tu.
class PreferencesPage extends StatelessWidget {
  const PreferencesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    if (account == null) return const SizedBox.shrink();
    return BlocProvider(
      key: ObjectKey(account),
      create: (_) => PreferencesCubit(account.preferences),
      child: const _PreferencesView(),
    );
  }
}

class _PreferencesView extends StatelessWidget {
  const _PreferencesView();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final failure = context.select<PreferencesCubit, bool>(
      (cubit) => cubit.state.failure != null,
    );
    return Material(
      color: c.surfaceRoom,
      child: FocusTraversalGroup(
        child: ListView(
          padding: EdgeInsets.all(m.spacing(24)),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: m.spacing(600)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Osobny węzeł: bez niego nagłówek i etykiety pól pod nim łączą się w jeden.
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        l10n.preferencesTitle,
                        style: t.h1.copyWith(color: c.fontTitlesLabels),
                      ),
                    ),
                    SizedBox(height: m.spacing(16)),
                    if (failure)
                      Semantics(
                        container: true,
                        liveRegion: true,
                        child: Text(
                          l10n.preferencesSaveFailed,
                          style: t.p2.copyWith(color: c.fontDanger),
                        ),
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: c.strokeExtraLight,
                            width: m.borderDefault,
                          ),
                        ),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _AppearanceSection(),
                          _LanguageSection(),
                          _PresenceSection(),
                          _MessagesSection(),
                          MediaDownloadSection(),
                          _NotificationsSection(),
                          _SoundSection(),
                          _SidebarSection(),
                          AppLockSection(),
                          DatabaseEncryptionSection(),
                          CertificatesSection(),
                        ],
                      ),
                    ),
                    SizedBox(height: m.spacing(16)),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: RcButton(
                        variant: RcButtonVariant.secondary,
                        size: RcButtonSize.medium,
                        onPressed: () => GoRouter.of(context).go(Routes.about),
                        child: Text(l10n.aboutTitle),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

UserPreferences _watch(BuildContext context) =>
    context.select<PreferencesCubit, UserPreferences>(
      (cubit) => cubit.state.preferences,
    );

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = context.watch<SettingsCubit>().state;
    final preferences = _watch(context);
    final cubit = context.read<PreferencesCubit>();
    final appearance = AccountServicesScope.maybeOf(context)?.appearance;
    final local = context.read<SettingsCubit>();
    return PreferenceSection(
      title: l10n.preferencesAppearance,
      initiallyExpanded: true,
      children: [
        _ThemeChoice(
          settings: settings,
          onChanged: (mode) async {
            await (appearance != null
                ? appearance.setThemeMode(mode)
                : local.setThemeMode(mode));
            await local.selectCustomTheme(null);
          },
          onCustom: local.selectCustomTheme,
        ),
        PreferenceSelect<double>(
          label: l10n.preferencesFontSize,
          value: settings.fontScale,
          options: [
            for (final scale in fontScales)
              (
                scale,
                '${NumberFormat.decimalPattern(l10n.localeName).format(scale * 100)}%',
              ),
          ],
          onChanged: (scale) => appearance != null
              ? appearance.setFontScale(scale)
              : local.setFontScale(scale),
        ),
        PreferenceSelect<SidebarViewMode>(
          label: l10n.preferencesDensity,
          value: preferences.viewMode,
          options: [
            (SidebarViewMode.extended, l10n.preferencesDensityExtended),
            (SidebarViewMode.medium, l10n.preferencesDensityMedium),
            (SidebarViewMode.condensed, l10n.preferencesDensityCondensed),
          ],
          onChanged: cubit.setViewMode,
        ),
        PreferenceToggle(
          label: l10n.preferencesSidebarAvatars,
          value: preferences.sidebarDisplayAvatar,
          onChanged: (value) => cubit.setSidebarDisplayAvatar(enabled: value),
        ),
      ],
    );
  }
}

/// Nazwa motywu w języku interfejsu.
String themeName(AppLocalizations l10n, AppThemeMode mode) => switch (mode) {
  AppThemeMode.system => l10n.themeSystem,
  AppThemeMode.light => l10n.themeLight,
  AppThemeMode.dark => l10n.themeDark,
  AppThemeMode.highContrast => l10n.themeHighContrast,
  AppThemeMode.black => l10n.themeBlack,
};

/// Wybór motywu: karty z podglądem w barwach motywu; wybór działa od razu w całej aplikacji.
/// Za wbudowanymi motywy własne (THM-03) i przyciski: nowy (kopia widocznego motywu),
/// import pliku i edycja wybranego.
class _ThemeChoice extends StatefulWidget {
  const _ThemeChoice({
    required this.settings,
    required this.onChanged,
    required this.onCustom,
  });

  final AppSettings settings;
  final ValueChanged<AppThemeMode> onChanged;
  final ValueChanged<String> onCustom;

  @override
  State<_ThemeChoice> createState() => _ThemeChoiceState();
}

class _ThemeChoiceState extends State<_ThemeChoice> {
  /// Wynik importu (sukces albo zrozumiały błąd).
  String? _status;
  bool _statusError = false;

  bool get _dark => MediaQuery.platformBrightnessOf(context) == Brightness.dark;

  /// Nowy motyw: kopia wybranego motywu własnego albo widocznego wbudowanego.
  Future<void> _create() async {
    final l10n = context.l10n;
    final settings = widget.settings;
    final active = settings.activeCustomTheme;
    final base =
        active?.base ?? previewTheme(settings.themeMode, systemDark: _dark).id;
    final theme = RcCustomTheme(
      id: newCustomThemeId(),
      name: _copyName(
        l10n,
        active?.name ?? themeName(l10n, settings.themeMode),
      ),
      base: base,
      colors: active?.colors ?? const {},
    );
    await _edit(theme, select: true);
  }

  String _copyName(AppLocalizations l10n, String name) {
    final copy = l10n.themeCustomCopyName(name);
    return copy.length <= rcThemeNameMaxLength
        ? copy
        : copy.substring(0, rcThemeNameMaxLength).trim();
  }

  Future<void> _edit(RcCustomTheme theme, {bool select = false}) async {
    final settings = context.read<SettingsCubit>();
    final files = ThemeFilesScope.of(context);
    if (select) {
      await settings.saveCustomTheme(theme);
      widget.onCustom(theme.id);
    }
    if (!mounted) return;
    await openThemeEditor(context, theme, files: files);
  }

  Future<void> _import() async {
    final l10n = context.l10n;
    final settings = context.read<SettingsCubit>();
    final files = ThemeFilesScope.of(context);
    String status;
    var error = true;
    try {
      final bytes = await files.pick(maxBytes: rcThemeFileMaxBytes);
      if (bytes == null) return;
      final theme = RcCustomTheme.decode(bytes, id: newCustomThemeId());
      await settings.saveCustomTheme(theme);
      widget.onCustom(theme.id);
      status = l10n.themeImported(theme.name);
      error = false;
    } on RcThemeFileException catch (e) {
      status = '${l10n.themeImportFailedTitle}. ${themeFileErrorText(l10n, e)}';
    } on Exception {
      status = '${l10n.themeImportFailedTitle}. ${l10n.themeImportReadFailed}';
    }
    if (!mounted) return;
    setState(() {
      _status = status;
      _statusError = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final settings = widget.settings;
    final active = settings.activeCustomTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.settingsTheme,
          style: t.p2m.copyWith(color: c.fontTitlesLabels),
        ),
        SizedBox(height: m.fieldLabelGap),
        Semantics(
          container: true,
          label: l10n.settingsTheme,
          child: Wrap(
            spacing: m.spacing(12),
            runSpacing: m.spacing(12),
            children: [
              for (final mode in AppThemeMode.values)
                _ThemeCard(
                  name: themeName(l10n, mode),
                  preview: previewTheme(mode, systemDark: _dark),
                  selected: active == null && mode == settings.themeMode,
                  onTap: () => widget.onChanged(mode),
                ),
              for (final theme in settings.customThemes)
                _ThemeCard(
                  name: theme.name,
                  preview: RcThemes.custom(theme),
                  selected: active?.id == theme.id,
                  onTap: () => widget.onCustom(theme.id),
                ),
            ],
          ),
        ),
        SizedBox(height: m.spacing(12)),
        Wrap(
          spacing: m.spacing(8),
          runSpacing: m.spacing(8),
          children: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: _create,
              child: Text(l10n.themeCustomNew),
            ),
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: _import,
              child: Text(l10n.themeCustomImport),
            ),
            if (active != null)
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: () => _edit(active),
                child: Text(l10n.themeCustomEdit),
              ),
          ],
        ),
        if (_status case final status?) ...[
          SizedBox(height: m.spacing(8)),
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              status,
              style: t.p2.copyWith(
                color: _statusError ? c.fontDanger : c.fontDefault,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Motyw do podglądu wyboru; systemowy według jasności systemu.
@visibleForTesting
RcThemeBundle previewTheme(AppThemeMode mode, {required bool systemDark}) =>
    switch (mode) {
      AppThemeMode.system => systemDark ? RcThemes.dark() : RcThemes.light(),
      AppThemeMode.light => RcThemes.light(),
      AppThemeMode.dark => RcThemes.dark(),
      AppThemeMode.highContrast => RcThemes.highContrast(),
      AppThemeMode.black => RcThemes.black(),
    };

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.name,
    required this.preview,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final RcThemeBundle preview;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final p = preview.colors;
    final nav = preview.nav.colors;
    final width = m.spacing(112);
    final line = m.spacing(6);
    Widget bar(Color color, double widthFactor) => FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        height: line,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(m.radiusSmall),
        ),
      ),
    );
    // Jeden węzeł jak przycisk opcji: wybór jednego z motywów.
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: RcTapTarget(
          onTap: onTap,
          semanticLabel: name,
          selected: selected,
          excludeVisualSemantics: true,
          builder: (context, state) => Container(
            width: width,
            padding: EdgeInsets.all(m.spacing(4)),
            decoration: BoxDecoration(
              color: state.hovered ? c.surfaceHover : null,
              borderRadius: BorderRadius.circular(m.radiusMedium),
              border: Border.all(
                color: selected || state.focused
                    ? c.strokeHighlight
                    : c.strokeLight,
                width: selected || state.focused
                    ? m.focusRingWidth
                    : m.borderDefault,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(m.radiusSmall),
                  child: SizedBox(
                    height: m.spacing(64),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ColoredBox(
                          color: nav.surfaceSidebar,
                          child: SizedBox(height: m.spacing(12)),
                        ),
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                width: m.spacing(28),
                                color: nav.surfaceSidebar,
                                padding: EdgeInsets.all(m.spacing(4)),
                                child: Column(
                                  children: [
                                    bar(nav.fontDefault, 1),
                                    SizedBox(height: line),
                                    bar(nav.fontHint, 1),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  color: p.surfaceRoom,
                                  padding: EdgeInsets.all(m.spacing(6)),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      bar(p.fontTitlesLabels, 0.5),
                                      SizedBox(height: line / 2),
                                      bar(p.fontDefault, 0.9),
                                      SizedBox(height: line),
                                      bar(p.strokeHighlight, 0.4),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: m.spacing(4)),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: t.c1.copyWith(color: c.fontDefault),
                      ),
                    ),
                    if (selected)
                      Icon(
                        RcIcons.check,
                        size: m.iconSizeSmall,
                        color: c.fontInfo,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LanguageSection extends StatelessWidget {
  const _LanguageSection();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = context.watch<SettingsCubit>();
    return PreferenceSection(
      title: l10n.settingsLanguage,
      children: [
        PreferenceSelect<String>(
          label: l10n.settingsLanguage,
          value: settings.state.languageCode ?? '',
          options: [
            ('', l10n.languageSystem),
            ('pl', l10n.languagePolish),
            ('en', l10n.languageEnglish),
          ],
          onChanged: (code) => settings.setLanguage(code.isEmpty ? null : code),
        ),
      ],
    );
  }
}

class _PresenceSection extends StatelessWidget {
  const _PresenceSection();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final preferences = _watch(context);
    final cubit = context.read<PreferencesCubit>();
    final limit = preferences.idleTimeLimit.inSeconds;
    return PreferenceSection(
      title: l10n.preferencesPresence,
      children: [
        PreferenceToggle(
          label: l10n.preferencesAutoAway,
          value: preferences.enableAutoAway,
          onChanged: (value) =>
              cubit.update({PreferenceKeys.enableAutoAway: value}),
        ),
        PreferenceSelect<int>(
          label: l10n.preferencesIdleTime,
          value: limit,
          options: [
            for (final seconds in {...idleLimits, limit}.toList()..sort())
              (seconds, l10n.preferencesMinutes(seconds ~/ 60)),
          ],
          onChanged: preferences.enableAutoAway
              ? (seconds) =>
                    cubit.update({PreferenceKeys.idleTimeLimit: seconds})
              : null,
        ),
      ],
    );
  }
}

class _MessagesSection extends StatelessWidget {
  const _MessagesSection();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = _watch(context);
    final cubit = context.read<PreferencesCubit>();
    PreferenceToggle toggle(String label, String key, bool value) =>
        PreferenceToggle(
          label: label,
          value: value,
          onChanged: (enabled) => cubit.update({key: enabled}),
        );
    return PreferenceSection(
      title: l10n.preferencesMessages,
      children: [
        PreferenceSelect<ClockMode>(
          label: l10n.preferencesClock,
          value: p.clockMode,
          options: [
            (ClockMode.byServer, l10n.preferencesByServer),
            (ClockMode.h12, l10n.preferencesClock12),
            (ClockMode.h24, l10n.preferencesClock24),
          ],
          onChanged: cubit.setClockMode,
        ),
        PreferenceSelect<SendOnEnter>(
          label: l10n.preferencesEnter,
          value: p.sendOnEnter,
          options: [
            (SendOnEnter.normal, l10n.preferencesEnterNormal),
            (SendOnEnter.alternative, l10n.preferencesEnterAlternative),
            (SendOnEnter.desktop, l10n.preferencesEnterDesktop),
          ],
          onChanged: cubit.setSendOnEnter,
        ),
        PreferenceSelect<ThreadToChannel>(
          label: l10n.preferencesThreadToChannel,
          value: p.alsoSendThreadToChannel,
          options: [
            (ThreadToChannel.byDefault, l10n.preferencesThreadToChannelDefault),
            (ThreadToChannel.always, l10n.preferencesThreadToChannelAlways),
            (ThreadToChannel.never, l10n.preferencesThreadToChannelNever),
          ],
          onChanged: cubit.setAlsoSendThreadToChannel,
        ),
        toggle(
          l10n.preferencesDisplayAvatars,
          PreferenceKeys.displayAvatars,
          p.displayAvatars,
        ),
        toggle(
          l10n.preferencesHideUsernames,
          PreferenceKeys.hideUsernames,
          p.hideUsernames,
        ),
        toggle(
          l10n.preferencesHideRoles,
          PreferenceKeys.hideRoles,
          p.hideRoles,
        ),
        toggle(
          l10n.preferencesUseEmojis,
          PreferenceKeys.useEmojis,
          p.useEmojis,
        ),
        toggle(
          l10n.preferencesAsciiEmoji,
          PreferenceKeys.convertAsciiEmoji,
          p.convertAsciiEmoji,
        ),
        toggle(
          l10n.preferencesAutoImageLoad,
          PreferenceKeys.autoImageLoad,
          p.autoImageLoad,
        ),
        toggle(
          l10n.preferencesCollapseMedia,
          PreferenceKeys.collapseMediaByDefault,
          p.collapseMediaByDefault,
        ),
      ],
    );
  }
}

List<(NotificationLevel, String)> _levels(
  AppLocalizations l10n, {
  bool all = true,
}) => [
  (NotificationLevel.byDefault, l10n.preferencesByServer),
  if (all) (NotificationLevel.all, l10n.preferencesLevelAll),
  (NotificationLevel.mentions, l10n.preferencesLevelMentions),
  (NotificationLevel.nothing, l10n.preferencesLevelNothing),
];

class _NotificationsSection extends StatelessWidget {
  const _NotificationsSection();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final p = _watch(context);
    final cubit = context.read<PreferencesCubit>();
    final notifications = AccountServicesScope.maybeOf(context)?.notifications;
    return PreferenceSection(
      title: l10n.preferencesNotifications,
      children: [
        PreferenceSelect<NotificationLevel>(
          label: l10n.preferencesDesktopLevel,
          value: p.desktopNotifications,
          options: _levels(l10n),
          onChanged: cubit.setDesktopNotifications,
        ),
        PreferenceSelect<NotificationLevel>(
          label: l10n.preferencesPushLevel,
          value: p.pushNotifications,
          options: _levels(l10n),
          onChanged: cubit.setPushNotifications,
        ),
        PreferenceSelect<NotificationLevel>(
          label: l10n.preferencesEmailLevel,
          value: p.emailNotifications,
          options: [
            for (final level in _levels(l10n, all: false))
              if (level.$1 != NotificationLevel.byDefault ||
                  p.emailNotifications == NotificationLevel.byDefault)
                level,
          ],
          onChanged: (level) {
            // Serwer nie przyjmuje pustej wartości, więc „domyślnie” nie da się wybrać.
            if (level != NotificationLevel.byDefault) {
              cubit.setEmailNotifications(level);
            }
          },
        ),
        PreferenceToggle(
          label: l10n.preferencesUnreadAlert,
          value: p.unreadAlert,
          onChanged: (value) => cubit.setUnreadAlert(enabled: value),
        ),
        PreferenceToggle(
          label: l10n.preferencesMuteFocused,
          value: p.muteFocusedConversations,
          onChanged: (value) =>
              cubit.setMuteFocusedConversations(enabled: value),
        ),
        if (notifications != null) ...[
          Semantics(
            container: true,
            header: true,
            child: Text(
              l10n.preferencesThisDevice,
              style: t.h5.copyWith(color: c.fontTitlesLabels),
            ),
          ),
          _DeviceNotifications(notifications: notifications),
        ],
      ],
    );
  }
}

class _DeviceNotifications extends StatelessWidget {
  const _DeviceNotifications({required this.notifications});

  final AppNotifications notifications;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final settings = notifications.settings;
    final hub = notifications.hub;
    final shell = notifications.shell;
    return ListenableBuilder(
      listenable: Listenable.merge([
        settings.options,
        settings.closeToTray,
        hub.permission,
      ]),
      builder: (context, _) {
        final options = settings.options.value;
        final permission = hub.permission.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (permission != NotificationPermission.granted) ...[
              switch (permission) {
                NotificationPermission.notDetermined => Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: RcButton(
                    variant: RcButtonVariant.secondary,
                    size: RcButtonSize.medium,
                    onPressed: () => hub.requestPermission(userInitiated: true),
                    child: Text(l10n.preferencesEnableNotifications),
                  ),
                ),
                _ => Text(
                  permission == NotificationPermission.denied
                      ? l10n.preferencesNotificationsDenied
                      : l10n.preferencesNotificationsUnavailable,
                  style: t.p2.copyWith(color: c.fontHint),
                ),
              },
              SizedBox(height: m.spacing(16)),
            ],
            PreferenceToggle(
              label: l10n.preferencesSystemNotifications,
              value: options.systemNotifications,
              onChanged: (value) => settings.setOptions(
                options.copyWith(systemNotifications: value),
              ),
            ),
            SizedBox(height: m.spacing(16)),
            PreferenceToggle(
              label: l10n.preferencesHideContent,
              value: options.hideContent,
              onChanged: (value) =>
                  settings.setOptions(options.copyWith(hideContent: value)),
            ),
            SizedBox(height: m.spacing(16)),
            PreferenceToggle(
              label: l10n.preferencesDeviceSound,
              value: options.sound,
              onChanged: (value) =>
                  settings.setOptions(options.copyWith(sound: value)),
            ),
            if (shell != null && shell.hasTray) ...[
              SizedBox(height: m.spacing(16)),
              PreferenceToggle(
                label: l10n.preferencesCloseToTray,
                value: settings.closeToTray.value,
                onChanged: settings.setCloseToTray,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SoundSection extends StatelessWidget {
  const _SoundSection();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final p = _watch(context);
    final cubit = context.read<PreferencesCubit>();
    final sounds = [
      ('none', l10n.preferencesSoundNone),
      for (final sound in notificationSounds) (sound, sound),
    ];
    return PreferenceSection(
      title: l10n.preferencesSound,
      children: [
        PreferenceSelect<String>(
          label: l10n.preferencesNewMessageSound,
          value: p.newMessageSound ?? 'chime',
          options: sounds,
          onChanged: cubit.setNewMessageSound,
        ),
        PreferenceSelect<String>(
          label: l10n.preferencesNewRoomSound,
          value: p.newRoomSound ?? 'door',
          options: sounds,
          onChanged: cubit.setNewRoomSound,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: Text(
                l10n.preferencesVolume,
                style: RcTypography.of(context).p2m
                    .copyWith(color: c.fontTitlesLabels),
              ),
            ),
            _VolumeSlider(
              value: p.notificationsVolume,
              label: l10n.preferencesVolume,
              onChanged: cubit.setNotificationsVolume,
            ),
          ],
        ),
      ],
    );
  }
}

/// Głośność 0–100: suwak zapisuje dopiero po puszczeniu.
class _VolumeSlider extends StatefulWidget {
  const _VolumeSlider({
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final int value;
  final String label;
  final ValueChanged<int> onChanged;

  @override
  State<_VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends State<_VolumeSlider> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final value = _dragging ?? widget.value.toDouble();
    return Slider(
      value: value,
      max: 100,
      divisions: 20,
      label: '${value.round()}%',
      semanticFormatterCallback: (v) => '${widget.label}: ${v.round()}%',
      activeColor: c.strokeHighlight,
      inactiveColor: c.strokeLight,
      onChanged: (v) => setState(() => _dragging = v),
      onChangeEnd: (v) {
        setState(() => _dragging = null);
        widget.onChanged(v.round());
      },
    );
  }
}

class _SidebarSection extends StatelessWidget {
  const _SidebarSection();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = _watch(context);
    final cubit = context.read<PreferencesCubit>();
    return PreferenceSection(
      title: l10n.preferencesSidebar,
      children: [
        PreferenceSelect<RoomSortBy>(
          label: l10n.roomsSortBy,
          value: p.sortBy,
          options: [
            (RoomSortBy.activity, l10n.roomsSortActivity),
            (RoomSortBy.alphabetical, l10n.roomsSortName),
          ],
          onChanged: cubit.setSortBy,
        ),
        PreferenceToggle(
          label: l10n.roomsGroupByUnread,
          value: p.showUnread,
          onChanged: (value) => cubit.setShowUnread(enabled: value),
        ),
        PreferenceToggle(
          label: l10n.roomsGroupByFavorites,
          value: p.showFavorites,
          onChanged: (value) => cubit.setShowFavorites(enabled: value),
        ),
        PreferenceToggle(
          label: l10n.roomsGroupByType,
          value: p.groupByType,
          onChanged: (value) => cubit.setGroupByType(enabled: value),
        ),
      ],
    );
  }
}
