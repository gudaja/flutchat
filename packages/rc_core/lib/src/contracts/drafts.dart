import 'package:rc_core/src/errors.dart';

/// Szkic pola wiadomości zapamiętany na urządzeniu: `text` i szkic serwera, od którego
/// wyszedł (`base`; null, gdy serwer szkicu nie miał). Inny `base` niż bieżący szkic serwera
/// znaczy, że szkic zmieniono na innym urządzeniu.
typedef StoredDraft = ({String text, String? base});

/// Szkice pól wiadomości w bazie konta, klucz to pokój albo pokój z wątkiem.
///
/// Osobny kontrakt (a nie część `AccountRepository`), żeby atrapy konta nie musiały go znać.
abstract interface class DraftRepository {
  Future<Map<String, StoredDraft>> readDrafts();

  /// Zapisuje szkic; null usuwa. Błąd zapisu nie trafia do wywołującego.
  void saveDraft(String key, StoredDraft? draft);
}

/// Szkic na serwerze (`rooms.saveDraft`, Rocket.Chat 9.1.2), widoczny na innych
/// urządzeniach w subskrypcji (`draft`, `threadDrafts`). Implementuje go `DioRestApi`.
abstract interface class RcDraftsApi {
  /// Pusty [draft] usuwa szkic. Rzuca [RcException].
  Future<void> saveDraft(String rid, String draft, {String? threadId});
}
