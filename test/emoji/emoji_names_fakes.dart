import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutchat/src/emoji/emoji_names.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Zasób nazw emoji z repozytorium (ten sam, który trafia do aplikacji).
String emojiNamesAsset(String language) =>
    File(EmojiNames.assetOf(language)).readAsStringSync();

/// Zasoby w pamięci; zapamiętuje, o co pytano. Wczytanie kończy się po [gate] (bez niego
/// od razu). W `testWidgets` bramkę trzeba utworzyć w treści testu, żeby jej zakończenie
/// obsłużył zegar testu.
class FakeEmojiNamesBundle extends AssetBundle {
  FakeEmojiNamesBundle([this.files = const {}, this.gate]);

  /// Prawdziwe zasoby nazw obu języków.
  FakeEmojiNamesBundle.real()
    : this({
        for (final language in ['pl', 'en'])
          EmojiNames.assetOf(language): emojiNamesAsset(language),
      });

  /// Wczytanie nigdy się nie kończy: zostają nazwy z kodów.
  FakeEmojiNamesBundle.pending() : this(const {}, Completer<void>());

  final Map<String, String> files;
  Completer<void>? gate;
  final requests = <String>[];

  @override
  Future<ByteData> load(String key) async {
    requests.add(key);
    await gate?.future;
    final text = files[key];
    if (text == null) throw StateError('Brak zasobu $key');
    return ByteData.sublistView(utf8.encode(text));
  }

  @override
  Future<T> loadStructuredData<T>(
    String key,
    Future<T> Function(String value) parser,
  ) async => parser(await loadString(key));
}

/// Podmienia [EmojiNames.instance] na nowe z [bundle] przed każdym testem grupy i przywraca
/// po nim; zwraca dostęp do bieżącego zasobu (np. do sprawdzenia, o co pytano).
FakeEmojiNamesBundle Function() useEmojiNames(
  FakeEmojiNamesBundle Function() bundle,
) {
  late FakeEmojiNamesBundle current;
  late EmojiNames previous;
  setUp(() {
    current = bundle();
    previous = EmojiNames.replaceInstance(EmojiNames(bundle: current));
  });
  tearDown(() => EmojiNames.replaceInstance(previous));
  return () => current;
}
