import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Lista pokoi stoi obok treści (od `RcBreakpoints.md`, jak w oryginale); na węższym oknie
/// jest szufladą. Próg i szerokości listy zna `RcRoomListPane`, tu tylko pytanie o układ.
bool isWideLayout(BuildContext context) => !RcRoomListPane.usesDrawer(context);
