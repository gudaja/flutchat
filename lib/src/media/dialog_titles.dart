import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutter/foundation.dart';

/// Tytuły systemowych okien wyboru i zapisu pliku. `file_picker` ma w Windows i na Linuksie
/// własne, tylko angielskie; gdzie indziej (null) tytuł daje system.
///
/// Okna otwierają też miejsca bez [AppLocalizations] pod ręką, więc tytuły ustawia start
/// aplikacji i zmiana języka.
abstract final class DialogTitles {
  static String? _open;
  static String? _save;

  static String? get open => _open;
  static String? get save => _save;

  static void update(AppLocalizations l10n) {
    final custom =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);
    _open = custom ? l10n.dialogOpenFile : null;
    _save = custom ? l10n.dialogSaveFile : null;
  }
}
