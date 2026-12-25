import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('flutchat/network');

final StreamController<void> _changes = StreamController<void>.broadcast(
  onListen: () => _channel.setMethodCallHandler((call) async {
    if (call.method == 'changed') _changes.add(null);
    return null;
  }),
  onCancel: () => _channel.setMethodCallHandler(null),
);

/// Zmiany tras sieciowych z runnera Linuksa (`linux/runner/my_application.cc`).
///
/// `connectivity_plus` na Linuksie zgłasza tylko zmianę dostępu do internetu, więc nie widzi
/// włączenia ani rozłączenia VPN, gdy zwykła sieć działa dalej. Na innych platformach pusty.
Stream<void> networkRoutes() =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.linux
    ? _changes.stream
    : const Stream.empty();
