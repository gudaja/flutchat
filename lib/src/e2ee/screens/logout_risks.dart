import 'package:drift/drift.dart' hide Column;
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_dialogs.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

/// Co przepadnie przy wylogowaniu (`Account.wipe` usuwa bazę i klucze konta).
@immutable
final class LogoutRisks {
  const LogoutRisks({
    this.unsavedPassword,
    this.unsentMessages = 0,
    this.uploads = 0,
    this.deviceHistory = false,
  });

  /// Losowe hasło E2E, którego użytkownik jeszcze nie zapisał ([E2eState.savePassword]).
  final String? unsavedPassword;

  /// Wiadomości wysyłane, czekające w kolejce i nieudane, we wszystkich pokojach.
  final int unsentMessages;

  /// Pliki w trakcie wysyłki albo czekające na ponowienie.
  final int uploads;

  /// Konto ma kopię historii na urządzeniu (ARC): włączoną, z wiadomościami, których
  /// serwer już nie ma, albo z historią opuszczonych pokoi. Wylogowanie ją usuwa.
  final bool deviceHistory;

  bool get any =>
      unsavedPassword != null ||
      unsentMessages > 0 ||
      uploads > 0 ||
      deviceHistory;

  // Bez hasła: obiekt może trafić do logów testów.
  @override
  String toString() =>
      'LogoutRisks(password: ${unsavedPassword != null}, '
      'messages: $unsentMessages, uploads: $uploads, '
      'history: $deviceHistory)';
}

/// Zbiera ryzyka wylogowania z konta. Błąd odczytu bazy liczy się jak brak niewysłanych
/// (ostrzeżenie nie może zablokować wylogowania).
Future<LogoutRisks> logoutRisks(Account account) async {
  final e2ee = account.e2ee?.state;
  return LogoutRisks(
    unsavedPassword: e2ee?.state == E2eState.savePassword
        ? e2ee?.passwordToSave
        : null,
    unsentMessages: await countUnsentMessages(account.data),
    uploads: account.media.uploads.tasks
        .where((task) => _pendingUpload.contains(task.phase))
        .length,
    deviceHistory: await hasDeviceHistory(account.archive),
  );
}

/// Czy [archive] trzyma kopię historii, której nie ma nigdzie indziej. Błąd odczytu liczy
/// się jak brak kopii (ostrzeżenie nie może zablokować wylogowania).
Future<bool> hasDeviceHistory(MessageArchive? archive) async {
  if (archive == null) return false;
  try {
    if (await archive.watchEnabled().first) return true;
    if ((await archive.usage()).archived > 0) return true;
    return (await archive.watchLeftRooms().first).isNotEmpty;
  } on Object catch (error) {
    debugPrint('Kopia historii: ${error.runtimeType}');
    return false;
  }
}

const _pendingUpload = {
  UploadPhase.queued,
  UploadPhase.uploading,
  UploadPhase.confirming,
  UploadPhase.uncertain,
  UploadPhase.failed,
};

/// Wiadomości, których serwer jeszcze nie ma (każdy stan poza wysłanym), w całym koncie.
/// Kontrakt repozytorium tego nie podaje, więc liczymy wprost w bazie konta
/// ([SyncedAccount]); inne konto (np. w testach) daje 0.
Future<int> countUnsentMessages(AccountRepository data) async {
  if (data is! SyncedAccount) return 0;
  try {
    final db = data.database;
    final count = db.messages.id.count();
    final query = db.selectOnly(db.messages)
      ..addColumns([count])
      ..where(db.messages.delivery.equals(DeliveryStatus.sent.index).not());
    return await query.map((row) => row.read(count) ?? 0).getSingle();
  } on Object catch (error) {
    debugPrint('Niewysłane wiadomości: ${error.runtimeType}');
    return 0;
  }
}

/// Ostrzeżenia w oknie wylogowania: niezapisane hasło E2E (pokazane jeszcze raz,
/// z kopiowaniem), niewysłane wiadomości i pliki, kopia historii na urządzeniu.
class LogoutRisksView extends StatelessWidget {
  const LogoutRisksView({required this.risks, super.key});

  final LogoutRisks risks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final password = risks.unsavedPassword;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: m.spacing(16),
      children: [
        if (password != null) ...[
          E2eeWarning(l10n.logoutE2eeUnsaved, danger: true),
          E2eePasswordBox(password: password),
        ],
        if (risks.unsentMessages > 0)
          E2eeWarning(l10n.logoutUnsent(risks.unsentMessages)),
        if (risks.uploads > 0) E2eeWarning(l10n.logoutUploads(risks.uploads)),
        if (risks.deviceHistory) E2eeWarning(l10n.logoutDeviceHistory),
      ],
    );
  }
}
