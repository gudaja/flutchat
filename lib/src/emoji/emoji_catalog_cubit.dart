import 'dart:async';

import 'package:flutchat/src/emoji/emoji_catalog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Jeden [EmojiCatalog] dla aplikacji: emoji Unicode, własne emoji serwera z bazy konta
/// (zmieniane na żywo) i ostatnio używane (zapamiętane w bazie konta).
///
/// Przed wczytaniem i bez konta stan to [EmojiCatalog.unicodeOnly] z adresami obrazków.
class EmojiCatalogCubit extends Cubit<EmojiCatalog> {
  EmojiCatalogCubit(
    this._repository, {
    required Uri Function(CustomEmoji emoji) imageUrl,
  }) : super(EmojiCatalog(imageUrl: imageUrl)) {
    _custom = _repository.watchCustomEmoji().listen(
      (custom) => emit(state.copyWith(custom: custom)),
    );
    unawaited(_loadRecent());
  }

  final EmojiRepository _repository;
  late final StreamSubscription<List<CustomEmoji>> _custom;

  /// Użycie przed wczytaniem zapamiętanych nie może ich zgubić.
  final _usedEarly = <String>[];
  bool _recentLoaded = false;

  Future<void> _loadRecent() async {
    final stored = await _repository.recentEmoji();
    if (isClosed) return;
    _recentLoaded = true;
    var catalog = state.copyWith(recent: stored);
    for (final code in _usedEarly) {
      catalog = catalog.withUsed(code);
    }
    final usedEarly = _usedEarly.isNotEmpty;
    _usedEarly.clear();
    emit(catalog);
    if (usedEarly) _repository.saveRecentEmoji(catalog.recentCodes);
  }

  /// Zapisuje użycie emoji (wstawienie do tekstu albo reakcja).
  void markUsed(String code) {
    if (isClosed) return;
    final next = state.withUsed(code);
    if (identical(next, state)) return;
    if (!_recentLoaded) _usedEarly.add(next.recentCodes.first);
    emit(next);
    if (_recentLoaded) _repository.saveRecentEmoji(next.recentCodes);
  }

  /// Pobiera zmiany własnych emoji z serwera. Rzuca [RcException].
  Future<void> refresh() => _repository.refreshCustomEmoji();

  @override
  Future<void> close() async {
    await _custom.cancel();
    return super.close();
  }
}
