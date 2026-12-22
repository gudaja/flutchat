import 'package:freezed_annotation/freezed_annotation.dart';

part 'server.freezed.dart';

/// Rozpoznany serwer Rocket.Chat.
@freezed
abstract class ServerInfo with _$ServerInfo {
  const factory ServerInfo({
    /// Adres bez końcowego `/`; może zawierać podkatalog.
    required Uri baseUrl,

    /// Wersja `major.minor`, np. `9.1` (tyle serwer podaje bez logowania).
    required String version,
    String? name,
  }) = _ServerInfo;
}

/// Publiczne ustawienia serwera z dostępem przez nazwę i wartości domyślne.
class ServerSettings {
  const ServerSettings(this.values);

  final Map<String, Object?> values;

  bool flag(String id, {bool orElse = false}) => switch (values[id]) {
    final bool value => value,
    _ => orElse,
  };

  int integer(String id, {int orElse = 0}) => switch (values[id]) {
    final num value => value.toInt(),
    _ => orElse,
  };

  String text(String id, {String orElse = ''}) => switch (values[id]) {
    final String value => value,
    _ => orElse,
  };

  bool get useRealName => flag('UI_Use_Real_Name');
  bool get showLoginForm => flag('Accounts_ShowFormLogin', orElse: true);
  int get maxMessageLength => integer('Message_MaxAllowedSize', orElse: 5000);
  int get maxFileSize => integer('FileUpload_MaxFileSize', orElse: -1);
  Duration get messageGroupingPeriod =>
      Duration(seconds: integer('Message_GroupingPeriod', orElse: 300));

  /// Nowe ustawienia z nałożoną zmianą ze strumienia.
  ServerSettings withValue(String id, Object? value) =>
      ServerSettings({...values, id: value});
}
