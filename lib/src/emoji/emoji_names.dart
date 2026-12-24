import 'dart:async';
import 'dart:convert';

import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutchat/src/emoji/emoji_name_table.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:rc_core/emoji.dart';

/// Język nazw emoji dla języka aplikacji ([localeName] jak `AppLocalizations.localeName`):
/// `pl` dla polskiego, `en` dla pozostałych.
String emojiNamesLanguage(String localeName) =>
    localeName == 'pl' || localeName.startsWith('pl_') ? 'pl' : 'en';

/// Polskie i angielskie nazwy emoji (emojibase-data) dla czytnika ekranu i wyszukiwania.
///
/// Zasób języka wczytuje się przy pierwszym pytaniu o nazwę w tym języku, nie przy starcie.
/// Do tego czasu odczyt zwraca null (zostaje nazwa z kodu), a po wczytaniu obiekt powiadamia
/// słuchaczy, żeby etykiety mogły się odświeżyć.
class EmojiNames extends ChangeNotifier {
  EmojiNames({this._bundle});

  /// Wspólne dla aplikacji.
  static EmojiNames get instance => _instance;
  static EmojiNames _instance = EmojiNames();

  /// Podmienia [instance] (testy); zwraca poprzednie.
  @visibleForTesting
  static EmojiNames replaceInstance(EmojiNames names) {
    final previous = _instance;
    _instance = names;
    return previous;
  }

  /// Zasób nazw dla języka z [emojiNamesLanguage].
  static String assetOf(String language) => 'assets/emoji/names_$language.txt';

  final AssetBundle? _bundle;
  final _tables = <String, EmojiNameTable>{};
  final _loading = <String, Future<EmojiNameTable>>{};

  /// Nazwy dla języka aplikacji; null, póki nie wczytano (pierwsze pytanie zaczyna wczytywanie).
  EmojiNameTable? tableFor(String localeName) {
    final language = emojiNamesLanguage(localeName);
    final table = _tables[language];
    if (table == null) unawaited(_load(language));
    return table;
  }

  /// Wczytuje nazwy dla języka aplikacji (raz).
  Future<EmojiNameTable> load(String localeName) =>
      _load(emojiNamesLanguage(localeName));

  Future<EmojiNameTable> _load(String language) {
    final ready = _tables[language];
    if (ready != null) return SynchronousFuture(ready);
    return _loading[language] ??= () async {
      EmojiNameTable table;
      try {
        final data = await (_bundle ?? rootBundle).load(assetOf(language));
        // Bez `loadString`: ta dekoduje duże pliki w osobnym wątku, a na kilka milisekund
        // nie warto (i wczytanie kończy się wtedy w przewidywalnej chwili).
        table = EmojiNameTable.parse(utf8.decode(Uint8List.sublistView(data)));
      } on Object catch (error) {
        // Bez zasobu zostają nazwy z kodu; drugi raz nie próbujemy.
        debugPrint('Nazwy emoji ($language): $error');
        table = EmojiNameTable.empty;
      }
      _tables[language] = table;
      unawaited(_loading.remove(language));
      // Zasób może przyjść od razu, w trakcie budowania widżetów, które o niego pytały:
      // słuchaczy powiadamiamy dopiero po bieżącym zadaniu.
      scheduleMicrotask(notifyListeners);
      return table;
    }();
  }

  /// Nazwa znaku emoji w języku aplikacji, np. 👍 → „kciuk w górę”; null przed wczytaniem
  /// i dla znaków spoza tabeli.
  String? nameOf(String char, String localeName) =>
      tableFor(localeName)?.nameOf(char);

  /// Nazwa emoji o kodzie [code] (z dwukropkami albo bez, jak klucz reakcji) w języku
  /// aplikacji; null przed wczytaniem i dla kodów spoza tabeli Unicode. Z [catalog] kod
  /// własnego emoji serwera nie dostaje nazwy znaku Unicode o tym samym kodzie.
  String? nameOfCode(String code, String localeName, {EmojiCatalog? catalog}) {
    final bare = code.trim().replaceAll(_colons, '');
    if (bare.isEmpty) return null;
    final char = catalog != null
        ? catalog.charOf(bare)
        : EmojiTable.charOf(bare);
    return char == null ? null : nameOf(char, localeName);
  }

  /// Tabele do wyszukiwania emoji po nazwie: w języku aplikacji i angielska (już wczytane;
  /// brakujące zaczynają się wczytywać).
  List<EmojiNameTable> searchTables(String localeName) => [
    ?tableFor(localeName),
    if (emojiNamesLanguage(localeName) != 'en') ?tableFor('en'),
  ];

  static final _colons = RegExp(r'^:+|:+$');
}

/// Przebudowuje stan po wczytaniu nazw emoji: etykiety czytnika liczone w `build` dostają
/// wtedy nazwy zamiast kodów.
mixin EmojiNamesListener<T extends StatefulWidget> on State<T> {
  late final EmojiNames _emojiNames = EmojiNames.instance;

  @override
  void initState() {
    super.initState();
    _emojiNames.addListener(_emojiNamesChanged);
  }

  void _emojiNamesChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _emojiNames.removeListener(_emojiNamesChanged);
    super.dispose();
  }
}
