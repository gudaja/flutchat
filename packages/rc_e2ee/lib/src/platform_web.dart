import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// `window.isSecureContext`: bez niego przeglądarka nie udostępnia `crypto.subtle` (HTTPS albo
/// `localhost`). Klient web Rocket.Chat wyłącza wtedy E2EE.
bool get isSecureContext =>
    globalContext.getProperty<JSBoolean?>('isSecureContext'.toJS)?.toDart ??
    false;
