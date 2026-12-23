export 'package:flutchat/src/notifications/platform_factory_stub.dart'
    if (dart.library.io) 'package:flutchat/src/notifications/platform_factory_io.dart'
    if (dart.library.js_interop) 'package:flutchat/src/notifications/platform_factory_web.dart';
export 'package:flutchat/src/notifications/unavailable_platform.dart';
