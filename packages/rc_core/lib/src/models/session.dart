import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/user.dart';

part 'session.freezed.dart';
part 'session.g.dart';

/// Zalogowana sesja na jednym serwerze.
@Freezed(toStringOverride: false)
abstract class Session with _$Session {
  const factory Session({
    required Uri baseUrl,
    required String userId,
    required String authToken,
    required Me me,
  }) = _Session;

  const Session._();

  factory Session.fromJson(Json json) => _$SessionFromJson(json);

  /// Klucz konta: rozróżnia serwery i użytkowników w bazie i magazynie tokenów.
  String get accountKey => '$userId@$baseUrl';

  /// Bez tokenu, żeby nie trafił do logów.
  @override
  String toString() => 'Session($accountKey)';
}
