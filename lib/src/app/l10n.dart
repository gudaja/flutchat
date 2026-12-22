import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/app/failures.dart';
import 'package:material_ui/material_ui.dart';

export 'package:flutchat/l10n/generated/app_localizations.g.dart';

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// Komunikat dla użytkownika do błędu.
String failureMessage(AppLocalizations l10n, Failure failure) =>
    switch (failure.kind) {
      FailureKind.emptyAddress => l10n.errorEmptyAddress,
      FailureKind.invalidAddress => l10n.errorInvalidAddress,
      FailureKind.emptyCredentials => l10n.errorEmptyCredentials,
      FailureKind.emptyCode => l10n.errorEmptyCode,
      FailureKind.network => l10n.errorNetwork,
      FailureKind.notAServer => l10n.errorNotAServer,
      FailureKind.badCredentials => l10n.errorBadCredentials,
      FailureKind.invalidCode => l10n.errorInvalidCode,
      FailureKind.rateLimited => switch (failure.retryAfter) {
        final Duration wait when wait.inSeconds > 0 =>
          l10n.errorRateLimitedSeconds(wait.inSeconds),
        _ => l10n.errorRateLimited,
      },
      FailureKind.forbidden => l10n.errorForbidden,
      FailureKind.server => switch (failure.code) {
        final String code when code.isNotEmpty => l10n.errorServerCode(code),
        _ => l10n.errorServer,
      },
      FailureKind.sessionOpen => l10n.errorSessionOpen,
    };
