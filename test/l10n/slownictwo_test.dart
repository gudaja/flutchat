import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, String> _messages(String locale) => {
  for (final MapEntry(:key, :value) in (jsonDecode(
    File('lib/l10n/app_$locale.arb').readAsStringSync(),
  ) as Map<String, Object?>).entries)
    if (!key.startsWith('@')) key: value! as String,
};

void main() {
  // Pokój prywatny (`p`) to w całej aplikacji „kanał prywatny”, nie „grupa” (jak
  // w oryginale); „grupowa” rozmowa bezpośrednia i wzmianka grupy to co innego.
  test('pokój prywatny to kanał prywatny, nie grupa (pl i en)', () {
    final pl = _messages('pl');
    final en = _messages('en');
    final plGroup = RegExp(
      r'(?<!\p{L})grup(a|ę|y|ie|om|ami)(?!\p{L})',
      unicode: true,
      caseSensitive: false,
    );
    final enGroup = RegExp(
      r'\bgroups?\b(?! conversation)',
      caseSensitive: false,
    );
    expect([
      for (final MapEntry(:key, :value) in pl.entries)
        if (plGroup.hasMatch(value) && key != 'roomsGroupMention') key,
    ], isEmpty);
    expect([
      for (final MapEntry(:key, :value) in en.entries)
        if (enGroup.hasMatch(value) &&
            !{'roomsGroupMention', 'roomsGroupBy'}.contains(key))
          key,
    ], isEmpty);
    expect(pl['roomMenuLeaveGroup'], contains('kanał prywatny'));
    expect(en['roomMenuLeaveGroup'], contains('private channel'));
  });
}
