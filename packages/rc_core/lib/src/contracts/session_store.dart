import 'package:rc_core/src/models/session.dart';

/// Bezpieczne przechowywanie zalogowanych sesji. Implementuje aplikacja (systemowy magazyn haseł).
abstract interface class SessionStore {
  Future<List<Session>> readAll();

  /// Zapisuje lub zastępuje sesję o tym samym [Session.accountKey].
  Future<void> write(Session session);

  Future<void> delete(String accountKey);
}
