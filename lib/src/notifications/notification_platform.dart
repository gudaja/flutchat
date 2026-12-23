import 'dart:convert';

import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutter/foundation.dart';

/// Zgoda na powiadomienia systemowe.
enum NotificationPermission {
  granted,
  denied,

  /// Jeszcze nie pytano.
  notDetermined,

  /// Platforma albo przeglądarka nie ma powiadomień, albo usługa nie działa.
  unavailable,
}

/// Co potrafi platforma.
@immutable
final class NotificationCapabilities {
  const NotificationCapabilities({
    this.reply = false,
    this.permissionNeedsUserGesture = false,
    this.asksPermission = false,
  });

  /// Szybka odpowiedź z pola tekstowego w powiadomieniu.
  final bool reply;

  /// Prośbę o zgodę wolno wysłać tylko po działaniu użytkownika (przeglądarka).
  final bool permissionNeedsUserGesture;

  /// System pyta o zgodę (Android 13+, iOS, macOS, przeglądarka).
  final bool asksPermission;
}

/// Powiadomienie do pokazania przez system.
@immutable
final class SystemNotification {
  const SystemNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.payload,
    this.threadKey,
    this.silent = true,
    this.allowReply = false,
    this.count = 1,
  });

  /// To samo id zastępuje poprzednie powiadomienie (jedno na pokój).
  final int id;
  final String title;
  final String body;

  /// [NotificationPayload] zakodowany przez [NotificationPayload.encode].
  final String payload;

  /// Grupa powiadomień (konto), tam gdzie system grupuje.
  final String? threadKey;

  /// Bez dźwięku systemu.
  final bool silent;
  final bool allowReply;

  /// Ile wiadomości z pokoju zastąpiło to powiadomienie (licznik na Androidzie).
  final int count;

  @override
  bool operator ==(Object other) =>
      other is SystemNotification &&
      other.id == id &&
      other.title == title &&
      other.body == body &&
      other.payload == payload &&
      other.threadKey == threadKey &&
      other.silent == silent &&
      other.allowReply == allowReply &&
      other.count == count;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    body,
    payload,
    threadKey,
    silent,
    allowReply,
    count,
  );

  @override
  String toString() =>
      // Bez tytułu i treści: obiekt może trafić do logu albo raportu błędu.
      'SystemNotification($id, cicho: $silent, odpowiedź: $allowReply)';
}

/// Id akcji szybkiej odpowiedzi.
const replyActionId = 'reply';

/// Kliknięcie powiadomienia albo akcja z niego.
@immutable
final class NotificationResponse {
  const NotificationResponse({this.payload, this.actionId, this.input});

  final String? payload;

  /// Null albo pusty: kliknięcie w samo powiadomienie.
  final String? actionId;

  /// Tekst wpisany w polu odpowiedzi.
  final String? input;

  bool get isReply => actionId == replyActionId;

  @override
  bool operator ==(Object other) =>
      other is NotificationResponse &&
      other.payload == payload &&
      other.actionId == actionId &&
      other.input == input;

  @override
  int get hashCode => Object.hash(payload, actionId, input);

  @override
  String toString() => 'NotificationResponse($payload, $actionId)';
}

/// Dane w powiadomieniu: wystarczą, żeby po kliknięciu (także po starcie aplikacji
/// z powiadomienia) trafić do właściwego konta, pokoju, wątku i wiadomości.
abstract final class NotificationPayload {
  static String encode(NotificationTarget target) => jsonEncode({
    'a': target.accountKey,
    'r': target.rid,
    if (target.threadId != null) 't': target.threadId,
    if (target.messageId != null) 'm': target.messageId,
  });

  /// Null dla obcych albo uszkodzonych danych.
  static NotificationTarget? decode(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final data = jsonDecode(payload);
      if (data case {'a': final String account, 'r': final String rid}
          when account.isNotEmpty && rid.isNotEmpty) {
        return NotificationTarget(
          accountKey: account,
          rid: rid,
          threadId: data['t'] is String ? data['t'] as String : null,
          messageId: data['m'] is String ? data['m'] as String : null,
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// Stałe id powiadomienia pokoju w koncie (FNV-1a, 31 bitów): to samo po restarcie, więc
/// po ponownym uruchomieniu da się zastąpić albo usunąć powiadomienie sprzed restartu.
int notificationIdFor(String accountKey, String rid) {
  var hash = 0x811c9dc5;
  for (final unit in utf8.encode('$accountKey\u0000$rid')) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// Powiadomienia systemowe jednej platformy. Jedna instancja na proces (wtyczki systemowe są
/// pojedyncze); konta dzielą ją przez `NotificationHub`.
///
/// Metody nie powinny rzucać przy braku usługi: [initialize] zwraca wtedy fałsz, a [show]
/// może rzucić, co `NotificationHub` traktuje jak utratę usługi.
abstract interface class NotificationPlatform {
  NotificationCapabilities get capabilities;

  /// Fałsz: usługa nie działa (np. Linux bez demona powiadomień, przeglądarka bez API).
  Future<bool> initialize(NotificationTexts texts);

  /// Napisy w nowym języku (zmiana języka bez ponownego uruchomienia).
  void updateTexts(NotificationTexts texts);

  Future<NotificationPermission> checkPermission();

  /// Pyta o zgodę. W przeglądarce tylko w obsłudze kliknięcia użytkownika.
  Future<NotificationPermission> requestPermission();

  Future<void> show(SystemNotification notification);

  Future<void> cancel(int id);

  /// Kliknięcia i odpowiedzi, gdy aplikacja działa.
  Stream<NotificationResponse> get responses;

  /// Kliknięcie, które uruchomiło aplikację, i odpowiedzi zapisane, gdy aplikacja nie
  /// działała; pusta lista przy zwykłym starcie.
  Future<List<NotificationResponse>> launchResponses();
}
