import 'package:material_ui/material_ui.dart';

/// Liczy otwarte menu i okna ([PopupRoute]) nawigatora głównego. Baner powiadomień leży
/// nad nawigatorem, więc bez tego zasłaniałby menu konta i inne menu przy górnym pasku.
class PopupTracker extends NavigatorObserver {
  final ValueNotifier<int> open = ValueNotifier(0);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) open.value++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) open.value--;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) open.value--;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute is PopupRoute) open.value--;
    if (newRoute is PopupRoute) open.value++;
  }
}
