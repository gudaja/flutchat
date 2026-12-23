import 'package:flutter/services.dart';

/// Ikony paska stanu czytelne na tle o jasności [background]: jasne na ciemnym, ciemne na
/// jasnym. Android czyta `statusBarIconBrightness`, iOS `statusBarBrightness` (jasność tła).
/// Pozostałe pola zostają bez zmian (`null`).
SystemUiOverlayStyle statusBarOver(Brightness background) =>
    SystemUiOverlayStyle(
      statusBarIconBrightness: background == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: background,
    );
