/// Teksty komend z kluczy tłumaczeń serwera.
///
/// `commands.list` podaje opis i parametry jako klucze tłumaczeń Rocket.Chat (np.
/// `Slash_Topic_Description`), a klient web tłumaczy je swoim słownikiem. Tu jest wycinek tego
/// słownika (pl i en z `packages/i18n` Rocket.Chat 9.1.2) dla komend wbudowanych i komunikatów
/// o komendach. Brakujące w oryginale polskie teksty uzupełniono (oznaczone niżej). Klucz
/// spoza słownika, np. tekst komendy aplikacji, zostaje bez zmian.
final class CommandTexts {
  const CommandTexts(this.languageCode);

  /// Język interfejsu, np. `pl`. Inny niż pl i en daje teksty angielskie.
  final String languageCode;

  /// Tłumaczenie [keyOrText] z podstawieniem `{{nazwa}}` z [args]; bez tłumaczenia [keyOrText].
  String translate(String keyOrText, [Map<String, String> args = const {}]) {
    final text =
        (languageCode == 'pl' ? _pl[keyOrText] : null) ??
        _en[keyOrText] ??
        keyOrText;
    if (args.isEmpty) return text;
    return text.replaceAllMapped(
      RegExp(r'{{\s*(\w+)\s*}}'),
      (match) => args[match[1]] ?? match[0]!,
    );
  }

  /// Czy dla [key] jest tłumaczenie (jak `i18n.exists` w kliencie web).
  bool has(String key) => _en.containsKey(key) || _pl.containsKey(key);
}

/// Klucze komunikatów o komendach (wiadomości efemeryczne klienta i błędy UiKit).
abstract final class CommandTextKeys {
  static const noSuchCommand = 'No_such_command';
  static const noPermission =
      'You_do_not_have_permission_to_execute_this_command';
  static const commandFailed = 'Something_went_wrong_while_executing_command';

  /// Klucz klienta (nie ma go w Rocket.Chat): połączenie zerwało się w trakcie komendy, więc
  /// nie wiadomo, czy serwer ją wykonał.
  static const commandUncertain = 'flutchat_Command_result_unknown';
  static const uiKitTimeout = 'UIKit_Interaction_Timeout';
  static const somethingWentWrong = 'Something_went_wrong';
  static const commandsTitle = 'Commands';
}

const _en = <String, String>{
  'Archive': 'Archive',
  'Ban_user_from_room': 'Ban user from room',
  'Unban_user_from_room': 'Unban user from room',
  'Create_A_New_Channel': 'Create a new channel',
  'Show_the_keyboard_shortcut_list': 'Show the keyboard shortcut list',
  'Hide_room': 'Hide',
  'Invite_user_to_join_channel': 'Invite one user to join this channel',
  'Invite_user_to_join_channel_all_to':
      'Invite all users from this channel to join [#channel]',
  'Invite_user_to_join_channel_all_from':
      'Invite all users from [#channel] to join this channel',
  'Join_the_given_channel': 'Join the given channel',
  'Remove_someone_from_room': 'Remove someone from the room',
  'Leave_the_current_channel': 'Leave the current channel',
  'Displays_action_text': 'Displays action text',
  'Direct_message_someone': 'Direct message someone',
  'Mute_someone_in_room': 'Mute someone in the room',
  'Unmute_someone_in_room': 'Unmute someone in the room',
  'Slash_Status_Description': 'Set your status message',
  'Slash_Status_Params': 'Status message',
  'Slash_Topic_Description': 'Set topic',
  'Slash_Topic_Params': 'Topic message',
  'Unarchive': 'Unarchive',
  'Slash_Gimme_Description': 'Displays ༼ つ ◕_◕ ༽つ before your message',
  'Slash_LennyFace_Description': 'Displays ( ͡° ͜ʖ ͡°) after your message',
  'Slash_Shrug_Description': r'Displays ¯\_(ツ)_/¯ after your message',
  'Slash_Tableflip_Description': 'Displays (╯°□°）╯︵ ┻━┻',
  'Slash_TableUnflip_Description': 'Displays ┬─┬ ノ( ゜-゜ノ)',
  'your_message_optional': 'your message (optional)',
  'your_message': 'your message',
  'Opens_a_channel_group_or_direct_message':
      'Opens a channel, group or direct message',
  'room_name': 'room name',
  CommandTextKeys.noSuchCommand: 'No such command: `/{{command}}`',
  CommandTextKeys.noPermission:
      'You do not have enough permissions to execute command: `/{{command}}`',
  CommandTextKeys.commandFailed:
      'Something went wrong while executing command: `/{{command}}`',
  CommandTextKeys.commandUncertain:
      "Couldn't confirm whether `/{{command}}` ran: the connection was "
      'interrupted. Check the result before trying again.',
  CommandTextKeys.uiKitTimeout:
      'App has failed to respond. Please try again or contact your admin',
  CommandTextKeys.somethingWentWrong: 'Something went wrong',
  CommandTextKeys.commandsTitle: 'Commands',
};

