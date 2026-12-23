import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Komenda wpisana w polu pisania.
@immutable
final class SlashCommandInput {
  const SlashCommandInput(this.command, this.params);

  /// Nazwa bez ukośnika.
  final String command;

  /// Reszta pierwszej linii po nazwie, z wiodącą spacją (jak w kliencie web).
  final String params;

  @override
  bool operator ==(Object other) =>
      other is SlashCommandInput &&
      other.command == command &&
      other.params == params;

  @override
  int get hashCode => Object.hash(command, params);

  @override
  String toString() => 'SlashCommandInput(/$command, "$params")';
}

final _command = RegExp(r'^\/([^\s]+)(.*)');

/// Komenda z tekstu wysyłanej wiadomości, jak `processSlashCommand` klienta web: tekst po
/// przycięciu zaczyna się od `/` i nazwy; parametry to reszta pierwszej linii. Null: zwykła
/// wiadomość.
SlashCommandInput? parseSlashCommand(String text) {
  final match = _command.firstMatch(text.trim());
  if (match == null) return null;
  return SlashCommandInput(match[1]!, match[2]!);
}

/// Fragment nazwy komendy, gdy tekst pola (do kursora) to `/` i początek nazwy bez spacji:
/// wtedy pokazuje się lista komend. Null: lista ukryta.
String? commandFilter(String textBeforeCursor) {
  final match = RegExp(r'^\/(\S*)$').firstMatch(textBeforeCursor);
  return match?[1];
}

final _previewPattern = RegExp(r'^(\/[\w\d\S]+ )([^]*)$');

/// Komenda i parametry do podglądu, gdy po nazwie jest spacja (`matchSelectorRegex` popupu
/// podglądu w web: `^(\/[\w\d\S]+ )[^]*$`). Parametry bez spacji po nazwie.
SlashCommandInput? previewInput(String textBeforeCursor) {
  final match = _previewPattern.firstMatch(textBeforeCursor);
  if (match == null) return null;
  final head = match[1]!;
  return SlashCommandInput(head.substring(1, head.length - 1), match[2]!);
}

/// Co zrobić z komendą wykonywaną po stronie klienta.
@immutable
sealed class ClientCommandAction {
  const ClientCommandAction();
}

/// Wysłać zwykłą wiadomość o tej treści (np. `/shrug` → `… ¯\_(ツ)_/¯`).
final class ClientCommandSend extends ClientCommandAction {
  const ClientCommandSend(this.text);

  final String text;

  @override
  bool operator ==(Object other) =>
      other is ClientCommandSend && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'ClientCommandSend($text)';
}

/// Otworzyć pokój po nazwie (`/open`): `#` kanał lub grupa, `@` rozmowa bezpośrednia
/// (z założeniem przez `im.create`, gdy jej nie ma), bez przedrostka dowolny pokój.
final class ClientCommandOpenRoom extends ClientCommandAction {
  const ClientCommandOpenRoom(this.name, this.types);

  final String name;

  /// Pusty zbiór: dowolny typ pokoju.
  final Set<RoomType> types;

  @override
  bool operator ==(Object other) =>
      other is ClientCommandOpenRoom &&
      other.name == name &&
      setEquals(other.types, types);

  @override
  int get hashCode => Object.hash(name, Object.hashAllUnordered(types));

  @override
  String toString() => 'ClientCommandOpenRoom($name, $types)';
}

