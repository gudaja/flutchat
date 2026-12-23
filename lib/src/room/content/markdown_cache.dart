import 'dart:async';

import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';

/// Opcje parsera markdown z ustawień serwera ([MarkdownOptions.fromSettings]) i pamięć
/// rozłożonej treści wiadomości jednego konta.
///
/// Wiadomość bez `md` serwera (np. niewysłana) rozkłada parser, co przy przewijaniu długiej
/// osi powtarzałoby się dla każdego kafelka; pamięć trzyma gotowe bloki najwyżej
/// [capacity] ostatnio pokazanych wiadomości.
final class AccountMarkdown {
  AccountMarkdown(Stream<ServerSettings> settings, {DateTime Function()? now})
    : _now = now ?? DateTime.now {
    _subscription = settings.listen(
      (settings) => _options = MarkdownOptions.fromSettings(settings),
      // Bez ustawień zostają domyślne serwera.
      onError: (Object _) {},
    );
  }

  static const capacity = 2000;

  final DateTime Function() _now;
  StreamSubscription<ServerSettings>? _subscription;
  MarkdownOptions _options = const MarkdownOptions();
  // Mapa zachowuje kolejność wstawiania: pierwszy klucz to najdawniej użyty.
  final _entries = <String, _Entry>{};

  MarkdownOptions get options => _options;

  /// Bloki treści [message] z [build] (dostaje bieżące opcje), zapamiętane do zmiany
  /// wiadomości albo opcji. Bez `md` serwera także do zmiany dnia: `<t:…>` z samą godziną
  /// liczy się od bieżącej daty.
  List<MdBlock> message(
    Message message,
    List<MdBlock> Function(MarkdownOptions options) build,
  ) {
    final now = _now().toUtc();
    final day = message.md == null
        ? DateTime.utc(now.year, now.month, now.day)
        : null;
    final key = (
      message.updatedAt,
      message.text,
      message.md?.length,
      message.mentions.length,
      message.channels.length,
      message.isSystem,
      day,
      _options,
    );
    final cached = _entries.remove(message.id);
    final blocks = cached != null && cached.key == key
        ? cached.blocks
        : build(_options);
    _entries[message.id] = _Entry(key, blocks);
    if (_entries.length > capacity) _entries.remove(_entries.keys.first);
    return blocks;
  }

  /// Opis albo tekst załącznika (`md` serwera, a bez niego parser).
  List<MdBlock> content(
    List<Object?>? md,
    String? text, {
    List<UserRef> mentions = const [],
    List<ChannelRef> channels = const [],
  }) => contentBlocks(
    md,
    text,
    options: _options,
    mentions: mentions,
    channels: channels,
  );

  Future<void> close() async {
    await _subscription?.cancel();
    _subscription = null;
    _entries.clear();
  }
}

final class _Entry {
  const _Entry(this.key, this.blocks);

  final Object key;
  final List<MdBlock> blocks;
}
