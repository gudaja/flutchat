import 'package:connectivity_plus/connectivity_plus.dart';

/// Czy urządzenie ma tylko sieć komórkową (limit danych): najpierw stan bieżący, potem zmiany.
/// Gdy system tego nie podaje (np. brak usługi sieci), fałsz.
Stream<bool> meteredNetwork([Connectivity? connectivity]) async* {
  final source = connectivity ?? Connectivity();
  bool metered(List<ConnectivityResult> results) =>
      results.contains(ConnectivityResult.mobile) &&
      !results.contains(ConnectivityResult.wifi) &&
      !results.contains(ConnectivityResult.ethernet);
  try {
    yield metered(await source.checkConnectivity());
  } on Object {
    // Bez kanału do systemu nasłuch zmian zgłosiłby błąd poza tym strumieniem.
    yield false;
    return;
  }
  try {
    await for (final results in source.onConnectivityChanged) {
      yield metered(results);
    }
  } on Object {
    // Bez usługi sieci zmian nie będzie: zostaje ostatni stan.
  }
}
