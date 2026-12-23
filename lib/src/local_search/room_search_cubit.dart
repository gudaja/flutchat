import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Wynik szukania w pokoju: z bazy urządzenia albo z serwera.
@immutable
final class RoomSearchResult {
  const RoomSearchResult(this.message, this.highlights, {this.server = false});

  final Message message;
  final List<SearchHighlight> highlights;

  /// Znaleziony na serwerze (na urządzeniu go nie było).
  final bool server;
}

enum RoomSearchStatus { idle, loading, ready, failed }

@immutable
final class RoomSearchState {
  const RoomSearchState({
    this.text = '',
    this.status = RoomSearchStatus.idle,
    this.results = const [],
    this.hasMore = false,
    this.loadingMore = false,
    this.serverFailure,
    this.offline = false,
    this.oldest,
  });

  final String text;
  final RoomSearchStatus status;

  /// Najpierw wszystkie wyniki z urządzenia, potem z serwera (bez powtórzeń).
  final List<RoomSearchResult> results;
  final bool hasMore;
  final bool loadingMore;

  /// Błąd strony z serwera (ponowienie: kolejna strona).
  final Failure? serverFailure;

  /// Serwer nieosiągalny: zostają wyniki z urządzenia.
  final bool offline;

  /// Najstarsza wiadomość pokoju na urządzeniu; null: żadnej.
  final DateTime? oldest;

  RoomSearchState copyWith({
    String? text,
    RoomSearchStatus? status,
    List<RoomSearchResult>? results,
    bool? hasMore,
    bool? loadingMore,
    Failure? Function()? serverFailure,
    bool? offline,
    DateTime? Function()? oldest,
  }) => RoomSearchState(
    text: text ?? this.text,
    status: status ?? this.status,
    results: results ?? this.results,
    hasMore: hasMore ?? this.hasMore,
    loadingMore: loadingMore ?? this.loadingMore,
    serverFailure: serverFailure != null ? serverFailure() : this.serverFailure,
    offline: offline ?? this.offline,
    oldest: oldest != null ? oldest() : this.oldest,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomSearchState &&
      other.text == text &&
      other.status == status &&
      listEquals(other.results, results) &&
      other.hasMore == hasMore &&
      other.loadingMore == loadingMore &&
      other.serverFailure == serverFailure &&
      other.offline == offline &&
      other.oldest == oldest;

  @override
  int get hashCode => Object.hash(
    text,
    status,
    Object.hashAll(results),
    hasMore,
    loadingMore,
    serverFailure,
    offline,
    oldest,
  );
}

/// Szukanie w pokoju (SRCH-01 z SRCH-06): najpierw strony z bazy urządzenia (także
/// wiadomości, których serwer już nie ma), potem `chat.search` serwera z pominięciem już
/// pokazanych, bo serwer zna też to, czego na urządzeniu nie ma. Pokój szyfrowany
/// ([localOnly]) i brak sieci zostają przy wynikach z urządzenia.
class RoomMessageSearchCubit extends Cubit<RoomSearchState> {
  RoomMessageSearchCubit({
    required this._local,
    required this._rest,
    required this.rid,
    required this.localOnly,
    this.delay = const Duration(milliseconds: 300),
    this.pageSize = 25,
  }) : super(const RoomSearchState()) {
    _changes = _local.watchChanges().listen(_onChanged);
    unawaited(_loadOldest());
  }

  final LocalMessageSearch _local;
  final RcRestApi _rest;
  final String rid;

  /// Serwer nie umie szukać w treści szyfrowanej. Funkcja, bo dane pokoju mogą
  /// dojść po otwarciu panelu.
  final bool Function() localOnly;

  /// Opóźnienie szukania po ostatniej zmianie tekstu. Krótka lista z urządzenia od razu
  /// dobiera wyniki z serwera, a `chat.search` ma limit żądań na minutę, więc jak
  /// w panelu bez szukania lokalnego.
  final Duration delay;
  final int pageSize;

  Timer? _debounce;
  Timer? _recheck;
  StreamSubscription<Set<String>?>? _changes;
  int _generation = 0;
  String? _localNext;
  bool _serverMore = false;
  int _serverOffset = 0;

  /// Zakres na urządzeniu widać od razu, przed pierwszym szukaniem.
  Future<void> _loadOldest() async {
    try {
      final oldest = await _local.oldest(rids: {rid});
      if (!isClosed && state.oldest == null) {
        emit(state.copyWith(oldest: () => oldest));
      }
    } on RcException catch (error) {
      debugPrint('Zakres szukania w pokoju: ${error.runtimeType}');
    }
  }

  /// Wiadomość z wyników urządzenia zniknęła z bazy albo się zmieniła: wyniki odświeżają się
  /// na miejscu. Wyników z serwera to nie dotyczy (nie ma ich w bazie).
  void _onChanged(Set<String>? rids) {
    if (state.status != RoomSearchStatus.ready ||
        (rids != null && !rids.contains(rid)) ||
        !state.results.any((r) => !r.server)) {
      return;
    }
    _recheck?.cancel();
    _recheck = Timer(delay, () => unawaited(_recheckResults()));
  }

