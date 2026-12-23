import 'package:flutchat/src/room/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Dzień kalendarzowy w strefie, w której liczymy separatory.
@immutable
final class CalendarDay implements Comparable<CalendarDay> {
  const CalendarDay(this.year, this.month, this.day);

  factory CalendarDay.of(DateTime wallClock) =>
      CalendarDay(wallClock.year, wallClock.month, wallClock.day);

  final int year;
  final int month;
  final int day;

  /// Północ tego dnia jako czas lokalny, np. do formatowania przez `intl`.
  DateTime get asDateTime => DateTime(year, month, day);

  @override
  int compareTo(CalendarDay other) => year != other.year
      ? year.compareTo(other.year)
      : month != other.month
      ? month.compareTo(other.month)
      : day.compareTo(other.day);

  @override
  bool operator ==(Object other) =>
      other is CalendarDay &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  String _two(int value) => value.toString().padLeft(2, '0');

  @override
  String toString() => '$year-${_two(month)}-${_two(day)}';
}

/// Element osi rozmowy. [key] jest stały między przebudowami listy, np. dla kluczy widżetów.
@immutable
sealed class TimelineItem {
  const TimelineItem();

  String get key;
}

/// Zwykła wiadomość (także wysyłana i nieudana, patrz [Message.delivery]).
final class MessageItem extends TimelineItem {
  const MessageItem(this.message, {this.continuation = false});

  final Message message;

  /// Kolejna wiadomość tego samego autora w grupie: bez nagłówka z nazwą i awatarem.
  /// Fałsz oznacza pierwszą wiadomość grupy.
  final bool continuation;

  @override
  String get key => message.id;

  @override
  bool operator ==(Object other) =>
      other is MessageItem &&
      other.continuation == continuation &&
      other.message == message;

  @override
  int get hashCode => Object.hash(message, continuation);

  @override
  String toString() =>
      'MessageItem(${message.id}${continuation ? ', ciąg dalszy' : ''})';
}

/// Typy z `t`, które web pokazuje jak zwykłą wiadomość, z autorem i treścią.
const _messageLikeTypes = {'discussion-created', 'videoconf'};

/// Wiadomość systemowa ([Message.isSystem]); tekst wybiera interfejs po [Message.systemType].
final class SystemMessageItem extends TimelineItem {
  const SystemMessageItem(this.message);

  final Message message;

  @override
  String get key => message.id;

  @override
  bool operator ==(Object other) =>
      other is SystemMessageItem && other.message == message;

  @override
  int get hashCode => message.hashCode;

  @override
  String toString() =>
      'SystemMessageItem(${message.id}, ${message.systemType})';
}

/// Wiadomość widoczna tylko dla mnie (komunikat komendy albo odpowiedź serwera), nie
/// zapisana w pokoju; można ją zamknąć.
final class EphemeralItem extends TimelineItem {
  const EphemeralItem(this.message);

  final Message message;

  @override
  String get key => 'ephemeral:${message.id}';

  @override
  bool operator ==(Object other) =>
      other is EphemeralItem && other.message == message;

  @override
  int get hashCode => Object.hash(EphemeralItem, message);

  @override
  String toString() => 'EphemeralItem(${message.id})';
}

/// Oś [items] (od najnowszej) z wiadomościami [ephemeral] wplecionymi według czasu: każda
/// zaraz za najnowszą wiadomością (także efemeryczną) nie nowszą od niej, więc w dniu tej
/// wiadomości. Wiadomość tuż nad efemeryczną zaczyna nową grupę z nagłówkiem autora.
List<TimelineItem> withEphemeral(
  List<TimelineItem> items,
  List<Message> ephemeral,
) {
  if (ephemeral.isEmpty) return items;
  final result = [...items];
  for (final message in ephemeral) {
    final found = result.indexWhere(
      (item) => switch (item) {
        MessageItem(message: final m) ||
        SystemMessageItem(message: final m) ||
        EphemeralItem(message: final m) => !m.ts.isAfter(message.ts),
        _ => false,
      },
    );
    final at = found < 0 ? result.length : found;
    result.insert(at, EphemeralItem(message));
    if (at > 0) {
      if (result[at - 1] case MessageItem(
        message: final newer,
        continuation: true,
      )) {
        result[at - 1] = MessageItem(newer);
      }
    }
  }
  return List.unmodifiable(result);
}

/// Początek dnia: stoi nad pierwszą (najstarszą) wiadomością danego dnia.
final class DaySeparator extends TimelineItem {
  const DaySeparator(this.day);

  final CalendarDay day;

  @override
  String get key => 'day:$day';

  @override
  bool operator ==(Object other) => other is DaySeparator && other.day == day;

