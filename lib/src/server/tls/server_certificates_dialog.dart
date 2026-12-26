import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/dialog_titles.dart';
import 'package:flutchat/src/server/tls/certificate_platform.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wybrany plik certyfikatu.
typedef PickedCertificateFile = ({String name, Uint8List bytes});

/// Wybór pliku o rozszerzeniu z [extensions]; null: anulowano.
typedef CertificateFilePicker = Future<PickedCertificateFile?> Function(
  List<String> extensions,
);

/// Największy przyjmowany plik certyfikatu.
const maxCertificateFileBytes = 256 * 1024;

Future<PickedCertificateFile?> _pickWithSystem(List<String> extensions) async {
  final file = await FilePicker.pickFile(
    dialogTitle: DialogTitles.open,
    type: FileType.custom,
    allowedExtensions: extensions,
  );
  if (file == null) return null;
  final length = file.lengthSync() ?? await file.length();
  if (length != null && length > maxCertificateFileBytes) {
    throw const CertificateFileException();
  }
  return (name: file.name, bytes: await file.readAsBytes());
}

/// Okno własnego urzędu (PEM) i certyfikatu klienta (PKCS#12 z hasłem) dla pary [hostPort].
Future<void> showServerCertificatesDialog(
  BuildContext context, {
  required CertificateTrust trust,
  required String hostPort,
  CertificateFilePicker? pick,
  bool Function(String hostPort) usesProxy = connectionUsesProxy,
}) => showRcModal<void>(
  context: context,
  builder: (context) => ServerCertificatesDialog(
    trust: trust,
    hostPort: hostPort,
    pick: pick ?? _pickWithSystem,
    usesProxy: usesProxy,
  ),
);

class ServerCertificatesDialog extends StatefulWidget {
  const ServerCertificatesDialog({
    required this.trust,
    required this.hostPort,
    required this.pick,
    this.usesProxy = connectionUsesProxy,
    super.key,
  });

  final CertificateTrust trust;
  final String hostPort;
  final CertificateFilePicker pick;

  /// Czy połączenia z [hostPort] idą przez pośrednika sieciowego (wtedy pliki nie działają).
  final bool Function(String hostPort) usesProxy;

  @override
  State<ServerCertificatesDialog> createState() =>
      _ServerCertificatesDialogState();
}

class _ServerCertificatesDialogState extends State<ServerCertificatesDialog> {
  final _password = TextEditingController();
  PickedCertificateFile? _client;
  String? _authorityError;
  String? _clientError;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  /// Wybór pliku; błąd okna wyboru albo odczytu pokazuje [onError] i zwraca null.
  Future<PickedCertificateFile?> _pick(
    List<String> extensions,
    void Function(String message) onError,
  ) async {
    final l10n = context.l10n;
    try {
      return await widget.pick(extensions);
    } on CertificateFileException {
      onError(l10n.certBadFile);
    } on Object catch (error) {
      debugPrint('Wybór pliku certyfikatu: ${error.runtimeType}');
      onError(l10n.certPickFailed);
    }
    return null;
  }

  Future<void> _pickAuthority() async {
    final l10n = context.l10n;
    final file = await _pick(const [
      'pem',
      'crt',
      'cer',
    ], (message) => setState(() => _authorityError = message));
    if (file == null || !mounted) return;
    try {
      final pem = utf8.decode(file.bytes);
      checkAuthorityFile(pem);
      await widget.trust.setAuthority(
        widget.hostPort,
        CertificateAuthorityFile(pem: pem, name: file.name),
      );
      if (mounted) setState(() => _authorityError = null);
    } on Object {
      if (mounted) setState(() => _authorityError = l10n.certBadFile);
    }
  }

  Future<void> _pickClient() async {
    final file = await _pick(const [
      'p12',
      'pfx',
    ], (message) => setState(() => _clientError = message));
    if (file == null || !mounted) return;
    setState(() {
      _client = file;
      _clientError = null;
    });
  }

