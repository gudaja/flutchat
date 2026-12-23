import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:rc_core/rc_core.dart';

/// Komunikat błędu operacji na kluczach E2EE.
String e2eeFailureText(AppLocalizations l10n, E2eeFailure failure) =>
    switch (failure) {
      E2eeFailure.wrongPassword => l10n.e2eeWrongPassword,
      E2eeFailure.invalidPassword => l10n.e2eeInvalidPassword,
      E2eeFailure.twoFactorRequired => l10n.e2eeResetTwoFactor,
      E2eeFailure.network => l10n.e2eeNetworkError,
      E2eeFailure.notAllowed => l10n.e2eeNotAllowed,
    };

/// Treść zastępcza wiadomości, której nie da się odszyfrować; null dla wiadomości zwykłej
/// i odszyfrowanej.
String? e2eMessageStateText(AppLocalizations l10n, E2eMessageState? state) =>
    switch (state) {
      null || E2eMessageState.encrypted => null,
      E2eMessageState.waitingForKey => l10n.e2eMsgWaitingForKey,
      E2eMessageState.notReady => l10n.e2eMsgNotReady,
      E2eMessageState.unknownKey => l10n.e2eMsgUnknownKey,
      E2eMessageState.corrupted => l10n.e2eMsgCorrupted,
      E2eMessageState.unsupported => l10n.e2eMsgUnsupported,
    };

/// Dlaczego wiadomość albo plik nie wychodzi z pokoju szyfrowanego.
String e2eSendBlockText(AppLocalizations l10n, E2eSendBlockReason reason) =>
    switch (reason) {
      E2eSendBlockReason.unknownRoom => l10n.e2eBlockUnknownRoom,
      E2eSendBlockReason.notReady => l10n.e2eBlockNotReady,
      E2eSendBlockReason.waitingForKey => l10n.e2eBlockWaitingForKey,
      E2eSendBlockReason.filesDisabled => l10n.e2eBlockFilesDisabled,
      E2eSendBlockReason.encryptionDisabled => l10n.e2eBlockEncryptionDisabled,
    };

/// Dlaczego szyfrowanie nie pozwala teraz na operację (edycja, plik), jednym zdaniem.
String e2eBlockReasonText(AppLocalizations l10n, E2eSendBlockReason reason) =>
    switch (reason) {
      E2eSendBlockReason.unknownRoom ||
      E2eSendBlockReason.notReady => l10n.e2eReasonNotReady,
      E2eSendBlockReason.waitingForKey => l10n.e2eReasonNoKey,
      E2eSendBlockReason.filesDisabled => l10n.e2eReasonFiles,
      E2eSendBlockReason.encryptionDisabled => l10n.e2eReasonDisabled,
    };

/// Komunikat po nieudanej edycji wiadomości w pokoju szyfrowanym.
String e2eEditBlockedText(AppLocalizations l10n, E2eSendBlockReason reason) =>
    l10n.e2eEditBlocked(e2eBlockReasonText(l10n, reason));

/// Czy tekst da się zapisać w Latin-1, jak wymaga klient web (hasło E2E).
bool isLatin1(String text) => text.runes.every((rune) => rune <= 0xFF);
