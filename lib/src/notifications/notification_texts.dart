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
    required this.invitation,
    this.language = 'pl',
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
    invitation: (inviter) => inviter == null
        ? 'Nowe zaproszenie do rozmowy'
        : '$inviter zaprasza do rozmowy',
  );

  /// Nazwa aplikacji (nadawca powiadomień, podpowiedź ikony w zasobniku).
  final String appName;

  /// Kod języka napisów (atrybut `lang` powiadomienia w przeglądarce).
  final String language;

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

  /// Treść powiadomienia o zaproszeniu do pokoju (RL-15); null: bez nazwy zapraszającego
  /// (ukryta treść).
  final String Function(String? inviter) invitation;

  String status(UserPresence presence) => switch (presence) {
    UserPresence.online => statusOnline,
    UserPresence.away => statusAway,
    UserPresence.busy => statusBusy,
    UserPresence.offline => statusOffline,
  };
}
