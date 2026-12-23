import 'dart:async';

/// W przeglądarce WebCrypto i tak liczy poza wątkiem strony.
Future<T> runInBackground<T>(FutureOr<T> Function() task) async => task();