  Future<void> _recheckResults() async {
    final results = state.results;
    final generation = _generation;
    try {
      final fresh = {
        for (final hit in await _local.recheck(_query, [
          for (final r in results)
            if (!r.server) MessageSearchHit(r.message, r.highlights),
        ]))
          hit.message.id: hit,
      };
      if (isClosed || generation != _generation) return;
      if (!identical(results, state.results)) return _onChanged(null);
      emit(
        state.copyWith(
          results: [
            for (final r in results)
              if (r.server)
                r
              else if (fresh[r.message.id] case final hit?)
                RoomSearchResult(hit.message, hit.highlights),
          ],
        ),
      );
    } on RcException catch (error) {
      debugPrint('Odświeżenie wyników w pokoju: ${error.runtimeType}');
    }
  }

  MessageSearchQuery get _query =>
      MessageSearchQuery(text: state.text, rids: {rid});

  /// Szukany tekst; szuka po [delay] od ostatniej zmiany.
  void search(String text) {
    if (text == state.text) return;
    emit(state.copyWith(text: text));
    _debounce?.cancel();
    _generation++;
    _debounce = Timer(delay, () => unawaited(refresh()));
  }

  Future<void> refresh() async {
    _debounce?.cancel();
    final generation = ++_generation;
    if (state.text.trim().isEmpty) {
      emit(RoomSearchState(text: state.text, oldest: state.oldest));
      return;
    }
    emit(
      state.copyWith(
        status: state.status == RoomSearchStatus.ready
            ? RoomSearchStatus.ready
            : RoomSearchStatus.loading,
        loadingMore: false,
        serverFailure: () => null,
      ),
    );
    try {
      final oldest = await _local.oldest(rids: {rid});
      final page = await _local.search(_query, limit: pageSize);
      if (isClosed || generation != _generation) return;
      _localNext = page.next;
      // Każde zapytanie znów próbuje serwera: połączenie mogło wrócić.
      _serverMore = !localOnly();
      _serverOffset = 0;
      emit(
        state.copyWith(
          status: RoomSearchStatus.ready,
          offline: false,
          oldest: () => oldest,
          results: [
            for (final hit in page.hits)
              RoomSearchResult(hit.message, hit.highlights),
          ],
          hasMore: _localNext != null || _serverMore,
        ),
      );
    } on RcException catch (error) {
      debugPrint('Szukanie w pokoju: ${error.runtimeType}');
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(status: RoomSearchStatus.failed, results: const []));
    }
  }

  /// Kolejna strona: z urządzenia, a po nich z serwera.
  Future<void> loadMore() async {
    if (state.status != RoomSearchStatus.ready ||
        !state.hasMore ||
        state.loadingMore ||
        (_debounce?.isActive ?? false)) {
      return;
    }
    final generation = _generation;
    emit(state.copyWith(loadingMore: true, serverFailure: () => null));
    final localNext = _localNext;
    if (localNext != null) {
      await _moreLocal(generation, localNext);
    } else {
      await _moreServer(generation);
    }
  }

  Future<void> _moreLocal(int generation, String next) async {
    try {
      final page = await _local.search(_query, next: next, limit: pageSize);
      if (isClosed || generation != _generation) return;
      _localNext = page.next;
      emit(
        state.copyWith(
          loadingMore: false,
          results: [
            ...state.results,
            for (final hit in page.hits)
              RoomSearchResult(hit.message, hit.highlights),
          ],
          hasMore: _localNext != null || _serverMore,
        ),
      );
    } on RcException {
      if (isClosed || generation != _generation) return;
      // Reszta urządzenia przepada, ale serwer może jeszcze coś znaleźć.
      _localNext = null;
      emit(state.copyWith(loadingMore: false, hasMore: _serverMore));
    }
  }

  Future<void> _moreServer(int generation) async {
    final offset = _serverOffset;
    try {
      final page = await _rest.searchMessages(
        rid,
        state.text,
        count: pageSize,
        offset: offset,
      );
      if (isClosed || generation != _generation) return;
      _serverOffset = offset + page.messages.length;
      _serverMore =
          page.messages.isNotEmpty && page.messages.length >= pageSize;
      final known = {for (final r in state.results) r.message.id};
      emit(
        state.copyWith(
          loadingMore: false,
          results: [
            ...state.results,
            for (final message in page.messages)
              if (!known.contains(message.id))
                RoomSearchResult(
                  message,
                  _local.highlight(message, state.text),
                  server: true,
                ),
          ],
          hasMore: _serverMore,
        ),
      );
    } on RcNetworkException {
      if (isClosed || generation != _generation) return;
      _serverMore = false;
      emit(state.copyWith(loadingMore: false, hasMore: false, offline: true));
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          loadingMore: false,
          serverFailure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    _debounce?.cancel();
    _recheck?.cancel();
    await _changes?.cancel();
    return super.close();
  }
}