const _pl = <String, String>{
  'Archive': 'Archiwizuj',
  // Brak w pl.i18n.json 9.1.2.
  'Ban_user_from_room': 'Zbanuj użytkownika w pokoju',
  // Brak w pl.i18n.json 9.1.2.
  'Unban_user_from_room': 'Odbanuj użytkownika w pokoju',
  'Create_A_New_Channel': 'Utwórz nowy kanał',
  'Show_the_keyboard_shortcut_list': 'Pokaż listę skrótów klawiaturowych',
  'Hide_room': 'Ukryj pokój',
  'Invite_user_to_join_channel': 'Zaproś użytkownika by dołączył do kanału',
  'Invite_user_to_join_channel_all_to':
      'Zaproś wszystkich użytkowników tego kanału do przyłączenia się '
      '[kanał #]',
  'Invite_user_to_join_channel_all_from':
      'Zaproś wszystkich użytkowników z [#channel], aby dołączyć do tego '
      'kanału',
  'Join_the_given_channel': 'Dołącz do tego kanału',
  'Remove_someone_from_room': 'Usuń kogoś z pokoju',
  'Leave_the_current_channel': 'Opuść aktualny kanał',
  'Displays_action_text': 'Wyświetla tekst akcji',
  'Direct_message_someone': 'Wyślij wiadomość bezpośrednią',
  'Mute_someone_in_room': 'Wycisz osobę w pokoju',
  'Unmute_someone_in_room': 'Anuluj wyciszenie osoby w pokoju',
  'Slash_Status_Description': 'Ustaw swój komunikat o statusie',
  'Slash_Status_Params': 'Wiadomość status',
  'Slash_Topic_Description': 'Ustaw temat',
  'Slash_Topic_Params': 'Temat wiadomości',
  'Unarchive': 'Przywróć',
  'Slash_Gimme_Description': 'Dodaje ༼ つ ◕_◕ ༽つ',
  'Slash_LennyFace_Description': 'Dodaje ( ͡° ͜ʖ ͡°) po wiadomości',
  // W pl.i18n.json 9.1.2 z rozstrzelonymi znakami (`¯ \ _ (ツ) _ / ¯`).
  'Slash_Shrug_Description': r'Wyświetla ¯\_(ツ)_/¯ po wiadomości',
  // Web pokazuje dosłowny opis komendy `/xmpp-join` (nie jest kluczem).
  'Join xmpp rooms': 'Dołącz do pokojów XMPP',
  'Slash_Tableflip_Description': 'Dodaje (╯°□°）╯︵ ┻━┻',
  'Slash_TableUnflip_Description': 'Dodaje ┬─┬ ノ( ゜-゜ノ)',
  'your_message_optional': 'twoja wiadomość (opcjonalnie)',
  'your_message': 'twoja wiadomość',
  'Opens_a_channel_group_or_direct_message':
      'Otwiera kanał, grupę lub wiadomość bezpośrednią',
  'room_name': 'nazwa pokoju',
  CommandTextKeys.noSuchCommand: 'Brak komendy `/{{command}}`',
  // Brak w pl.i18n.json 9.1.2.
  CommandTextKeys.noPermission:
      'Brak uprawnień do wykonania komendy `/{{command}}`',
  // Brak w pl.i18n.json 9.1.2.
  CommandTextKeys.commandFailed:
      'Coś poszło nie tak podczas wykonywania komendy `/{{command}}`',
  CommandTextKeys.commandUncertain:
      'Nie wiadomo, czy komenda `/{{command}}` została wykonana: połączenie '
      'zostało przerwane. Sprawdź wynik, zanim spróbujesz ponownie.',
  CommandTextKeys.uiKitTimeout:
      'Aplikacja nie odpowiada. Proszę spróbować ponownie lub skontaktować '
      'się z administratorem.',
  CommandTextKeys.somethingWentWrong: 'Coś poszło nie tak',
  CommandTextKeys.commandsTitle: 'Polecenia',
};
