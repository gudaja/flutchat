import 'dart:ui' show TextDirection;

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_texts.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:rc_ui/rc_ui.dart' show rcBidiIsolate;

/// „X pisze…”, „X i Y piszą…”, „X, Y i Z piszą…”, a przy czterech i więcej osobach
/// dwa imiona i liczba pozostałych. Null, gdy nikt nie pisze.
///
/// [names] w kolejności z `RoomState.typing` (już bez siebie). Z [direction] (kierunek
/// interfejsu) nazwy pisane w przeciwnym kierunku są wstawkami ([rcBidiIsolate]).
String? typingText(
  AppLocalizations l10n,
  List<String> names, {
  TextDirection? direction,
}) => _typingText(
  l10n,
  direction == null
      ? names
      : [for (final name in names) rcBidiIsolate(name, direction)],
);

String? _typingText(AppLocalizations l10n, List<String> names) =>
    switch (names) {
      [] => null,
      [final one] => l10n.typingOne(one),
      [final first, final second] => l10n.typingTwo(first, second),
      [final first, final second, final third] => l10n.typingThree(
        first,
        second,
        third,
      ),
      [final first, final second, ...final rest] => l10n.typingMany(
        first,
        second,
        rest.length,
      ),
    };

/// Dlaczego nie można pisać; tekst zamiast pola wiadomości.
String writeBlockText(AppLocalizations l10n, WriteBlock block) =>
    switch (block) {
      WriteBlock.left => l10n.writeBlockLeft,
      WriteBlock.archived => l10n.writeBlockArchived,
      WriteBlock.blockedByMe => l10n.writeBlockBlockedByMe,
      WriteBlock.blockedByOther => l10n.writeBlockBlockedByOther,
      WriteBlock.readOnly => l10n.writeBlockReadOnly,
      WriteBlock.muted => l10n.writeBlockMuted,
    };

/// Komunikat o nieudanej operacji na wiadomości: co się nie udało i dlaczego, np.
/// „Nie udało się usunąć wiadomości. Brak uprawnień do tej operacji.”
String roomActionFailureText(AppLocalizations l10n, RoomActionFailure failure) {
  final what = switch (failure.action) {
    MessageAction.retry => l10n.actionRetryFailed,
    MessageAction.discard => l10n.actionDiscardFailed,
    MessageAction.edit => l10n.actionEditFailed,
    MessageAction.delete => l10n.actionDeleteFailed,
    MessageAction.react => l10n.actionReactFailed,
  };
  if (failure.e2eBlock case final reason?) {
    return failure.action == MessageAction.edit
        ? e2eEditBlockedText(l10n, reason)
        : '$what ${e2eBlockReasonText(l10n, reason)}';
  }
  return '$what ${messageFailureReason(l10n, failure.failure)}';
}

/// Powód błędu operacji na wiadomości. Znane kody serwera mają własny tekst, reszta
/// ogólny z [failureMessage].
String messageFailureReason(AppLocalizations l10n, Failure failure) =>
    switch (failure.code) {
      'error-message-size-exceeded' => l10n.errorMessageTooLong,
      'error-message-editing-blocked' => l10n.errorEditingBlocked,
      'error-message-deleting-blocked' => l10n.errorDeletingBlocked,
      'error-action-not-allowed' => l10n.errorForbidden,
      _ => failureMessage(l10n, failure),
    };
