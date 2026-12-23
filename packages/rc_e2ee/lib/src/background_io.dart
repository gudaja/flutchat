import 'dart:async';
import 'dart:isolate';

/// Uruchamia [task] w osobnym izolacie. Wynik musi dać się przesłać między izolatami.
Future<T> runInBackground<T>(FutureOr<T> Function() task) => Isolate.run(task);
