import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';

/// Gdzie stoi przycisk aplikacji (`UIActionButtonContext` z apps-engine).
enum AppActionContext {
  messageAction('messageAction'),
  roomAction('roomAction'),
  messageBoxAction('messageBoxAction'),
  userDropdownAction('userDropdownAction'),
  roomSideBarAction('roomSideBarAction'),
  unknown('');

  const AppActionContext(this.wire);

  final String wire;
}

/// Przycisk akcji aplikacji z `GET /api/apps/actionButtons` (`IUIActionButton`).
///
/// Warunki `when` sprawdza klient: typ pokoju ([roomTypes], wartości `RoomTypeFilter`:
/// `public_channel`, `private_channel`, `public_team`, `private_team`,
/// `public_discussion`, `private_discussion`, `direct`, `direct_multiple`, `livechat`),
/// miejsce w menu wiadomości ([messageActionContexts]), uprawnienia i role (id albo nazwa).
@immutable
final class AppActionButton {
  const AppActionButton({
    required this.appId,
    required this.actionId,
    required this.context,
    required this.labelI18n,
    this.danger = false,
    this.category,
    this.roomTypes,
    this.messageActionContexts,
    this.hasOnePermission,
    this.hasAllPermissions,
    this.hasOneRole,
    this.hasAllRoles,
  });

  /// Null, gdy pozycja nie ma `appId`, `actionId` albo `labelI18n`.
  static AppActionButton? fromJson(Object? json) {
    if (json is! Json) return null;
    final appId = json['appId'];
    final actionId = json['actionId'];
    final label = json['labelI18n'];
    if (appId is! String || actionId is! String || label is! String) {
      return null;
    }
    final when = json['when'] is Json
        ? json['when']! as Json
        : const <String, Object?>{};
    List<String>? strings(Object? value) => value is List<Object?>
        ? List.unmodifiable(value.whereType<String>())
        : null;
    return AppActionButton(
      appId: appId,
      actionId: actionId,
      context: AppActionContext.values.firstWhere(
        (c) => c.wire == json['context'],
        orElse: () => AppActionContext.unknown,
      ),
      labelI18n: label,
      danger: json['variant'] == 'danger',
      category: json['category'] is String ? json['category']! as String : null,
      roomTypes: strings(when['roomTypes']),
      messageActionContexts: strings(when['messageActionContext']),
      hasOnePermission: strings(when['hasOnePermission']),
      hasAllPermissions: strings(when['hasAllPermissions']),
      hasOneRole: strings(when['hasOneRole']),
      hasAllRoles: strings(when['hasAllRoles']),
    );
  }

  final String appId;
  final String actionId;
  final AppActionContext context;

  /// Klucz tłumaczenia w słowniku aplikacji (`app-<appId>.<klucz>` w web).
  final String labelI18n;

  /// `variant: 'danger'`.
  final bool danger;

  /// `default` albo `ai`; brak to `default`.
  final String? category;
  final List<String>? roomTypes;
  final List<String>? messageActionContexts;
  final List<String>? hasOnePermission;
  final List<String>? hasAllPermissions;
  final List<String>? hasOneRole;
  final List<String>? hasAllRoles;

  /// `appId/actionId`, jak `getIdForActionButton` w web.
  String get id => '$appId/$actionId';

  @override
  bool operator ==(Object other) =>
      other is AppActionButton &&
      other.appId == appId &&
      other.actionId == actionId &&
      other.context == context &&
      other.labelI18n == labelI18n &&
      other.danger == danger &&
      other.category == category &&
      _same(other.roomTypes, roomTypes) &&
      _same(other.messageActionContexts, messageActionContexts) &&
      _same(other.hasOnePermission, hasOnePermission) &&
      _same(other.hasAllPermissions, hasAllPermissions) &&
      _same(other.hasOneRole, hasOneRole) &&
      _same(other.hasAllRoles, hasAllRoles);

  @override
  int get hashCode => Object.hash(appId, actionId, context, labelI18n);

  @override
  String toString() => 'AppActionButton($id, ${context.wire})';
}

bool _same(List<String>? a, List<String>? b) {
  if (a == null || b == null) return a == b;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Słowniki aplikacji z `GET /api/apps/languages`: `appId → język → klucz → tekst`.
typedef AppTranslations = Map<String, Map<String, Map<String, String>>>;

/// Odczyt odpowiedzi `apps/languages`; pomija pozycje w złym kształcie.
AppTranslations parseAppTranslations(Object? json) => {
  if (json is Json && json['apps'] is List<Object?>)
    for (final app in json['apps']! as List<Object?>)
      if (app is Json && app['id'] is String && app['languages'] is Json)
        app['id']! as String: {
          for (final MapEntry(key: language, value: texts)
              in (app['languages']! as Json).entries)
            if (texts is Json)
              language: {
                for (final MapEntry(:key, :value) in texts.entries)
                  if (value is String) key: value,
              },
        },
};
