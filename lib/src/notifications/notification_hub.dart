import 'dart:async';

import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutter/foundation.dart';

/// Obsługa kliknięcia albo odpowiedzi w koncie, do którego należy powiadomienie.
typedef NotificationResponseHandler = void Function(
  NotificationTarget target,
  NotificationResponse response,
);

/// Wspólna dla wszystkich kont obsługa powiadomień systemowych: jedna platforma na proces,
/// zgoda, dostępność usługi i przekazywanie kliknięć do konta z [NotificationPayload].
///
/// Kliknięcie, które przyszło, zanim konto się zarejestrowało (np. start aplikacji
/// z powiadomienia, kiedy konto jeszcze się otwiera), czeka na [register].
class NotificationHub {
  NotificationHub(
    this._platform, {
    NotificationTexts? texts,
    this.onActivate,
    void Function(String message)? log,
    DateTime Function()? clock,
    this._retryAfter = const Duration(seconds: 30),
  }) : _texts = texts ?? NotificationTexts.polish,
       _log = log ?? debugPrint,
       _clock = clock ?? DateTime.now;

  final NotificationPlatform _platform;
  NotificationTexts _texts;
  final void Function(String message) _log;
  final DateTime Function() _clock;

  /// Po nieudanym pokazaniu tyle czekamy z następną próbą (do tego czasu banery).
  final Duration _retryAfter;
  DateTime? _retryAt;

  /// Kliknięto powiadomienie: aplikacja powinna pokazać okno (zasobnik, tło).
  final void Function()? onActivate;

  final _handlers = <String, NotificationResponseHandler>{};
  final _pending = <(NotificationTarget, NotificationResponse)>[];
  StreamSubscription<NotificationResponse>? _responses;
  Future<void>? _initialized;
  bool _available = false;
  bool _closed = false;

  /// Zgoda; [NotificationPermission.unavailable], gdy usługa nie działa.
  final ValueNotifier<NotificationPermission> permission = ValueNotifier(
    NotificationPermission.notDetermined,
  );

  NotificationCapabilities get capabilities => _platform.capabilities;

  /// Czy można teraz pokazać powiadomienie systemowe.
  bool get systemAvailable =>
      _available &&
      permission.value == NotificationPermission.granted &&
      (_retryAt == null || !_clock().isBefore(_retryAt!));

  /// Napisy w nowym języku dla kolejnych powiadomień (kategorie macOS i iOS zostają do
  /// ponownego uruchomienia, bo system zapamiętuje je przy starcie).
  void updateTexts(NotificationTexts texts) {
    _texts = texts;
    if (_initialized != null) _platform.updateTexts(texts);
  }

  /// Uruchamia platformę, odczytuje zgodę i kliknięcie, które uruchomiło aplikację.
  /// Kolejne wywołania czekają na pierwsze. Nie rzuca.
  Future<void> initialize() => _initialized ??= _initialize();

  Future<void> _initialize() async {
    try {
      _available = await _platform.initialize(_texts);
    } on Object catch (error) {
      _log('Powiadomienia: brak usługi (${error.runtimeType})');
      _available = false;
    }
    if (_closed) return;
    if (!_available) {
      permission.value = NotificationPermission.unavailable;
      return;
    }
    _responses = _platform.responses.listen(_route, onError: (Object _) {});
    final granted = await _guard(
      _platform.checkPermission,
      NotificationPermission.unavailable,
    );
    // Zamknięty w czasie startu platformy (np. koniec aplikacji): bez dalszych zmian.
    if (_closed) return;
    permission.value = granted;
    final launch = await _guard(
      _platform.launchResponses,
      const <NotificationResponse>[],
    );
    if (_closed) return;
    launch.forEach(_route);
  }

  /// Prosi o zgodę. Tam, gdzie wolno to zrobić tylko po działaniu użytkownika (przeglądarka),
  /// bez [userInitiated] nie robi nic i zwraca stan bieżący.
  Future<NotificationPermission> requestPermission({
    bool userInitiated = false,
  }) async {
    await initialize();
    if (!_available) return permission.value;
    if (permission.value == NotificationPermission.granted) {
      return permission.value;
    }
    if (capabilities.permissionNeedsUserGesture && !userInitiated) {
      return permission.value;
    }
    final result = await _guard(
      _platform.requestPermission,
      NotificationPermission.unavailable,
    );
    if (!_closed) permission.value = result;
    return result;
  }

  /// Zapytanie o zgodę po zalogowaniu tam, gdzie system tego wymaga (Android 13+, iOS,
  /// macOS); w przeglądarce czeka na przycisk ([requestPermission] z `userInitiated`).
  Future<NotificationPermission> askPermissionIfNeeded() async {
    await initialize();
    if (permission.value != NotificationPermission.notDetermined ||
        !capabilities.asksPermission) {
      return permission.value;
    }
    return requestPermission();
  }

  /// Rejestruje konto; od razu dostaje kliknięcia, które na nie czekały. Wywołanie zwróconej
  /// funkcji wyrejestrowuje.
  void Function() register(
    String accountKey,
    NotificationResponseHandler handler,
  ) {
    _handlers[accountKey] = handler;
    final waiting = _pending
        .where((p) => p.$1.accountKey == accountKey)
        .toList();
    _pending.removeWhere((p) => p.$1.accountKey == accountKey);
    for (final (target, response) in waiting) {
      handler(target, response);
    }
    return () {
      if (identical(_handlers[accountKey], handler)) {
        _handlers.remove(accountKey);
      }
    };
  }

  /// Fałsz, gdy nie udało się pokazać: usługa przestała działać albo nie ma zgody.
  Future<bool> show(SystemNotification notification) async {
    await initialize();
    if (_closed || !systemAvailable) return false;
    try {
      await _platform.show(notification);
      _retryAt = null;
      return true;
    } on Object catch (error) {
      // Np. demon powiadomień zniknął w trakcie pracy (restart, zmiana sesji): przez chwilę
      // banery, potem kolejna próba, bo demon zwykle wraca.
      _log('Powiadomienia: nie udało się pokazać (${error.runtimeType})');
      _retryAt = _clock().add(_retryAfter);
      return false;
    }
  }

  Future<void> cancel(int id) async {
    if (!_available) return;
    try {
      await _platform.cancel(id);
    } on Object catch (error) {
      _log('Powiadomienia: nie udało się usunąć (${error.runtimeType})');
    }
  }

  void _route(NotificationResponse response) {
    final target = NotificationPayload.decode(response.payload);
    if (target == null) return;
    if (!response.isReply) onActivate?.call();
    final handler = _handlers[target.accountKey];
    if (handler != null) {
      handler(target, response);
    } else {
      // Najnowsze kliknięcie wystarczy; odpowiedzi zachowujemy wszystkie.
      if (!response.isReply) {
        _pending.removeWhere(
          (p) => p.$1.accountKey == target.accountKey && !p.$2.isReply,
        );
      }
      _pending.add((target, response));
    }
  }

  Future<T> _guard<T>(Future<T> Function() call, T orElse) async {
    try {
      return await call();
    } on Object catch (error) {
      _log('Powiadomienia: ${error.runtimeType}');
      return orElse;
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _responses?.cancel();
    _handlers.clear();
    permission.dispose();
  }
}
