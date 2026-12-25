import 'dart:async';

import 'package:flutchat/src/about/bundled_resources.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wersja programu do pokazania (`PackageInfo`); testy podają stałą.
typedef VersionReader = Future<String> Function();

Future<String> _platformVersion() async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty
      ? info.version
      : '${info.version} (${info.buildNumber})';
}

/// Strona „O programie” (PUB-06): wersja, serwer, informacja o nieoficjalnym kliencie,
/// licencje pakietów i zasobów dołączonych do repozytorium.
class AboutPage extends StatefulWidget {
  const AboutPage({this.version = _platformVersion, super.key});

  final VersionReader version;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  String? _version;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final version = await widget.version();
      if (mounted) setState(() => _version = version);
    } on Object {
      // Bez wersji: zostaje „nieznana”.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final server = _serverText(context);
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
                  spacing: m.spacing(16),
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        l10n.aboutTitle,
                        style: t.h1.copyWith(color: c.fontTitlesLabels),
                      ),
                    ),
                    _Fact(
                      label: l10n.aboutVersion,
                      value: '${l10n.appTitle} ${_version ?? '…'}',
                    ),
                    _Fact(
                      label: l10n.aboutServer,
                      value: server ?? l10n.aboutServerNone,
                    ),
                    Text(
                      l10n.aboutUnofficial,
                      style: t.p2.copyWith(color: c.fontDefault),
                    ),
                    Text(
                      l10n.aboutTrademarks,
                      style: t.p2.copyWith(color: c.fontDefault),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: RcButton(
                        variant: RcButtonVariant.secondary,
                        size: RcButtonSize.medium,
                        onPressed: () => showLicensePage(
                          context: context,
                          applicationName: l10n.appTitle,
                          applicationVersion: _version,
                          applicationLegalese:
                              '${l10n.aboutUnofficial}\n\n${l10n.aboutTrademarks}',
                        ),
                        child: Text(l10n.aboutPackages),
                      ),
                    ),
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        l10n.aboutResources,
                        style: t.h4.copyWith(color: c.fontTitlesLabels),
                      ),
                    ),
                    Text(
                      l10n.aboutResourcesHint,
                      style: t.p2.copyWith(color: c.fontHint),
                    ),
                    for (final resource in bundledResources)
                      _ResourceRow(resource: resource),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Adres serwera aktywnego konta, z nazwą i wersją, gdy są znane.
  String? _serverText(BuildContext context) {
    final l10n = context.l10n;
    final session = context.select<SessionCubit, Uri?>(
      (cubit) => cubit.state.account?.session.baseUrl,
    );
    final info = context.select<ServerCubit, ({Uri url, String version})?>(
      (cubit) => switch (cubit.state.server) {
        final server? => (url: server.baseUrl, version: server.version),
        null => null,
      },
    );
    final url = session ?? info?.url;
    if (url == null) return null;
    final version = info != null && info.url == url ? info.version : null;
    return version == null
        ? url.toString()
        : l10n.aboutServerVersion(url.toString(), version);
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.p2b.copyWith(color: c.fontTitlesLabels)),
          SelectableText(value, style: t.p2.copyWith(color: c.fontDefault)),
        ],
      ),
    );
  }
}

class _ResourceRow extends StatelessWidget {
  const _ResourceRow({required this.resource});

  final BundledResource resource;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: c.strokeExtraLight, width: m.borderDefault),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.only(top: m.spacing(12)),
        child: Row(
          spacing: m.spacing(12),
          children: [
            Expanded(
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      resource.name,
                      style: t.p2b.copyWith(color: c.fontTitlesLabels),
                    ),
                    Text(
                      resource.license,
                      style: t.p2.copyWith(color: c.fontHint),
                    ),
                  ],
                ),
              ),
            ),
            // Czytnik słyszy, czyja to licencja, a nie kilka razy to samo.
            Semantics(
              container: true,
              button: true,
              label: l10n.aboutShowLicenseOf(resource.name),
              onTap: () => _showLicense(context, resource),
              excludeSemantics: true,
              child: RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: () => _showLicense(context, resource),
                child: Text(l10n.aboutShowLicense),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Treść licencji zasobu: z pliku albo z `LicenseRegistry` pakietu.
Future<String> licenseText(BundledResource resource) async {
  switch (resource.source) {
    case LicenseSource.asset:
      return rootBundle.loadString(resource.licenseAsset!, cache: false);
    case LicenseSource.package:
      final entries = await LicenseRegistry.licenses
          .where((e) => e.packages.contains(resource.licensePackage))
          .toList();
      return entries
          .map((e) => e.paragraphs.map((p) => p.text).join('\n'))
          .join('\n\n');
  }
}

Future<void> _showLicense(
  BuildContext context,
  BundledResource resource,
) async {
  final text = await licenseText(resource);
  if (!context.mounted) return;
  await showRcModal<void>(
    context: context,
    builder: (context) {
      final l10n = context.l10n;
      final c = RcColors.of(context);
      final t = RcTypography.of(context);
      return RcModal(
        title: '${resource.name} · ${resource.license}',
        closeLabel: l10n.close,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: RcMetrics.of(context).spacing(8),
          children: [
            if (resource.origin case final origin?)
              SelectableText(origin, style: t.p2.copyWith(color: c.fontHint)),
            SelectableText(text, style: t.mono.copyWith(color: c.fontDefault)),
          ],
        ),
      );
    },
  );
}
