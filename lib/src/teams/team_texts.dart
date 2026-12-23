import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:rc_core/rc_core.dart';

/// Komunikat błędu akcji na zespole: znane kody zespołów po ludzku, reszta jak zwykle.
/// [aboutMe]: ostatni właściciel to ja (opuszczenie), a nie inna osoba (usunięcie członka).
String teamFailureMessage(
  AppLocalizations l10n,
  Failure failure, {
  bool aboutMe = true,
}) => switch (failure.code) {
  TeamErrorCodes.lastOwner =>
    aboutMe ? l10n.teamErrorLastOwner : l10n.teamErrorLastOwnerMember,
  TeamErrorCodes.roomAlreadyInTeam => l10n.teamErrorAlreadyInTeam,
  TeamErrorCodes.noOwnerChannel => l10n.teamErrorNoOwnerChannel,
  TeamErrorCodes.teamNotFound => l10n.teamErrorNotFound,
  TeamErrorCodes.notOnPrivateTeam => l10n.teamErrorPrivate,
  _ => failureMessage(l10n, failure),
};
