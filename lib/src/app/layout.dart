import 'package:material_ui/material_ui.dart';

/// Od tej szerokości okna lista pokoi i pokój są obok siebie. Jedyne miejsce z tym progiem.
const wideLayoutMinWidth = 840.0;

/// Szerokość listy pokoi w układzie szerokim.
const roomListPaneWidth = 360.0;

bool isWideLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= wideLayoutMinWidth;
