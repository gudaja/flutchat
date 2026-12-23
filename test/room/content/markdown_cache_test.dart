import 'dart:async';

import 'package:flutchat/src/room/content/markdown_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';

void main() {
  late StreamController<ServerSettings> settings;
  late AccountMarkdown markdown;
  var now = DateTime.utc(2026, 12, 23, 10);
  var builds = 0;

  setUp(() {
    settings = StreamController<ServerSettings>();
    now = DateTime.utc(2026, 12, 23, 10);
    builds = 0;
    markdown = AccountMarkdown(settings.stream, now: () => now);
  });

  tearDown(() async {
    await markdown.close();
    await settings.close();
  });

  Message message({
    String id = 'm1',
    String text = 'jest :)',
    DateTime? updatedAt,
  }) => Message(
    id: id,
    rid: 'r1',
    text: text,
    ts: DateTime.utc(2026),
    updatedAt: updatedAt ?? DateTime.utc(2026),
    author: const UserRef(id: 'u1', username: 'bob'),
  );

  List<MdBlock> blocks(Message m) => markdown.message(m, (options) {
    builds++;
    return messageBlocks(m, options: options);
  });

  test('bloki tej samej wiadomości rozkładane raz', () {
    final first = blocks(message());
    expect(identical(blocks(message()), first), isTrue);
    expect(builds, 1);
  });

  test('zmiana treści, edycja albo dnia (bez md) rozkłada od nowa', () {
    blocks(message());
    blocks(message(text: 'inna'));
    blocks(message(text: 'inna', updatedAt: DateTime.utc(2026, 2)));
    expect(builds, 3);
    now = now.add(const Duration(days: 1));
    blocks(message(text: 'inna', updatedAt: DateTime.utc(2026, 2)));
    expect(builds, 4);
  });

  test('opcje z ustawień serwera: zmiana unieważnia pamięć', () async {
    final hex = message(text: 'color:#ff0000');
    bool colored(List<MdBlock> blocks) => blocks.toString().contains('Color');

    expect(colored(blocks(hex)), isTrue);
    settings.add(const ServerSettings({'HexColorPreview_Enabled': false}));
    await pumpEventQueue();
    expect(markdown.options.colors, isFalse);
    expect(colored(blocks(hex)), isFalse);
    expect(builds, 2);

    // Załącznik bez `md` też dostaje opcje konta.
    expect(
      markdown.content(null, 'color:#ff0000').toString(),
      isNot(contains('Color')),
    );
  });

  test('pamięć ograniczona do ostatnio użytych', () {
    for (var i = 0; i <= AccountMarkdown.capacity; i++) {
      final m = message(id: 'm$i');
      markdown.message(m, (_) => const []);
    }
    blocks(message(id: 'm${AccountMarkdown.capacity}'));
    expect(builds, 0);
    blocks(message(id: 'm0'));
    expect(builds, 1);
  });
}
