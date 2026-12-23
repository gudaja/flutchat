import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Napisy powiadomień, zasobnika i menu. Aplikacja buduje je z `AppLocalizations`
/// (klucze w raporcie `docs/raporty/f5-powiadomienia.md`); [NotificationTexts.polish] służy
/// testom i jako zapas przed wczytaniem tłumaczeń.
@immutable
final class NotificationTexts {
  const NotificationTexts({
    required this.appName,
    required this.hiddenContent,
    required this.reply,
    required this.replyPlaceholder,
    required this.open,
    required this.channelName,
    required this.channelDescription,
    required this.trayShow,
    required this.trayHide,
    required this.trayQuit,
    required this.trayStatus,
    required this.statusOnline,
    required this.statusAway,
    required this.statusBusy,
    required this.statusOffline,
    required this.trayUnread,
  });

  static final polish = NotificationTexts(
    appName: 'flutchat',
    hiddenContent: 'Nowa wiadomość',
    reply: 'Odpowiedz',
    replyPlaceholder: 'Napisz odpowiedź…',
    open: 'Otwórz',
    channelName: 'Wiadomości',
    channelDescription: 'Nowe wiadomości i wzmianki',
    trayShow: 'Pokaż',
    trayHide: 'Ukryj',
    trayQuit: 'Zakończ',
    trayStatus: 'Status',
    statusOnline: 'Dostępny',
    statusAway: 'Zaraz wracam',
    statusBusy: 'Zajęty',
    statusOffline: 'Niewidoczny',
    trayUnread: (label) => 'Nieprzeczytane: $label',
  );

  /// Nazwa aplikacji (nadawca powiadomień, podpowiedź ikony w zasobniku).
  final String appName;

  /// Treść powiadomienia przy ukrytej treści.
  final String hiddenContent;

  /// Przycisk szybkiej odpowiedzi.
  final String reply;
  final String replyPlaceholder;

  /// Domyślna akcja (kliknięcie) tam, gdzie system pokazuje jej nazwę (Linux).
  final String open;

  /// Kanał powiadomień Androida.
  final String channelName;
  final String channelDescription;

  final String trayShow;
  final String trayHide;
  final String trayQuit;
  final String trayStatus;
  final String statusOnline;
  final String statusAway;
  final String statusBusy;
  final String statusOffline;

  /// Podpowiedź ikony w zasobniku przy nieprzeczytanych; argument: `3`, `•`.
  final String Function(String label) trayUnread;

  String status(UserPresence presence) => switch (presence) {
    UserPresence.online => statusOnline,
    UserPresence.away => statusAway,
    UserPresence.busy => statusBusy,
    UserPresence.offline => statusOffline,
  };
}
