import 'package:rc_core/src/contracts/rest_api.dart';
import 'package:rc_core/src/models/apps.dart';

/// Przyciski i słowniki aplikacji serwera (`/api/apps/...`) oraz role do warunków przycisków.
///
/// Osobny kontrakt obok [RcRestApi]: implementuje go `DioRestApi`.
abstract interface class RcAppsApi {
  /// `GET /api/apps/actionButtons`; bez aplikacji pusta lista.
  Future<List<AppActionButton>> appActionButtons();

  /// `GET /api/apps/languages`.
  Future<AppTranslations> appTranslations();

  /// `GET roles.list`: id roli po jej nazwie. Aplikacja zna nazwę roli własnej, a nie jej
  /// losowe id (`useRoleIdResolver` w web).
  Future<Map<String, String>> roleIdsByName();
}
