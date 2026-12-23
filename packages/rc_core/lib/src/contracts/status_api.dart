import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/contracts/rest_api.dart';
import 'package:rc_core/src/models/room_admin.dart';
import 'package:rc_core/src/models/user.dart';

/// Status zdefiniowany przez administratora (`custom-user-status.list`): nazwa staje się
/// opisem statusu, a [presence] obecnością.
@immutable
final class CustomUserStatus {
  const CustomUserStatus({
    required this.id,
    required this.name,
    required this.presence,
  });

  factory CustomUserStatus.fromJson(Map<String, Object?> json) =>
      CustomUserStatus(
        id: json['_id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        presence: presenceFromName(json['statusType']),
      );

  final String id;
  final String name;
  final UserPresence presence;

  @override
  bool operator ==(Object other) =>
      other is CustomUserStatus &&
      other.id == id &&
      other.name == name &&
      other.presence == presence;

  @override
  int get hashCode => Object.hash(id, name, presence);

  @override
  String toString() => 'CustomUserStatus($id, ${presence.name})';
}

/// Własny status z czasem wygaśnięcia (`users.setStatus` z `expiresAt`, `/me`
/// z `statusExpiresAt`) i statusy administratora.
///
/// Osobny kontrakt obok [RcRestApi]: implementuje go `DioRestApi`.
abstract interface class RcStatusApi {
  /// Wszystkie statusy administratora (strony po 100).
  Future<List<CustomUserStatus>> customUserStatuses();

  /// Ustawia status i opis; po [expiresAt] serwer sam przywraca status domyślny i czyści
  /// opis. Null: bez wygaśnięcia.
  Future<void> setStatusUntil(
    UserPresence status, {
    required String text,
    DateTime? expiresAt,
  });

  /// Kiedy wygasa bieżący własny status (`/me` → `statusExpiresAt`); null: nigdy.
  Future<DateTime?> statusExpiresAt();
}
