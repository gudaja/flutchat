import 'package:rc_core/src/contracts/rest_api.dart';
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
}
