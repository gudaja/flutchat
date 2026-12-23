import 'package:flutter/foundation.dart';

/// Identyfikatory uprawnień serwera używane przez aplikację.
abstract final class PermissionIds {
  static const editMessage = 'edit-message';
  static const deleteMessage = 'delete-message';
  static const deleteOwnMessage = 'delete-own-message';
  static const forceDeleteMessage = 'force-delete-message';
  static const bypassTimeLimit = 'bypass-time-limit-edit-and-delete';
  static const postReadonly = 'post-readonly';
}

/// Role uprawnione do każdej operacji (`id uprawnienia -> role`), z `permissions.listAll`.
///
/// Reguła jak w oryginale (research/01 §7.3): uprawnienie jest, gdy jego role przecinają się
/// z rolami użytkownika albo jego rolami w pokoju (subskrypcja). Zanim przyjdą dane z serwera,
/// obowiązują tylko [basic]: to, co na domyślnym serwerze ma każdy zwykły użytkownik.
@immutable
final class Permissions {
  const Permissions(this.roles, {this.userRoles}) : loaded = true;

  const Permissions._unknown({this.userRoles})
    : roles = const {},
      loaded = false;

  /// Stan przed pobraniem danych z serwera.
  static const unknown = Permissions._unknown();

  /// Uprawnienia zakładane bez danych z serwera: domyślne uprawnienia roli `user`, które dotyczą
  /// wiadomości. Wszystko ponad to (moderacja, pisanie w pokoju tylko do odczytu) czeka na dane.
  static const basic = {PermissionIds.deleteOwnMessage};

  final Map<String, Set<String>> roles;

  /// Fałsz, dopóki nie przyszły dane z serwera.
  final bool loaded;

  /// Bieżące role globalne konta (NAP-30), gdy `PermissionsCubit` je zna. Mają pierwszeństwo
  /// przed rolami z logowania, które podaje wywołujący [has]: zmiana roli na serwerze dociera
  /// tu zdarzeniem `roles-change`, a do danych sesji nie.
  final Set<String>? userRoles;

  /// Te same uprawnienia z rolami konta [userRoles].
  Permissions withUserRoles(Set<String>? userRoles) => loaded
      ? Permissions(roles, userRoles: userRoles)
      : Permissions._unknown(userRoles: userRoles);

  /// Te same dane z nową listą ról uprawnienia [id] (null: uprawnienie usunięte).
  Permissions withPermission(String id, Set<String>? allowed) => Permissions({
    for (final MapEntry(:key, :value) in roles.entries)
      if (key != id) key: value,
    id: ?allowed,
  }, userRoles: userRoles);

  /// Czy użytkownik o rolach [userRoles] (globalnych) i [roomRoles] (w pokoju) ma [permission].
  bool has(
    String permission, {
    required Iterable<String> userRoles,
    Iterable<String> roomRoles = const [],
  }) {
    if (!loaded) return basic.contains(permission);
    final allowed = roles[permission];
    if (allowed == null || allowed.isEmpty) return false;
    return (this.userRoles ?? userRoles).any(allowed.contains) ||
        roomRoles.any(allowed.contains);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Permissions ||
        other.loaded != loaded ||
        other.roles.length != roles.length ||
        !setEquals(other.userRoles, userRoles)) {
      return false;
    }
    for (final MapEntry(:key, :value) in roles.entries) {
      final theirs = other.roles[key];
      if (theirs == null || !setEquals(theirs, value)) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    loaded,
    userRoles == null ? null : Object.hashAllUnordered(userRoles!),
    Object.hashAllUnordered([
      for (final MapEntry(:key, :value) in roles.entries)
        Object.hash(key, Object.hashAllUnordered(value)),
    ]),
  );

  @override
  String toString() =>
      loaded ? 'Permissions(${roles.length} wpisów)' : 'Permissions.unknown';
}
