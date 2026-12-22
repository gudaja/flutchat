import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rc_core/rc_core.dart';

final pl = lookupAppLocalizations(const Locale('pl'));
final en = lookupAppLocalizations(const Locale('en'));

/// Dane dat `intl` dla obu języków; w aplikacji wczytuje je `flutter_localizations`.
Future<void> loadDateSymbols() async {
  await initializeDateFormatting('pl');
  await initializeDateFormatting('en');
}

const jan = UserRef(id: 'u-jan', username: 'jan', name: 'Jan Kowalski');
const anna = UserRef(id: 'u-anna', username: 'anna', name: 'Anna Nowak');

Message message({
  String id = 'm1',
  String text = '',
  String? type,
  UserRef author = jan,
  DateTime? ts,
  List<Object?>? md,
  List<Attachment> attachments = const [],
  List<MessageFile> files = const [],
  Map<String, Reaction> reactions = const {},
  DateTime? editedAt,
  UserRef? editedBy,
  DeliveryStatus delivery = DeliveryStatus.sent,
  String? alias,
  int threadCount = 0,
}) => Message(
  id: id,
  rid: 'r1',
  text: text,
  ts: ts ?? DateTime.utc(2026, 12, 22, 13, 5),
  author: author,
  systemType: type,
  md: md,
  attachments: attachments,
  files: files,
  reactions: reactions,
  editedAt: editedAt,
  editedBy: editedBy,
  delivery: delivery,
  alias: alias,
  threadCount: threadCount,
);

/// Strefa UTC+2 (np. Warszawa latem) niezależnie od strefy maszyny.
DateTime plus2(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 2));

/// Strefa UTC−5 (np. Nowy Jork zimą).
DateTime minus5(DateTime instant) =>
    instant.toUtc().subtract(const Duration(hours: 5));

DateTime utc(DateTime instant) => instant.toUtc();
