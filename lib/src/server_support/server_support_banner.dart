import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/external_login/external_login_factory.dart';
import 'package:flutchat/src/server_support/server_support_cubit.dart';
import 'package:flutchat/src/server_support/supported_versions.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Otwiera adres z komunikatu serwera poza aplikacją.
typedef SupportLinkLauncher = Future<bool> Function(Uri url);

Future<bool> _launchExternal(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Ostrzeżenie o wersji serwera (KS-12) nad listą pokoi: kończące się wsparcie albo wersja
/// niewspierana. Tekst z podpisanej listy wersji (w języku aplikacji), inaczej własny;
/// komunikaty z rolami (np. tylko `admin`) widzi tylko użytkownik z taką rolą. Link tylko
/// `http`/`https`. Zawsze da się je zamknąć, nigdy nie blokuje: zamknięte wraca po dobie
/// ([SupportNoticeMemory], także po ponownym uruchomieniu) albo od razu, gdy wsparcie się
/// skończy. Otwarta aplikacja sprawdza serwer ponownie co dobę.
///
/// Klienta `/api/info` bierze z [ExternalLoginFactory]; bez niej (testy innych ekranów)
/// nic nie sprawdza.
class ServerSupportBanner extends StatefulWidget {
  const ServerSupportBanner({
    required this.account,
    this.checker,
    this.memory,
    this.clock,
    this.launch = _launchExternal,
    super.key,
  });

  final Account account;

  /// Null: sprawdzanie klientem z [ExternalLoginFactory] (testy podają własne).
  final ServerSupportChecker? checker;

  /// Null: ustawienia urządzenia ([SettingsCubit]), bez nich pamięć procesu.
  final SupportNoticeMemory? memory;

  /// Zegar urządzenia do przerwy po zamknięciu; null: [DateTime.now].
  final DateTime Function()? clock;
  final SupportLinkLauncher launch;

  @override
  State<ServerSupportBanner> createState() => _ServerSupportBannerState();
}

/// Zapas bez magazynu ustawień: zamknięcie pamiętane do końca procesu.
final _processMemory = MemorySupportNoticeMemory();

/// Co ile otwarta aplikacja sprawdza serwer ponownie.
const supportRecheckInterval = Duration(days: 1);

class _ServerSupportBannerState extends State<ServerSupportBanner> {
  ServerSupportCubit? _cubit;
  Timer? _recheck;
  late final SupportNoticeMemory _memory =
      widget.memory ??
      switch (context.read<SettingsCubit?>()) {
        final SettingsCubit settings => SettingsSupportNoticeMemory(settings),
        null => _processMemory,
      };

  /// Zamknięte w tej chwili (zapis do pamięci bywa asynchroniczny).
  VersionSupportStatus? _dismissed;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  String get _server => widget.account.session.baseUrl.toString();

  @override
  void initState() {
    super.initState();
    final factory = context.read<ExternalLoginFactory?>();
    final checker =
        widget.checker ??
        (factory == null
            ? null
            : ServerSupportChecker(api: factory.publicApi()));
    if (checker != null) {
      _cubit = ServerSupportCubit(checker);
      _check();
      _recheck = Timer.periodic(
        supportRecheckInterval,
        (_) => _check(keep: true),
      );
    }
  }

  @override
  void didUpdateWidget(ServerSupportBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.account, widget.account)) {
      _dismissed = null;
      _check();
    }
  }

  @override
  void dispose() {
    _recheck?.cancel();
    unawaited(_cubit?.close());
    super.dispose();
  }

  void _check({bool keep = false}) => unawaited(
    _cubit?.check(
      widget.account.session.baseUrl,
      roles: widget.account.session.me.roles,
      keep: keep,
    ),
  );

  void _dismiss(VersionSupportStatus status) {
    _memory.dismiss(_server, status, _now());
    setState(() => _dismissed = status);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _cubit;
    if (cubit == null) return const SizedBox.shrink();
    return BlocBuilder<ServerSupportCubit, VersionSupport>(
      bloc: cubit,
      builder: (context, support) {
        final status = support.status;
        final shown =
            status == VersionSupportStatus.ending ||
            status == VersionSupportStatus.unsupported;
        if (!shown ||
            _dismissed == status ||
            _memory.hidden(_server, status, now: _now())) {
          return const SizedBox.shrink();
        }
        return ServerSupportNotice(
          support: support,
          domain: widget.account.session.baseUrl.host,
          onDismiss: () => _dismiss(status),
          onOpenLink: (url) async {
            final opened = await widget.launch(url);
            if (!opened && context.mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text(context.l10n.linkOpenFailed)),
              );
            }
          },
        );
      },
    );
  }
}