  Future<void> _saveClient() async {
    final l10n = context.l10n;
    final file = _client;
    if (file == null) return;
    try {
      checkClientCertificate(file.bytes, _password.text);
    } on CertificateFileException catch (error) {
      setState(
        () => _clientError = error.badPassword
            ? l10n.certBadPassword
            : l10n.certBadFile,
      );
      return;
    }
    await widget.trust.setClient(
      widget.hostPort,
      ClientCertificate(
        pkcs12: file.bytes,
        password: _password.text,
        name: file.name,
      ),
    );
    if (!mounted) return;
    _password.clear();
    setState(() {
      _client = null;
      _clientError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final m = RcMetrics.of(context);
    final trust = widget.trust;
    return ListenableBuilder(
      listenable: trust,
      builder: (context, _) {
        final authority = trust.authorityFor(widget.hostPort);
        final client = trust.clientFor(widget.hostPort);
        final pending = _client;

        Widget heading(String text) => Padding(
          padding: EdgeInsets.only(top: m.spacing(16)),
          child: Semantics(
            header: true,
            child: Text(text, style: t.p2b.copyWith(color: c.fontTitlesLabels)),
          ),
        );
        Widget hint(String text, {bool danger = false}) => Padding(
          padding: EdgeInsets.only(top: m.spacing(4)),
          child: Text(
            text,
            style: t.c1.copyWith(color: danger ? c.fontDanger : c.fontHint),
          ),
        );
        Widget fileRow(
          String? name,
          VoidCallback onPick,
          VoidCallback? onRemove,
        ) => Padding(
          padding: EdgeInsets.only(top: m.spacing(8)),
          child: Wrap(
            spacing: m.spacing(8),
            runSpacing: m.spacing(8),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                name == null || name.isEmpty ? l10n.certNoFile : name,
                style: t.p2.copyWith(color: c.fontDefault),
              ),
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: onPick,
                child: Text(l10n.certChooseFile),
              ),
              if (onRemove != null)
                RcButton(
                  variant: RcButtonVariant.secondaryDanger,
                  size: RcButtonSize.small,
                  onPressed: onRemove,
                  child: Text(l10n.certRemoveFile),
                ),
            ],
          ),
        );

        return RcModal(
          title: l10n.certServerTitle,
          closeLabel: l10n.close,
          actions: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.close),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(
                widget.hostPort,
                style: t.p1m.copyWith(color: c.fontDefault),
              ),
              if (widget.usesProxy(widget.hostPort))
                hint(l10n.certProxyUnsupported, danger: true),
              heading(l10n.certAuthority),
              hint(l10n.certAuthorityHelp),
              fileRow(
                authority?.name,
                _pickAuthority,
                authority == null
                    ? null
                    : () => trust.removeAuthority(widget.hostPort),
              ),
              if (_authorityError case final error?) hint(error, danger: true),
              heading(l10n.certClient),
              hint(l10n.certClientHelp),
              fileRow(
                pending?.name ?? client?.name,
                _pickClient,
                client == null || pending != null
                    ? null
                    : () => trust.removeClient(widget.hostPort),
              ),
              if (pending != null) ...[
                SizedBox(height: m.spacing(8)),
                RcTextField(
                  controller: _password,
                  label: l10n.certClientPassword,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofocus: true,
                  onSubmitted: (_) => _saveClient(),
                ),
                SizedBox(height: m.spacing(8)),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: RcButton(
                    size: RcButtonSize.small,
                    onPressed: _saveClient,
                    child: Text(l10n.certClientSave),
                  ),
                ),
              ],
              if (_clientError case final error?) hint(error, danger: true),
              if (!trust.clientsPersistent &&
                  (client != null || pending != null))
                hint(l10n.certNotPersistent, danger: true),
              SizedBox(height: m.spacing(16)),
              hint(l10n.certAppliesToNew),
            ],
          ),
        );
      },
    );
  }
}
