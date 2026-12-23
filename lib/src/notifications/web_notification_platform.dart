import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';

@JS('Notification')
extension type _Notification._(JSObject _) implements JSObject {
  external factory _Notification(String title, _Options options);

  external static String get permission;
  external static JSPromise<JSString> requestPermission();

  external set onclick(JSFunction? handler);
  external set onclose(JSFunction? handler);
  external void close();
}

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({
    String body,
    String tag,
    bool silent,
    bool renotify,
    String lang,
  });
}

/// Powiadomienia przeglądarki przez `Notification` API (bez service workera): działają przy
/// otwartej karcie w bezpiecznym kontekście (HTTPS albo localhost). Zgoda tylko po działaniu
/// użytkownika. Szybkiej odpowiedzi przeglądarki nie mają.
class WebNotificationPlatform implements NotificationPlatform {
  final _responses = StreamController<NotificationResponse>.broadcast();
  final _open = <int, _Notification>{};
  String _lang = 'pl';

  static bool get _supported => globalContext.has('Notification');

  @override
  NotificationCapabilities get capabilities => const NotificationCapabilities(
    permissionNeedsUserGesture: true,
    asksPermission: true,
  );

  @override
  Future<bool> initialize(NotificationTexts texts) async => _supported;

  @override
  void updateTexts(NotificationTexts texts) {}

  @override
  Future<NotificationPermission> checkPermission() async => _supported
      ? _parse(_Notification.permission)
      : NotificationPermission.unavailable;

  @override
  Future<NotificationPermission> requestPermission() async {
    if (!_supported) return NotificationPermission.unavailable;
    final result = await _Notification.requestPermission().toDart;
    return _parse(result.toDart);
  }

  static NotificationPermission _parse(String value) => switch (value) {
    'granted' => NotificationPermission.granted,
    'denied' => NotificationPermission.denied,
    _ => NotificationPermission.notDetermined,
  };

  @override
  Future<void> show(SystemNotification n) async {
    // `tag` zastępuje powiadomienie pokoju także po przeładowaniu karty.
    final notification = _Notification(
      n.title,
      _Options(
        body: n.body,
        tag: '${n.id}',
        silent: n.silent,
        renotify: true,
        lang: _lang,
      ),
    );
    _open.remove(n.id)?.onclose = null;
    _open[n.id] = notification;
    notification
      ..onclick = (JSAny _) {
        globalContext.callMethod('focus'.toJS);
        notification.close();
        _responses.add(NotificationResponse(payload: n.payload));
      }.toJS
      ..onclose = (JSAny _) {
        if (identical(_open[n.id], notification)) _open.remove(n.id);
      }.toJS;
  }

  @override
  Future<void> cancel(int id) async => _open.remove(id)?.close();

  @override
  Stream<NotificationResponse> get responses => _responses.stream;

  @override
  Future<List<NotificationResponse>> launchResponses() async => const [];

  /// Język powiadomień (atrybut `lang`).
  set language(String code) => _lang = code;
}