  @override
  int get hashCode => day.hashCode;

  @override
  String toString() => 'DaySeparator($day)';
}

/// Granica nieprzeczytanych: stoi nad pierwszą nieprzeczytaną wiadomością.
final class UnreadSeparator extends TimelineItem {
  const UnreadSeparator();

  @override
  String get key => 'unread';

  @override
  bool operator ==(Object other) => other is UnreadSeparator;

  @override
  int get hashCode => (UnreadSeparator).hashCode;

  @override
  String toString() => 'UnreadSeparator()';
}

/// Czy [current] jest kolejną wiadomością grupy, którą zaczęła [previous] (starsza, tuż przed nią).
///
/// Jak w oryginale (`isMessageSequential` w web, `isSameUser` w mobile): ten sam autor i alias,
/// żadna nie jest systemowa ani odpowiedzią w wątku, obie dają się grupować (`groupable`),
/// odstęp krótszy niż `Message_GroupingPeriod`. Dzień i separator nieprzeczytanych sprawdza
/// [buildTimeline].
///
/// W widoku wątku ([inThread]) odpowiedzi grupują się jak zwykłe wiadomości.
bool isSequential(
  Message previous,
  Message current,
  Duration period, {
  bool inThread = false,
}) {
  if (previous.isSystem || current.isSystem) return false;
  if (!inThread && (previous.isThreadReply || current.isThreadReply)) {
    return false;
  }
  if (!previous.groupable || !current.groupable) return false;
  if (previous.author.id != current.author.id) return false;
  if (previous.alias != current.alias) return false;
  final gap = current.ts.difference(previous.ts);
  return !gap.isNegative && gap < period;
}

/// Pierwsza (najstarsza) cudza zwykła wiadomość nowsza niż [lastSeen]. [messages] od najnowszej.
String? firstUnreadId(
  List<Message> messages, {
  required String ownUserId,
  required DateTime? lastSeen,
}) {
  if (lastSeen == null) return null;
  String? found;
  for (final message in messages) {
    if (!message.ts.isAfter(lastSeen)) break;
    if (message.author.id != ownUserId &&
        !message.isSystem &&
        message.delivery == DeliveryStatus.sent) {
      found = message.id;
    }
  }
  return found;
}

/// Buduje oś do narysowania z wiadomości pokoju (od najnowszej). Wynik też od najnowszej.
///
/// - Separator dnia stoi nad najstarszą wiadomością każdego dnia, liczonego w strefie [toLocal].
/// - Separator nieprzeczytanych stoi nad [unreadId] (patrz [firstUnreadId]).
/// - Wiadomość tuż pod którymkolwiek separatorem zaczyna nową grupę.
/// - Typy systemowe z [hiddenSystemTypes] (`Hide_System_Messages`) są pomijane.
/// - [inThread]: odpowiedzi wątku, grupowane między sobą (patrz [isSequential]).
List<TimelineItem> buildTimeline(
  List<Message> messages, {
  Duration groupingPeriod = const Duration(minutes: 5),
  String? unreadId,
  LocalTime toLocal = deviceLocalTime,
  Set<String> hiddenSystemTypes = const {},
  bool inThread = false,
}) {
  final items = <TimelineItem>[];
  Message? previous;
  CalendarDay? previousDay;
  for (final message in messages.reversed) {
    if (message.isSystem && hiddenSystemTypes.contains(message.systemType)) {
      continue;
    }
    final day = CalendarDay.of(toLocal(message.ts));
    final newDay = day != previousDay;
    final unread = message.id == unreadId;
    if (newDay) items.add(DaySeparator(day));
    if (unread) items.add(const UnreadSeparator());
    // Utworzenie dyskusji i rozmowę wideo serwer rejestruje jako zwykłe wiadomości
    // (`system: false`): mają nagłówek autora i kafelek dyskusji albo blok rozmowy.
    if (message.isSystem && !_messageLikeTypes.contains(message.systemType)) {
      items.add(SystemMessageItem(message));
    } else {
      final before = previous;
      items.add(
        MessageItem(
          message,
          continuation:
              !newDay &&
              !unread &&
              before != null &&
              isSequential(before, message, groupingPeriod, inThread: inThread),
        ),
      );
    }
    previous = message;
    previousDay = day;
  }
  return items.reversed.toList(growable: false);
}

/// Typy wiadomości systemowych ukryte ustawieniem serwera `Hide_System_Messages`.
Set<String> hiddenSystemTypes(ServerSettings settings) =>
    switch (settings.values['Hide_System_Messages']) {
      final List<Object?> types => {...types.whereType<String>()},
      _ => const {},
    };
