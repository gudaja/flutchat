import 'package:rc_core/rc_core.dart';

/// Serwer statusów: zapisuje wywołania, może odrzucić zapis.
class FakeStatusApi implements RcStatusApi {
  FakeStatusApi({this.custom = const [], this.expiresAt});

  List<CustomUserStatus> custom;
  DateTime? expiresAt;
  RcException? error;
  final calls = <(UserPresence, String, DateTime?)>[];

  @override
  Future<List<CustomUserStatus>> customUserStatuses() async => custom;

  @override
  Future<void> setStatusUntil(
    UserPresence status, {
    required String text,
    DateTime? expiresAt,
  }) async {
    calls.add((status, text, expiresAt));
    if (error case final RcException error) throw error;
    this.expiresAt = expiresAt;
  }

  @override
  Future<DateTime?> statusExpiresAt() async => expiresAt;
}
