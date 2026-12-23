import 'package:rc_core/src/models/message.dart';
import 'package:rc_core/src/models/room.dart';
import 'package:rc_core/src/models/server.dart';

/// Polityka przechowywania pokoju tak, jak stosuje ją zadanie serwera 9.1.2
/// (`cronPruneMessages`): ustawienia `RetentionPolicy_*` (publiczne, widzi je każdy
/// użytkownik) albo własna polityka pokoju (`retention` z `overrideGlobal`, też w danych
/// pokoju dla zwykłego użytkownika).
///
/// Zadanie usuwa wiadomości o `ts` nie późniejszym niż chwila jego startu minus [maxAge],
/// więc każda wiadomość usunięta przez politykę spełnia `ts <= czas usunięcia - maxAge`.
final class RetentionPolicy {
  const RetentionPolicy({
    required this.maxAge,
    this.filesOnly = false,
    this.excludePinned = false,
    this.ignoreThreads = true,
    this.ignoreDiscussion = true,
  });

  final Duration maxAge;

  /// Polityka usuwa tylko pliki; wiadomości zostają.
  final bool filesOnly;

  /// Przypięte wiadomości zostają.
  final bool excludePinned;

  /// Wątki (wiadomości początkowe i odpowiedzi) zostają.
  final bool ignoreThreads;

  /// Wiadomości, z których utworzono dyskusję, zostają.
  final bool ignoreDiscussion;

  static const _day = Duration(days: 1);

  /// Polityka obowiązująca w [room] albo null, gdy serwer go nie czyści albo limitu nie da
  /// się ustalić (np. brak ustawień).
  static RetentionPolicy? of(Room room, ServerSettings settings) {
    if (!settings.flag('RetentionPolicy_Enabled')) return null;
    final ignoreDiscussion = settings.flag(
      'RetentionPolicy_DoNotPruneDiscussion',
      orElse: true,
    );
    // Dyskusje zadanie pomija w całości, gdy nie czyści dyskusji.
    if (ignoreDiscussion && room.parentRoomId != null) return null;
    final own = room.retention;
    if (own != null && own['overrideGlobal'] == true) {
      final maxAge = own['maxAge'];
      if (own['enabled'] != true || maxAge is! num || maxAge < 0) return null;
      // Brak pola to wartość domyślna `cleanRoomHistory` serwera: przypięte i wątki zostają.
      bool flag(String key, {required bool orElse}) =>
          own.containsKey(key) ? own[key] == true : orElse;
      return RetentionPolicy(
        maxAge: _day * maxAge.toDouble(),
        filesOnly: flag('filesOnly', orElse: false),
        excludePinned: flag('excludePinned', orElse: true),
        ignoreThreads: flag('ignoreThreads', orElse: true),
        ignoreDiscussion: ignoreDiscussion,
      );
    }
    if (own?['enabled'] == false) return null;
    final (applies, ttl) = switch (room.type) {
      RoomType.channel => (
        'RetentionPolicy_AppliesToChannels',
        'RetentionPolicy_TTL_Channels',
      ),
      RoomType.privateGroup => (
        'RetentionPolicy_AppliesToGroups',
        'RetentionPolicy_TTL_Groups',
      ),
      RoomType.direct => (
        'RetentionPolicy_AppliesToDMs',
        'RetentionPolicy_TTL_DMs',
      ),
      _ => (null, null),
    };
    if (applies == null || ttl == null || !settings.flag(applies)) return null;
    final maxAge = settings.values[ttl];
    if (maxAge is! num || maxAge <= 0) return null;
    return RetentionPolicy(
      maxAge: Duration(milliseconds: maxAge.toInt()),
      filesOnly: settings.flag('RetentionPolicy_FilesOnly'),
      excludePinned: settings.flag('RetentionPolicy_DoNotPrunePinned'),
      ignoreThreads: settings.flag(
        'RetentionPolicy_DoNotPruneThreads',
        orElse: true,
      ),
      ignoreDiscussion: ignoreDiscussion,
    );
  }

  /// Czy polityka usuwa wiadomości takie jak [message] (bez względu na wiek), jak zapytanie
  /// `findByIdPinnedTimestampLimitAndUsers` serwera.
  bool covers(Message message) =>
      !filesOnly &&
      !(excludePinned && message.pinned) &&
      !(ignoreDiscussion && message.discussionId != null) &&
      !(ignoreThreads && (message.threadId != null || message.threadCount > 0));

  /// Czy [message] usunięta w chwili [deletedAt] mogła zniknąć przez politykę: jest objęta
  /// polityką i była wtedy starsza niż limit.
  bool expiredAt(Message message, DateTime deletedAt) =>
      covers(message) && !message.ts.isAfter(deletedAt.subtract(maxAge));
}
