import 'dart:async';

import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/links/link_source.dart';

/// Linki systemowe czekają na odblokowanie: źródło przekazuje je dalej dopiero, gdy
/// aplikacja jest otwarta (także link z zimnego startu, zanim wczytano zapis blokady).
class HeldLinkSource implements LinkSource {
  HeldLinkSource(this._source, this._lock);

  final LinkSource _source;
  final AppLockController _lock;

  @override
  Stream<Uri> get links {
    late StreamController<Uri> out;
    StreamSubscription<Uri>? subscription;
    final held = <Uri>[];

    void release() {
      if (_lock.isLocked || _lock.needsSetup || held.isEmpty) return;
      final ready = [...held];
      held.clear();
      ready.forEach(out.add);
    }

    out = StreamController<Uri>(
      onListen: () {
        _lock.addListener(release);
        subscription = _source.links.listen((uri) {
          held.add(uri);
          release();
        }, onError: out.addError);
      },
      onCancel: () async {
        _lock.removeListener(release);
        await subscription?.cancel();
      },
    );
    return out.stream;
  }
}
