import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/session/database_problem_gate.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Sekcja „Szyfrowanie bazy na urządzeniu” (F-09), obok blokady aplikacji: wybór dla całego
/// urządzenia, opis tego, co obejmuje, postęp przełączania i błędy kont. W przeglądarce
/// i bez szyfrowania w drzewie (testy) jej nie ma.
class DatabaseEncryptionSection extends StatelessWidget {
  const DatabaseEncryptionSection({super.key});

  @override
  Widget build(BuildContext context) {
    final encryption = DatabaseEncryptionScope.maybeOf(context);
    if (encryption == null || !encryption.supported) {
      return const SizedBox.shrink();
    }
    // Sprawdzenie biblioteki i magazynu przy pierwszym pokazaniu.
    if (encryption.availability == DatabaseEncryptionAvailability.checking) {
      unawaited(encryption.load());
    }
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    final hint = t.p2.copyWith(color: c.fontHint);
    final availability = encryption.availability;
    final conversion = encryption.conversion;
    final unavailable = switch (availability) {
      DatabaseEncryptionAvailability.noSecretStore => l10n.dbEncNoSecretStore,
      DatabaseEncryptionAvailability.noCipher => l10n.dbEncNoCipher,
      _ => null,
    };
    final canToggle =
        conversion == null &&
        (encryption.enabled ||
            availability == DatabaseEncryptionAvailability.available);
    final problems = encryption.problems.length;
    return PreferenceSection(
      title: l10n.dbEncSection,
      children: [
        PreferenceToggle(
          label: l10n.dbEncToggle,
          description: l10n.dbEncCovers,
          value: encryption.enabled,
          onChanged: canToggle
              ? (on) => on
                    ? unawaited(encryption.setEnabled(true))
                    : _disable(context, encryption)
              : null,
        ),
        if (unavailable != null && !encryption.enabled)
          Text(unavailable, style: hint),
        if (conversion != null) _Progress(conversion: conversion),
        for (final MapEntry(key: accountKey, value: reason)
            in encryption.failures.entries)
          if (encryption.failedSession(accountKey) case final session?)
            _Notice(
              text:
                  (encryption.enabled
                  ? l10n.dbEncNotEncrypted
                  : l10n.dbEncNotDecrypted)(
                    databaseAccountLabel(session),
                    _reason(l10n, reason),
                  ),
              action: l10n.dbEncRetry,
              onPressed: conversion == null
                  ? () => unawaited(encryption.retry())
                  : null,
            ),
        if (problems > 0)
          _Notice(
            text: l10n.dbEncProblems(problems),
            action: l10n.dbEncShowProblems,
            onPressed: encryption.showProblems,
          ),
      ],
    );
  }

  static String _reason(
    AppLocalizations l10n,
    DatabaseConversionError reason,
  ) => switch (reason) {
    DatabaseConversionError.noSpace => l10n.dbEncReasonNoSpace,
    DatabaseConversionError.keyStore => l10n.dbEncReasonKeyStore,
    DatabaseConversionError.verification => l10n.dbEncReasonVerification,
    DatabaseConversionError.busy => l10n.dbEncReasonBusy,
    DatabaseConversionError.other => l10n.dbEncReasonOther,
  };

  Future<void> _disable(
    BuildContext context,
    DatabaseEncryption encryption,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showRcModal<bool>(
      context: context,
      builder: (dialog) => RcModal(
        title: l10n.dbEncDisableTitle,
        closeLabel: l10n.close,
        actions: [
          RcButton(
            variant: RcButtonVariant.secondary,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(l10n.cancel),
          ),
          RcButton(
            variant: RcButtonVariant.danger,
            size: RcButtonSize.medium,
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(l10n.dbEncDisable),
          ),
        ],
        child: Text(l10n.dbEncDisableBody),
      ),
    );
    if (confirmed ?? false) await encryption.setEnabled(false);
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.conversion});

  final DatabaseConversion conversion;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final account = databaseAccountLabel(conversion.session);
    final percent = (conversion.fraction * 100).floor();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: m.spacing(8),
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(m.radiusSmall),
            child: LinearProgressIndicator(
              value: conversion.fraction,
              minHeight: m.borderLarge,
              color: c.primary.background,
              backgroundColor: c.strokeExtraLight,
            ),
          ),
        ),
        Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            conversion.encrypting
                ? l10n.dbEncEncrypting(account, percent)
                : l10n.dbEncDecrypting(account, percent),
            style: t.p2.copyWith(color: c.fontDefault),
          ),
        ),
        Text(l10n.dbEncWorking, style: t.c1.copyWith(color: c.fontHint)),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.action, this.onPressed});

  final String text;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: m.spacing(8),
      children: [
        // Błąd pojawia się po przełączaniu w tle: czytnik ekranu musi go usłyszeć.
        Semantics(
          container: true,
          liveRegion: true,
          child: Text(text, style: t.p2.copyWith(color: c.fontDanger)),
        ),
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: onPressed,
          child: Text(action),
        ),
      ],
    );
  }
}
