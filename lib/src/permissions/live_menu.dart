import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rc_ui/rc_ui.dart';

/// Sekcje otwartego menu liczone od nowa przy każdym zdarzeniu ze strumieni (stan pokoju,
/// uprawnienia, przyciski aplikacji): zabrane uprawnienie od razu znika z otwartego menu,
/// a nadane się w nim pojawia, jak w web (`showRcMenu(live: …)`).
///
/// Po zamknięciu menu wywołaj [dispose].
final class LiveMenuSections<T> extends ValueNotifier<List<RcMenuSection<T>>> {
  LiveMenuSections(this._build, Iterable<Stream<Object?>> sources)
    : super(_build()) {
    for (final source in sources) {
      _subscriptions.add(
        source.listen((_) => value = _build(), onError: (Object _) {}),
      );
    }
  }

  final List<RcMenuSection<T>> Function() _build;
  final _subscriptions = <StreamSubscription<Object?>>[];

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
