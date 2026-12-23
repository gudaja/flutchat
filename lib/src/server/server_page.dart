import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/login/entry_layout.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutchat/src/server/tls/certificate_dialog.dart';
import 'package:flutchat/src/server/tls/certificate_platform.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutchat/src/server/tls/server_certificates_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wybór serwera. Po udanym sprawdzeniu przekierowanie prowadzi do logowania.
class ServerPage extends StatefulWidget {
  const ServerPage({super.key});

  @override
  State<ServerPage> createState() => _ServerPageState();
}

class _ServerPageState extends State<ServerPage> {
  late final _address = TextEditingController(
    text: context.read<ServerCubit>().state.address,
  );
  final _addressFocus = FocusNode();

  @override
  void dispose() {
    _address.dispose();
    _addressFocus.dispose();
    super.dispose();
  }

  void _submit() => context.read<ServerCubit>().check(_address.text);

  /// Para host:port wpisanego adresu (bez schematu: https); null, gdy adres jest zły.
  String? _hostPort() {
    final text = _address.text.trim();
    final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    return hostPortOf(uri);
  }

  Future<void> _certificates(CertificateTrust trust) async {
    final hostPort = _hostPort();
    if (hostPort == null) {
      _addressFocus.requestFocus();
      return;
    }
    await showServerCertificatesDialog(
      context,
      trust: trust,
      hostPort: hostPort,
    );
  }

  Future<void> _askTrust(CertificateRejection rejection) async {
    final cubit = context.read<ServerCubit>();
    if (await askCertificateTrust(context, rejection)) {
      await cubit.trustCertificate(rejection);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final state = context.watch<ServerCubit>().state;
    final checking = state.status == ServerStatus.checking;
    final failure = state.failure;
    final trust = context.read<ServerCubit>().trust;
    final gap = SizedBox(height: m.spacing(16));
    final page = EntryLayout(
      card: RcCard(
        title: Text(l10n.serverTitle),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RcTextField(
              controller: _address,
              focusNode: _addressFocus,
              label: l10n.serverAddressLabel,
              placeholder: l10n.serverAddressHint,
              isRequired: true,
              autofocus: true,
              enabled: !checking,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.url],
              onSubmitted: (_) => _submit(),
            ),
            // Ostrzeżenie widać już przy wpisywaniu, zanim adres trafi do serwera.
            ListenableBuilder(
              listenable: _address,
              builder: (context, _) => _isInsecure(_address.text)
                  ? Padding(
                      padding: EdgeInsets.only(top: m.spacing(16)),
                      child: EntryNotice(
                        l10n.serverInsecure,
                        kind: EntryNoticeKind.warning,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            if (failure != null) ...[
              gap,
              EntryNotice(
                state.certificate != null
                    ? l10n.certUntrustedNotice
                    : failureMessage(l10n, failure),
                kind: EntryNoticeKind.error,
              ),
            ],
          ],
        ),
        footer: EntryButtons(
          children: [
            RcButton(
              onPressed: checking ? null : _submit,
              child: Text(checking ? l10n.serverChecking : l10n.serverConnect),
            ),
            if (trust != null && certificateTrustSupported)
              RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: checking ? null : () => _certificates(trust),
                child: Text(l10n.certServerButton),
              ),
          ],
        ),
      ),
    );
    return BlocListener<ServerCubit, ServerState>(
      // Pole jest wyłączone w czasie sprawdzania i traci fokus; po błędzie wraca on do
      // pola, żeby poprawić adres i od razu nacisnąć Enter. Niezaufany certyfikat
      // wpisanego hosta: okno zgody (KS-13).
      listenWhen: (previous, current) =>
          previous.status == ServerStatus.checking &&
          current.status == ServerStatus.failed,
      listener: (context, state) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _addressFocus.requestFocus(),
        );
        if (state.certificate case final rejection?) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _askTrust(rejection);
          });
        }
      },
      child: page,
    );
  }

  static bool _isInsecure(String address) =>
      address.trim().toLowerCase().startsWith('http://');
}
