import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Strony konta w kolejności nawigacji oryginału (`account/sidebarItems.tsx`).
enum AccountPage {
  profile(Routes.profile),
  preferences(Routes.preferences),
  security(Routes.security),

  /// Historia na tym urządzeniu (ARC-01, ARC-02); tylko przy koncie z archiwum.
  history(Routes.deviceHistory);

  const AccountPage(this.path);

  final String path;

  static AccountPage? of(String path) =>
      values.where((page) => page.path == path).firstOrNull;

  /// Czy serwer pokazuje stronę: profil przy `Accounts_AllowUserProfileChange`, bezpieczeństwo
  /// przy 2FA, E2EE albo zmianie hasła.
  bool visible(ServerSettings settings) => switch (this) {
    profile => settings.flag('Accounts_AllowUserProfileChange', orElse: true),
    preferences || history => true,
    security =>
      settings.flag('Accounts_TwoFactorAuthentication_Enabled', orElse: true) ||
          settings.flag('E2E_Enable') ||
          settings.flag('Accounts_AllowPasswordChange', orElse: true),
  };

  String label(AppLocalizations l10n) => switch (this) {
    profile => l10n.accountProfile,
    preferences => l10n.preferencesTitle,
    security => l10n.accountSecurity,
    history => l10n.deviceHistoryTitle,
  };

  IconData get icon => switch (this) {
    profile => RcIcons.user,
    preferences => RcIcons.customize,
    security => RcIcons.lock,
    history => RcIcons.history,
  };
}

/// Panel „Konto” w miejscu listy pokoi (`AccountSidebar`): nagłówek z zamknięciem i strony.
///
/// W oryginale ten panel ma paletę treści (w jasnym motywie jest jasny), a nie ciemną paletę
/// listy pokoi, więc [theme] to motyw treści spoza panelu nawigacji.
class AccountNav extends StatelessWidget {
  const AccountNav({
    required this.current,
    required this.settings,
    required this.theme,
    required this.onOpen,
    required this.onClose,
    this.history = false,
    super.key,
  });

  final AccountPage? current;

  /// Konto ma lokalne archiwum: strona [AccountPage.history] jest na liście.
  final bool history;
  final ServerSettings settings;
  final ThemeData theme;
  final ValueChanged<AccountPage> onOpen;
  final VoidCallback onClose;

  static final _themes = Expando<ThemeData>('AccountNav');

  /// [content] z kolorami nawigacji z palety treści: z nich korzystają wiersze [RcRoomTile].
  static ThemeData _themeOf(ThemeData content) => _themes[content] ??= () {
    final colors = content.extension<RcColors>()!;
    return content.copyWith(
      extensions: [
        ...content.extensions.values.where((e) => e is! RcNavTheme),
        RcNavTheme.fromPalette(
          colors,
          brightness: content.brightness,
        ).copyWith(components: content.extension<RcComponentColors>()),
      ],
    );
  }();

  @override
  Widget build(BuildContext context) => Theme(
    data: _themeOf(theme),
    child: Builder(builder: _panel),
  );

  Widget _panel(BuildContext context) {
    final l10n = context.l10n;
    final nav = RcNavTheme.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return ColoredBox(
      color: nav.surfaceDefault,
      child: SafeArea(
        right: false,
        child: FocusTraversalGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  m.spacing(24),
                  m.spacing(16),
                  m.spacing(16),
                  m.spacing(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.accountTitle,
                          style: t.h4.copyWith(color: nav.fontActive),
                        ),
                      ),
                    ),
                    RcIconButton(
                      icon: RcIcons.cross,
                      semanticLabel: l10n.close,
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final page in AccountPage.values)
                      if ((page.visible(settings) &&
                              (history || page != AccountPage.history)) ||
                          page == current)
                        RcRoomTile(
                          title: page.label(l10n),
                          icon: page.icon,
                          selected: page == current,
                          onTap: () => onOpen(page),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pytanie o niezapisane zmiany przed wyjściem ze strony konta. Strona zgłasza, czy ma zmiany
/// ([attach]), a trasa woła [confirmLeave] w `GoRoute.onExit` (także przy `go` z menu).
class AccountLeaveGuard {
  bool Function()? _dirty;

  /// Strona z formularzem przez cały czas życia; zwraca funkcję odłączenia.
  VoidCallback attach(bool Function() dirty) {
    _dirty = dirty;
    return () {
      if (identical(_dirty, dirty)) _dirty = null;
    };
  }

  /// Prawda: wolno wyjść (brak zmian albo użytkownik je odrzucił).
  Future<bool> confirmLeave(BuildContext context) async {
    if (!(_dirty?.call() ?? false)) return true;
    final discard = await showRcModal<bool>(
      context: context,
      builder: (context) {
        final l10n = context.l10n;
        return RcModal(
          title: l10n.accountUnsavedTitle,
          closeLabel: l10n.close,
          actions: [
            RcButton(
              variant: RcButtonVariant.secondary,
              autofocus: true,
              size: RcButtonSize.medium,
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.accountUnsavedStay),
            ),
            RcButton(
              variant: RcButtonVariant.danger,
              size: RcButtonSize.medium,
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.accountUnsavedDiscard),
            ),
          ],
          child: Text(l10n.accountUnsavedBody),
        );
      },
    );
    return discard ?? false;
  }
}

/// Układ strony konta jak `Page` oryginału: tytuł h1, przewijana kolumna treści i stopka
/// z przyciskami, gdy strona ma zmiany do zapisania.
class AccountPageFrame extends StatelessWidget {
  const AccountPageFrame({
    required this.title,
    required this.children,
    this.footer,
    super.key,
  });

  final String title;
  final List<Widget> children;

  /// Przyciski „Anuluj” i „Zapisz” (pokazywane przy niezapisanych zmianach).
  final List<Widget>? footer;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final footer = this.footer;
    return Material(
      color: c.surfaceRoom,
      child: FocusTraversalGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.all(m.spacing(24)),
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: t.h1.copyWith(color: c.fontTitlesLabels),
                    ),
                  ),
                  SizedBox(height: m.spacing(24)),
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: m.spacing(600)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (footer != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: c.strokeExtraLight,
                      width: m.borderDefault,
                    ),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: m.spacing(24),
                    vertical: m.spacing(16),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: m.spacing(8),
                    runSpacing: m.spacing(8),
                    children: footer,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Grupa pól oddzielona linią od następnej (`Divider` w formularzu oryginału).
class AccountDivider extends StatelessWidget {
  const AccountDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: m.spacing(24)),
      child: const RcDivider(),
    );
  }
}

/// Pole formularza z wartością ze stanu cubitu: tekst zmienia się z zewnątrz tylko wtedy,
/// gdy stan go zmienił (wczytanie profilu, odrzucenie zmian), więc kursor nie skacze.
class SyncedText extends StatefulWidget {
  const SyncedText({required this.value, required this.builder, super.key});

  final String value;
  final Widget Function(BuildContext context, TextEditingController controller)
  builder;

  @override
  State<SyncedText> createState() => _SyncedTextState();
}

class _SyncedTextState extends State<SyncedText> {
  late final _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(SyncedText old) {
    super.didUpdateWidget(old);
    if (widget.value != _controller.text) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}