/// Wygląd ostrzeżenia dla gotowej oceny [support] (osobno, do testów i goldenów).
class ServerSupportNotice extends StatelessWidget {
  const ServerSupportNotice({
    required this.support,
    required this.domain,
    required this.onDismiss,
    required this.onOpenLink,
    super.key,
  });

  final VersionSupport support;

  /// Host serwera, do `{{instance_domain}}`.
  final String domain;
  final VoidCallback onDismiss;
  final ValueChanged<Uri> onOpenLink;

  /// Adres z komunikatu, jeśli to zwykła strona (`http`/`https` z hostem).
  static Uri? safeLink(String link) {
    final uri = Uri.tryParse(link.trim());
    if (uri == null || uri.host.isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https' ? uri : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final unsupported = support.status == VersionSupportStatus.unsupported;
    final background = unsupported
        ? c.statusBackgroundDanger
        : c.statusBackgroundWarning;
    // Tło statusu jest jasne we wszystkich paletach (w ciemnych też), a `statusFontOn*`
    // ciemnych palet jasny: kontrast ok. 2:1. `fontPureBlack` jest ciemny wszędzie.
    final foreground = c.fontPureBlack;
    final language = Localizations.localeOf(context).languageCode;

    /// Tekst z listy; klucz bez tłumaczenia (bez spacji) zastępuje [fallback].
    String? fromList(String key, String? fallback) {
      if (key.trim().isEmpty) return fallback;
      final text = support.text(
        key,
        language: language,
        version: support.serverVersion,
        domain: domain,
      );
      return text == key && !key.contains(' ') ? fallback : text;
    }

    final days = support.remainingDays;
    final ownTitle = unsupported
        ? l10n.serverSupportUnsupported
        : days == null
        ? l10n.serverSupportEndingSoon
        : l10n.serverSupportEnding(days);
    final message = support.message;
    final title = message == null
        ? ownTitle
        : fromList(message.title, ownTitle)!;
    final details = [
      if (message != null) ...[
        fromList(message.subtitle, null),
        fromList(message.description, null),
      ],
    ].whereType<String>().where((text) => text.trim().isNotEmpty).toList();
    final link = message == null ? null : safeLink(message.link);

    return Semantics(
      container: true,
      liveRegion: true,
      child: ColoredBox(
        color: background,
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            start: m.spacing(16),
            top: m.spacing(8),
            bottom: m.spacing(8),
            end: m.spacing(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: m.spacing(4)),
                child: ExcludeSemantics(
                  child: Icon(
                    unsupported ? RcIcons.errorCircle : RcIcons.warning,
                    size: m.iconSize,
                    color: foreground,
                  ),
                ),
              ),
              SizedBox(width: m.spacing(8)),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: m.spacing(4)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: t.p2m.copyWith(color: foreground)),
                      for (final text in details)
                        Text(text, style: t.p2.copyWith(color: foreground)),
                      if (link != null) ...[
                        SizedBox(height: m.spacing(4)),
                        _BannerAction(
                          color: foreground,
                          link: true,
                          onPressed: () => onOpenLink(link),
                          child: Text(
                            l10n.serverSupportLearnMore,
                            style: t.p2m.copyWith(
                              color: foreground,
                              decoration: TextDecoration.underline,
                              decorationColor: foreground,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              _BannerAction(
                color: foreground,
                semanticLabel: l10n.serverSupportDismiss,
                onPressed: onDismiss,
                child: Padding(
                  padding: EdgeInsets.all(m.spacing(4)),
                  child: Icon(
                    RcIcons.cross,
                    size: m.iconSizeSmall,
                    color: foreground,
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

/// Link albo przycisk na tle banera: kolor treści banera, ramka przy fokusie z klawiatury,
/// obszar dotyku z [RcTapTarget].
class _BannerAction extends StatelessWidget {
  const _BannerAction({
    required this.color,
    required this.onPressed,
    required this.child,
    this.semanticLabel,
    this.link = false,
  });

  final Color color;
  final VoidCallback onPressed;
  final Widget child;
  final String? semanticLabel;
  final bool link;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    return Semantics(
      link: link,
      child: RcTapTarget(
        onTap: onPressed,
        button: !link,
        semanticLabel: semanticLabel,
        builder: (context, state) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(m.radiusSmall),
            border: Border.all(
              color: state.focused ? color : color.withValues(alpha: 0),
              width: m.borderMedium,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
