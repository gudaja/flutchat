import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Lista pokoi stoi obok treści (od `RcBreakpoints.md`, jak w oryginale); na węższym oknie
/// jest szufladą. Próg i szerokości listy zna `RcRoomListPane`, tu tylko pytanie o układ.
bool isWideLayout(BuildContext context) => !RcRoomListPane.usesDrawer(context);

/// Klawiatura ekranowa zostawia mniej miejsca, niż zajmują górne paski, nagłówek pokoju
/// i pole wiadomości razem (telefon w poziomie, podział ekranu). Paski nad rozmową chowają
/// się wtedy, żeby pole i choć część rozmowy zostały nad klawiaturą.
bool keyboardCrowded(BuildContext context) {
  final keyboard = MediaQuery.viewInsetsOf(context).bottom;
  if (keyboard <= 0) return false;
  final m = RcMetrics.of(context);
  final free = MediaQuery.sizeOf(context).height - keyboard;
  return free <
      m.topBarHeight * 2 +
          m.roomHeaderHeight +
          m.composerFrameHeight +
          m.composerMaxHeight;
}
