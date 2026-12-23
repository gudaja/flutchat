import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:material_ui/material_ui.dart';

/// Treść panelu: zwykle `RcContextualBar` z [RoomPanelArgs.close] jako zamknięciem.
/// Cubity pokoju i `RoomScope` są w [context].
typedef RoomPanelBuilder = Widget Function(
  BuildContext context,
  RoomPanelArgs args,
);

/// Grupa w menu „więcej” nagłówka, jak `type` akcji w oryginale.
enum RoomPanelSection { general, organization, customization }

/// Co ekran pokoju daje budowniczemu panelu.
@immutable
final class RoomPanelArgs {
  const RoomPanelArgs({
    required this.rid,
    required this.param,
    required this.close,
    required this.open,
  });

  final String rid;

  /// Ostatni człon adresu, np. id wątku albo login; null bez parametru.
  final String? param;

  /// Zamyka panel i oddaje fokus temu, co go otworzyło.
  final VoidCallback close;

  /// Otwiera inny panel tego pokoju w miejscu bieżącego (np. edycję z informacji).
  final void Function(String panelId, {String? param}) open;
}

/// Panel boczny pokoju i jego akcja w nagłówku.
@immutable
final class RoomPanel {
  const RoomPanel({
    required this.id,
    required this.icon,
    required this.label,
    required this.builder,
    this.order,
    this.section = RoomPanelSection.general,
    this.visible = _always,
    this.badge,
    this.takesFocus = true,
    this.local = false,
  });

  /// Człon adresu: `/pokoj/<rid>/<id>`.
  final String id;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;

  /// Miejsce akcji w nagłówku (jak `order` w oryginale); null: panel otwiera się tylko
  /// z innego miejsca (np. wątek z wiadomości).
  final int? order;
  final RoomPanelSection section;

  /// Czy panel jest dostępny w tym pokoju: uprawnienia, ustawienia serwera, typ pokoju.
  final bool Function(RoomRules rules) visible;

  /// Plakietka na akcji w nagłówku (np. nieprzeczytane wątki); null bez plakietki.
  final Widget? Function(BuildContext context, RoomRules rules)? badge;

  /// Czy otwarty panel dostaje fokus. Panel aplikacji otwiera się bez działania
  /// użytkownika (odpowiedź aplikacji), więc obok rozmowy fokusu nie zabiera.
  final bool takesFocus;

  /// Null, dopóki panel nie ma treści: wtedy jest niewidoczny.
  final RoomPanelBuilder? builder;

  /// Działa na danych z urządzenia, więc także w opuszczonym pokoju (ARC-09).
  final bool local;

  bool availableIn(RoomRules rules) =>
      builder != null && visible(rules) && (local || !rules.isLeft);

  static bool _always(RoomRules rules) => true;
}
