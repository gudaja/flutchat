import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/text/moment_format.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:rc_core/rc_core.dart';

/// Formaty czasu i daty wiadomości z ustawień serwera, w zapisie moment.js.
@immutable
final class MessageDateFormats {
  const MessageDateFormats({this.time = 'LT', this.date = 'LL'});

  /// `Message_TimeFormat` (domyślnie `LT`) i `Message_DateFormat` (domyślnie `LL`).
  factory MessageDateFormats.fromSettings(ServerSettings settings) =>
      MessageDateFormats(
        time: settings.text('Message_TimeFormat', orElse: 'LT'),
        date: settings.text('Message_DateFormat', orElse: 'LL'),
      );

  /// Godzina przy wiadomości.
  final String time;

  /// Pełna data, np. w separatorze dnia.
  final String date;

  @override
  bool operator ==(Object other) =>
      other is MessageDateFormats && other.time == time && other.date == date;

  @override
  int get hashCode => Object.hash(time, date);

  @override
  String toString() => 'MessageDateFormats($time, $date)';
}

// Formatery są drogie w tworzeniu, a ekran formatuje setki dat tymi samymi wzorcami.
final _cache = <(String, String, String), MomentFormat>{};

MomentFormat _format(String pattern, String locale, String fallback) {
  final key = (pattern, locale, fallback);
  final cached = _cache[key];
  if (cached != null) return cached;
  if (_cache.length > 32) _cache.clear();
  return _cache[key] = MomentFormat(
    pattern,
    locale: locale,
    fallback: fallback,
  );
}

/// Liczba dni kalendarzowych od [from] do [to] (ujemna, gdy [to] jest wcześniej).
int _daysBetween(CalendarDay from, CalendarDay to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

String _capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// Godzina przy wiadomości według `Message_TimeFormat`; nieznany wzorzec daje format
/// godziny języka. [toLocal] wybiera strefę (domyślnie urządzenia).
String messageTimeText(
  AppLocalizations l10n,
  DateTime ts, {
  MessageDateFormats formats = const MessageDateFormats(),
  LocalTime toLocal = deviceLocalTime,
}) => _format(formats.time, l10n.localeName, 'LT').format(toLocal(ts));

/// Data dnia według `Message_DateFormat`; nieznany wzorzec daje pełną datę języka.
String messageDateText(
  AppLocalizations l10n,
  CalendarDay day, {
  MessageDateFormats formats = const MessageDateFormats(),
}) => _format(formats.date, l10n.localeName, 'LL').format(day.asDateTime);

/// Separator dnia na osi rozmowy: „Dzisiaj”, „Wczoraj”, a dalej pełna data.
///
/// [now] pochodzi z zegara ekranu ([RoomClock.now]), [toLocal] to ta sama strefa, w
/// której oś liczy dni.
String daySeparatorText(
  AppLocalizations l10n,
  CalendarDay day, {
  required DateTime now,
  LocalTime toLocal = deviceLocalTime,
  MessageDateFormats formats = const MessageDateFormats(),
}) => switch (_daysBetween(day, CalendarDay.of(toLocal(now)))) {
  0 => l10n.dateToday,
  1 => l10n.dateYesterday,
  _ => messageDateText(l10n, day, formats: formats),
};

/// Czas ostatniej wiadomości na liście pokoi, jak w aplikacji mobilnej oryginału:
/// dziś godzina, wczoraj „Wczoraj”, w ostatnim tygodniu nazwa dnia, dalej krótka data.
/// Formaty języka, nie serwera.
String roomListTimeText(
  AppLocalizations l10n,
  DateTime at, {
  required DateTime now,
  LocalTime toLocal = deviceLocalTime,
}) {
  final wall = toLocal(at);
  final days = _daysBetween(CalendarDay.of(wall), CalendarDay.of(toLocal(now)));
  final locale = l10n.localeName;
  return switch (days) {
    0 => DateFormat.jm(locale).format(wall),
    1 => l10n.dateYesterday,
    >= 2 && <= 6 => _capitalized(DateFormat.EEEE(locale).format(wall)),
    _ => DateFormat.yMd(locale).format(wall),
  };
}

/// Opis edycji, np. „Edytowano dzisiaj o 14:05 przez anna”, albo null, gdy wiadomość nie
/// była edytowana. Kto edytował, widać tylko, gdy to ktoś inny niż autor.
String? editedText(
  AppLocalizations l10n,
  Message message, {
  required DateTime now,
  LocalTime toLocal = deviceLocalTime,
  MessageDateFormats formats = const MessageDateFormats(),
  bool useRealName = false,
}) {
  final editedAt = message.editedAt;
  if (editedAt == null) return null;
  final day = CalendarDay.of(toLocal(editedAt));
  final time = messageTimeText(
    l10n,
    editedAt,
    formats: formats,
    toLocal: toLocal,
  );
  final text = switch (_daysBetween(day, CalendarDay.of(toLocal(now)))) {
    0 => l10n.messageEditedToday(time),
    1 => l10n.messageEditedYesterday(time),
    _ => l10n.messageEditedOn(
      messageDateText(l10n, day, formats: formats),
      time,
    ),
  };
  final editor = message.editedBy;
  if (editor == null || editor.id == message.author.id) return text;
  return l10n.messageEditedBy(
    text,
    editor.displayName(useRealName: useRealName),
  );
}
