import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/commands/slash_commands.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

void main() {
  test('parseSlashCommand jak processSlashCommand web', () {
    expect(
      parseSlashCommand('/topic nowy temat'),
      const SlashCommandInput('topic', ' nowy temat'),
    );
    expect(parseSlashCommand('  /shrug'), const SlashCommandInput('shrug', ''));
    expect(parseSlashCommand('/a b\nc'), const SlashCommandInput('a', ' b'));
    expect(parseSlashCommand('/'), isNull);
    expect(parseSlashCommand('/ x'), isNull);
    expect(parseSlashCommand('tekst /a'), isNull);
  });

  test('commandFilter i previewInput', () {
    expect(commandFilter('/'), '');
    expect(commandFilter('/gi'), 'gi');
    expect(commandFilter('/gi '), isNull);
    expect(commandFilter('x/gi'), isNull);
    expect(previewInput('/giphy'), isNull);
    expect(previewInput('/giphy '), const SlashCommandInput('giphy', ''));
    expect(
      previewInput('/giphy kot pies'),
      const SlashCommandInput('giphy', 'kot pies'),
    );
  });

  test('komendy klienta', () {
    expect(
      clientCommandAction('shrug', ''),
      const ClientCommandSend(r'¯\\_(ツ)_/¯'),
    );
    expect(
      clientCommandAction('tableflip', ' ups '),
      const ClientCommandSend('ups (╯°□°）╯︵ ┻━┻'),
    );
    expect(
      clientCommandAction('gimme', ''),
      const ClientCommandSend('༼ つ ◕_◕ ༽つ'),
    );
    expect(
      clientCommandAction('open', '@bob'),
      const ClientCommandOpenRoom('bob', {RoomType.direct}),
    );
    expect(
      clientCommandAction('open', 'pokój'),
      const ClientCommandOpenRoom('pokój', {}),
    );
    expect(clientCommandAction('topic', 'x'), isNull);
  });

  test('wbudowane mają pierwszeństwo przed serwerem', () {
    final merged = mergeCommands(const [
      SlashCommand(command: 'shrug', description: 'z serwera'),
      SlashCommand(command: 'giphy', appId: 'a'),
    ]);
    expect(merged.firstWhere((c) => c.command == 'shrug').clientOnly, isTrue);
    expect(merged.map((c) => c.command), contains('giphy'));
  });

  test('teksty komend pl/en z podstawieniem', () {
    const pl = CommandTexts('pl');
    const en = CommandTexts('en');
    const de = CommandTexts('de');
    final args = {'command': 'xyz'};
    expect(en.translate(CommandTextKeys.noSuchCommand, args), contains('xyz'));
    expect(pl.translate(CommandTextKeys.noSuchCommand, args), contains('xyz'));
    expect(
      pl.translate(CommandTextKeys.noSuchCommand, args),
      isNot(en.translate(CommandTextKeys.noSuchCommand, args)),
    );
    expect(
      de.translate(CommandTextKeys.commandFailed),
      en.translate(CommandTextKeys.commandFailed),
    );
    expect(en.translate('Nieznany_klucz'), 'Nieznany_klucz');
    for (final command in builtInCommands.values) {
      expect(en.has(command.description), isTrue, reason: command.command);
      expect(pl.has(command.description), isTrue, reason: command.command);
    }
  });
}
