import 'package:flutchat/src/commands/slash_commands.dart';
import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/content/message_parts.dart';
import 'package:flutchat/src/room/message_host.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/text/date_texts.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:material_ui/material_ui.dart';

/// Wszystko, czego oś, kafelki i menu wiadomości potrzebują z ekranu pokoju.
///
/// Ekran tworzy nowy obiekt tylko przy zmianie ustawień serwera albo cubitów, więc
/// nowa wiadomość nie przebudowuje przez niego widocznych kafelków.
@immutable
final class RoomScopeData {
  const RoomScopeData({
    required this.account,
    required this.room,
    required this.composer,
    required this.links,
    required this.formats,
    required this.useRealName,
    required this.clock,
    required this.toLocal,
    required this.partsActions,
    required this.focusComposer,
    required this.quickReactions,
    this.onOpenThread,
    this.host,
    this.onUser,
    this.onOpenNamedRoom,
  });

  final Account account;
  final RoomCubit room;
  final ComposerCubit composer;
  final MessageLinks links;
  final MessageDateFormats formats;

  /// Ustawienie serwera `UI_Use_Real_Name`.
  final bool useRealName;
  final RoomClock clock;
  final LocalTime toLocal;
  final MessagePartsActions partsActions;

  /// Przenosi fokus do pola wiadomości (np. po „Edytuj” albo „Cytuj”).
  final VoidCallback focusComposer;

  /// Szybkie reakcje wiadomości o danym id przy kursorze albo przycisku z fokusem.
  final void Function(String messageId) quickReactions;

  /// Wątek wiadomości o danym id (odpowiedź w wątku); null chowa akcje wątku.
  final void Function(String messageId)? onOpenThread;

  /// Karta użytkownika o danym loginie (awatar, nazwa); null: bez karty.
  final void Function(String username)? onUser;

  /// `/open` i podobne komendy: pokój po nazwie; null: komenda nic nie otwiera.
  final void Function(ClientCommandOpenRoom room)? onOpenNamedRoom;

  /// Gdzie są wiadomości kafelków; null: pokój ([room]).
  final MessageHost? host;

  /// Pokój albo wątek, na którego wiadomościach działają kafelki i menu.
  MessageHost get target => host ?? room;

  /// Ten sam pokój dla wiadomości wątku: operacje idą do [thread], a pole to [composer]
  /// wątku. Bez odpowiedzi w wątku (już w nim jesteśmy).
  RoomScopeData forThread({
    required MessageHost thread,
    required ComposerCubit composer,
    required MessagePartsActions partsActions,
    required VoidCallback focusComposer,
    required void Function(String messageId) quickReactions,
  }) => RoomScopeData(
    account: account,
    room: room,
    composer: composer,
    links: links,
    formats: formats,
    useRealName: useRealName,
    clock: clock,
    toLocal: toLocal,
    partsActions: partsActions,
    focusComposer: focusComposer,
    quickReactions: quickReactions,
    onUser: onUser,
    onOpenNamedRoom: onOpenNamedRoom,
    host: thread,
  );

  String get myId => account.session.userId;
}

class RoomScope extends InheritedWidget {
  const RoomScope({required this.data, required super.child, super.key});

  final RoomScopeData data;

  static RoomScopeData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RoomScope>()!.data;

  /// Dane bez zależności od zmian, np. konto w `initState`.
  static RoomScopeData read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RoomScope>()!.data;

  @override
  bool updateShouldNotify(RoomScope old) => !identical(old.data, data);
}
