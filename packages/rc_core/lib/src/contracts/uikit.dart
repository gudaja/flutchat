import 'package:rc_core/src/contracts/rest_api.dart';
import 'package:rc_core/src/errors.dart';
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/uikit.dart';

/// Interakcje UiKit z aplikacjami serwera (`/api/apps/ui.interaction/<appId>`).
///
/// Osobny kontrakt obok [RcRestApi]: implementuje go `DioRestApi`.
abstract interface class RcUiKitApi {
  /// Wysyła akcję z bloku wiadomości. Zwraca odpowiedź aplikacji, gdy przyszła w treści
  /// odpowiedzi HTTP (np. otwarcie okna); null, gdy aplikacja nic nie zwróciła (odpowiedź może
  /// też przyjść strumieniem `<uid>/uiInteraction`). Nieprawidłowe `appId`: [ArgumentError].
  Future<UiKitServerInteraction?> sendBlockAction(
    UiKitBlockAction action, {
    required String triggerId,
  });

  /// Dowolna interakcja użytkownika ([body] z `type` i `triggerId`): akcja w oknie,
  /// `viewSubmit`, `viewClosed`, `actionButton`. Wynik jak w [sendBlockAction]; status spoza
  /// 2xx (np. 409, gdy serwer nie doręczył zmiany widoku) daje [RcException].
  Future<UiKitServerInteraction?> sendInteraction(String appId, Json body);
}
