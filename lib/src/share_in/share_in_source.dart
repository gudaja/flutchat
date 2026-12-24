import 'dart:async';

import 'package:flutchat/src/share_in/shared_content.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Odbiór czekających paczek: katalog kopii i paczki w kolejności przyjścia.
typedef ShareTake = ({String root, List<SharedBatch> batches});

/// Skąd przychodzą udostępnienia z innych aplikacji. Na Androidzie [ChannelShareInSource];
/// testy podają atrapę.
abstract interface class ShareInSource {
  /// Sygnał, że czekają nowe paczki (do odebrania przez [take]).
  Stream<void> get available;

  /// Oddaje wszystkie czekające paczki (także tę z zimnego startu) i o nich zapomina.
  Future<ShareTake> take();
}

/// Kanał `flutchat/share_in` (`android/app/src/main/kotlin/.../ShareInChannel.kt`).
class ChannelShareInSource implements ShareInSource {
  ChannelShareInSource([
    this._channel = const MethodChannel('flutchat/share_in'),
  ]) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'available') _available.add(null);
    });
  }

  final MethodChannel _channel;
  final _available = StreamController<void>.broadcast(sync: true);

  @override
  Stream<void> get available => _available.stream;

  @override
  Future<ShareTake> take() async {
    final Object? raw;
    try {
      raw = await _channel.invokeMethod<Object?>('take');
    } on PlatformException catch (error) {
      debugPrint('Udostępnianie: ${error.code}');
      return (root: '', batches: const <SharedBatch>[]);
    } on MissingPluginException {
      return (root: '', batches: const <SharedBatch>[]);
    }
    return parseShareTake(raw);
  }
}

/// Odpowiedź `take` z kanału; paczki o złej postaci są pomijane.
@visibleForTesting
ShareTake parseShareTake(Object? raw) {
  if (raw is! Map || raw['root'] is! String) {
    return (root: '', batches: const <SharedBatch>[]);
  }
  final root = raw['root'] as String;
  final list = raw['batches'];
  return (
    root: root,
    batches: [
      if (list is List)
        for (final item in list) ?parseSharedBatch(item, root: root),
    ],
  );
}