/// Komendy, które klient web definiuje u siebie (`client/startup/slashCommands`). Ich opis,
/// parametry i uprawnienia mają pierwszeństwo przed `commands.list` (web dodaje je pierwsze,
/// a `slashCommands.add` nie nadpisuje istniejących).
final builtInCommands = <String, SlashCommand>{
  for (final command in const [
    SlashCommand(
      command: 'archive',
      params: '#channel',
      description: 'Archive',
      permissions: ['archive-room'],
    ),
    SlashCommand(
      command: 'ban',
      params: '@username',
      description: 'Ban_user_from_room',
      permissions: ['ban-user'],
    ),
    SlashCommand(
      command: 'unban',
      params: '@username',
      description: 'Unban_user_from_room',
      permissions: ['ban-user'],
    ),
    SlashCommand(
      command: 'create',
      params: '#channel',
      description: 'Create_A_New_Channel',
      permissions: ['create-c', 'create-p'],
    ),
    SlashCommand(
      command: 'xmpp-join',
      params: '#channel',
      description: 'Join xmpp rooms',
    ),
    SlashCommand(
      command: 'gimme',
      params: 'your_message_optional',
      description: 'Slash_Gimme_Description',
      clientOnly: true,
    ),
    SlashCommand(command: 'hide', params: '#room', description: 'Hide_room'),
    SlashCommand(
      command: 'invite',
      params: '@username',
      description: 'Invite_user_to_join_channel',
      permissions: ['add-user-to-joined-room'],
    ),
    SlashCommand(
      command: 'invite-all-to',
      params: '#room',
      description: 'Invite_user_to_join_channel_all_to',
      permissions: [
        'add-user-to-joined-room',
        'add-user-to-any-c-room',
        'add-user-to-any-p-room',
      ],
    ),
    SlashCommand(
      command: 'invite-all-from',
      params: '#room',
      description: 'Invite_user_to_join_channel_all_from',
      permissions: ['add-user-to-joined-room'],
    ),
    SlashCommand(
      command: 'join',
      params: '#channel',
      description: 'Join_the_given_channel',
      permissions: ['view-c-room'],
    ),
    SlashCommand(
      command: 'kick',
      params: '@username',
      description: 'Remove_someone_from_room',
      permissions: ['remove-user'],
    ),
    SlashCommand(
      command: 'lennyface',
      params: 'your_message_optional',
      description: 'Slash_LennyFace_Description',
      clientOnly: true,
    ),
    SlashCommand(
      command: 'open',
      params: 'room_name',
      description: 'Opens_a_channel_group_or_direct_message',
      clientOnly: true,
      permissions: [
        'view-c-room',
        'view-d-room',
        'view-joined-room',
        'create-d',
      ],
    ),
    SlashCommand(
      command: 'shrug',
      params: 'your_message_optional',
      description: 'Slash_Shrug_Description',
      clientOnly: true,
    ),
    SlashCommand(
      command: 'status',
      params: 'Slash_Status_Params',
      description: 'Slash_Status_Description',
    ),
    SlashCommand(
      command: 'tableflip',
      params: 'your_message_optional',
      description: 'Slash_Tableflip_Description',
      clientOnly: true,
    ),
    SlashCommand(
      command: 'topic',
      params: 'Slash_Topic_Params',
      description: 'Slash_Topic_Description',
      permissions: ['edit-room'],
    ),
    SlashCommand(
      command: 'unarchive',
      params: '#channel',
      description: 'Unarchive',
      permissions: ['unarchive-room'],
    ),
    SlashCommand(
      command: 'unflip',
      params: 'your_message_optional',
      description: 'Slash_TableUnflip_Description',
      clientOnly: true,
    ),
  ])
    command.command: command,
};

/// Lista komend: wbudowane klienta, a do nich komendy serwera i aplikacji, których klient
/// nie zna. Kolejność alfabetyczna jak w liście podpowiedzi web.
List<SlashCommand> mergeCommands(Iterable<SlashCommand> server) {
  final merged = <String, SlashCommand>{...builtInCommands};
  for (final command in server) {
    merged.putIfAbsent(command.command, () => command);
  }
  return List.unmodifiable(
    merged.values.toList()..sort((a, b) => a.command.compareTo(b.command)),
  );
}

/// Treść wiadomości komendy klienta, jak w kliencie web. Parametry są przycinane (web
/// zostawia wiodącą spację z tekstu pola; serwer, gdy sam wykonuje te komendy, przycina).
/// Null: komenda nie jest komendą klienta znaną aplikacji.
ClientCommandAction? clientCommandAction(String command, String params) {
  final text = params.trim();
  String after(String suffix) => text.isEmpty ? suffix : '$text $suffix';
  switch (command) {
    case 'shrug':
      // Jak w web: `\\` w treści, żeby markdown pokazał jeden ukośnik przed `_`.
      return ClientCommandSend(after(r'¯\\_(ツ)_/¯'));
    case 'lennyface':
      return ClientCommandSend(after('( ͡° ͜ʖ ͡°)'));
    case 'tableflip':
      return ClientCommandSend(after('(╯°□°）╯︵ ┻━┻'));
    case 'unflip':
      return ClientCommandSend(after('┬─┬ ノ( ゜-゜ノ)'));
    case 'gimme':
      return ClientCommandSend(
        text.isEmpty ? '༼ つ ◕_◕ ༽つ' : '༼ つ ◕_◕ ༽つ $text',
      );
    case 'open':
      final types = switch (text.isEmpty ? '' : text[0]) {
        '#' => const {RoomType.channel, RoomType.privateGroup},
        '@' => const {RoomType.direct},
        _ => const <RoomType>{},
      };
      return ClientCommandOpenRoom(
        text.replaceFirst(RegExp('[#@]'), ''),
        types,
      );
  }
  return null;
}
