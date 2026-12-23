import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Zakres dat filtra szukania, liczony od chwili zapytania; [custom]: dni z
/// [MessageSearchFilters.days].
enum SearchDateRange { any, week, month, year, older, custom }

/// Własny zakres dat: dni kalendarza urządzenia, oba włącznie.
typedef SearchDays = ({DateTime first, DateTime last});

/// Pokój wybrany w filtrze: id i nazwa do pokazania.
typedef SearchRoom = ({String rid, String name});

/// Filtry szukania we wszystkich pokojach.
@immutable
final class MessageSearchFilters {
  const MessageSearchFilters({
    this.author,
    this.room,
    this.date = SearchDateRange.any,
    this.days,
    this.files = false,
  });

  final UserRef? author;
  final SearchRoom? room;
  final SearchDateRange date;

  /// Dni zakresu [SearchDateRange.custom].
  final SearchDays? days;

  /// Tylko wiadomości z plikami.
  final bool files;

  bool get isEmpty =>
      author == null && room == null && date == SearchDateRange.any && !files;

  MessageSearchFilters copyWith({
    UserRef? Function()? author,
    SearchRoom? Function()? room,
    SearchDateRange? date,
    SearchDays? Function()? days,
    bool? files,
  }) => MessageSearchFilters(
    author: author != null ? author() : this.author,
    room: room != null ? room() : this.room,
    date: date ?? this.date,
    days: days != null ? days() : this.days,
    files: files ?? this.files,
  );

  @override
  bool operator ==(Object other) =>
      other is MessageSearchFilters &&
      other.author == author &&
      other.room == room &&
      other.date == date &&
      other.days == days &&
      other.files == files;

  @override
  int get hashCode => Object.hash(author, room, date, days, files);
}

enum MessageSearchStatus {
  /// Bez tekstu i filtrów: nic nie szukamy.
  idle,
  loading,
  ready,
  failed,
}

@immutable
final class MessageSearchState {
  const MessageSearchState({
    this.text = '',
    this.filters = const MessageSearchFilters(),
    this.status = MessageSearchStatus.idle,
    this.hits = const [],
    this.hasMore = false,
    this.loadingMore = false,
    this.moreFailed = false,
    this.oldest,
    this.index = const SearchIndexState(ready: true),
    this.focusRequests = 0,
  });

  final String text;
  final MessageSearchFilters filters;
  final MessageSearchStatus status;

  /// Od najnowszej.
  final List<MessageSearchHit> hits;
  final bool hasMore;
  final bool loadingMore;

  /// Nie udało się wczytać kolejnej strony.
  final bool moreFailed;

  /// Najstarsza wiadomość na urządzeniu w szukanym zakresie pokoi; null: żadnej.
  final DateTime? oldest;
  final SearchIndexState index;

  /// Rośnie przy każdej prośbie o fokus pola (skrót klawiszowy na otwartym ekranie).
  final int focusRequests;

  MessageSearchState copyWith({
    String? text,
    MessageSearchFilters? filters,
    MessageSearchStatus? status,
    List<MessageSearchHit>? hits,
    bool? hasMore,
    bool? loadingMore,
    bool? moreFailed,
    DateTime? Function()? oldest,
    SearchIndexState? index,
    int? focusRequests,
  }) => MessageSearchState(
    text: text ?? this.text,
    filters: filters ?? this.filters,
    status: status ?? this.status,
    hits: hits ?? this.hits,
    hasMore: hasMore ?? this.hasMore,
    loadingMore: loadingMore ?? this.loadingMore,
    moreFailed: moreFailed ?? this.moreFailed,
    oldest: oldest != null ? oldest() : this.oldest,
    index: index ?? this.index,
    focusRequests: focusRequests ?? this.focusRequests,
  );

  @override
  bool operator ==(Object other) =>
      other is MessageSearchState &&
      other.text == text &&
      other.filters == filters &&
      other.status == status &&
      listEquals(other.hits, hits) &&
      other.hasMore == hasMore &&
      other.loadingMore == loadingMore &&
      other.moreFailed == moreFailed &&
      other.oldest == oldest &&
      other.index == index &&
      other.focusRequests == focusRequests;

  @override
  int get hashCode => Object.hash(
    text,
    filters,
    status,
    Object.hashAll(hits),
    hasMore,
    loadingMore,
    moreFailed,
    oldest,
    index,
    focusRequests,
  );
}

/// Szukanie wiadomości we wszystkich pokojach w bazie urządzenia (SRCH-06): wyniki na
/// bieżąco podczas pisania, filtry i kolejne strony. Odpowiedź na nieaktualne zapytanie jest
/// odrzucana. Jeden na konto, więc po przejściu do wiadomości i powrocie wyniki zostają.
class MessageSearchCubit extends Cubit<MessageSearchState> {
  MessageSearchCubit(
    this._search, {
    DateTime Function()? now,
    this.delay = const Duration(milliseconds: 150),
    this.pageSize = 30,
  }) : _now = now ?? DateTime.now,
       super(const MessageSearchState()) {
    _index = _search?.watchIndex().listen(_onIndex, onError: (Object _) {});
    _changes = _search?.watchChanges().listen(_onChanged);
    unawaited(_loadOldest());
  }

  /// Null: konto bez szukania lokalnego.
  final LocalMessageSearch? _search;
  final DateTime Function() _now;

  /// Opóźnienie szukania po ostatniej zmianie tekstu.
  final Duration delay;
  final int pageSize;

  StreamSubscription<SearchIndexState>? _index;
  StreamSubscription<Set<String>?>? _changes;
  Timer? _debounce;
  Timer? _recheck;
  int _generation = 0;
  String? _next;

  bool get available => _search != null;

  void _onIndex(SearchIndexState index) {
    if (isClosed) return;
    final finished = index.ready && !state.index.ready;
    emit(state.copyWith(index: index));
    // Indeks zbudowany w tle: wyniki mogły być niepełne.
    if (finished && state.status != MessageSearchStatus.idle) {
      unawaited(refresh());
    }
  }

  /// Wiadomość z wyników zniknęła z bazy albo się zmieniła (np. usunięta na serwerze, co
  /// wykryło sprawdzenie po szukaniu): wyniki odświeżają się bez zmiany miejsca na liście.
  void _onChanged(Set<String>? rids) {
    if (state.status != MessageSearchStatus.ready ||
        (rids != null &&
            !state.hits.any((h) => rids.contains(h.message.rid)))) {
      return;
    }
    _recheck?.cancel();
    _recheck = Timer(delay, () => unawaited(_recheckHits()));
  }

  Future<void> _recheckHits() async {
    final search = _search;
    final hits = state.hits;
    if (search == null || hits.isEmpty) return;
    final generation = _generation;
    try {
      final fresh = await search.recheck(_query(), hits);
      if (isClosed || generation != _generation) return;
      // Kolejna strona doszła w trakcie: jeszcze raz z nią.
      if (!identical(hits, state.hits)) return _onChanged(null);
      emit(state.copyWith(hits: fresh));
    } on RcException catch (error) {
      debugPrint('Odświeżenie wyników: ${error.runtimeType}');
    }
  }

  MessageSearchQuery _query() {
    final filters = state.filters;
    final now = _now();
    DateTime ago(int count) => now.subtract(Duration(days: count));
    final room = filters.room;
    final days = filters.date == SearchDateRange.custom ? filters.days : null;
    return MessageSearchQuery(
      text: state.text,
      authorId: filters.author?.id,
      rids: room == null ? null : {room.rid},
      from: switch (filters.date) {
        SearchDateRange.week => ago(7),
        SearchDateRange.month => ago(30),
        SearchDateRange.year => ago(365),
        _ => days?.first,
      },
      to: switch (filters.date) {
        SearchDateRange.older => ago(365),
        // Do końca ostatniego dnia (północ następnego w strefie urządzenia).
        _ when days != null => DateTime(
          days.last.year,
          days.last.month,
          days.last.day + 1,
        ),
        _ => null,
      },
      hasFile: filters.files,
    );
  }

  Future<void> _loadOldest() async {
    final search = _search;
    if (search == null) return;
    final room = state.filters.room;
    try {
      final oldest = await search.oldest(
        rids: room == null ? null : {room.rid},
      );
      if (!isClosed) emit(state.copyWith(oldest: () => oldest));
    } on RcException {
      // Zakres jest tylko podpowiedzią.
    }
  }

  /// Szukany tekst; szuka po [delay] od ostatniej zmiany.
  void setText(String text) {
    if (text == state.text) return;
    emit(state.copyWith(text: text));
    _debounce?.cancel();
    _generation++;
    _debounce = Timer(delay, () => unawaited(refresh()));
  }

  /// Nowe filtry działają od razu.
  Future<void> setFilters(MessageSearchFilters filters) async {
    if (filters == state.filters) return;
    final roomChanged = filters.room != state.filters.room;
    emit(state.copyWith(filters: filters));
    if (roomChanged) unawaited(_loadOldest());
    await refresh();
  }

  /// Prośba o fokus pola szukania (skrót, pozycja na liście pokoi). Ekran może jeszcze
  /// nie istnieć: weźmie ją po zbudowaniu ([takeFocusRequest]).
  void requestFocus() =>
      emit(state.copyWith(focusRequests: state.focusRequests + 1));

  int _focusTaken = 0;

  /// Czy jest niewykonana prośba o fokus; od teraz wykonana.
  bool takeFocusRequest() {
    final pending = state.focusRequests > _focusTaken;
    _focusTaken = state.focusRequests;
    return pending;
  }

  /// Pierwsza strona od nowa.
  Future<void> refresh() async {
    _debounce?.cancel();
    final generation = ++_generation;
    final search = _search;
    // Zakres na urządzeniu rośnie z pobieraniem historii.
    unawaited(_loadOldest());
    if (search == null ||
        (state.text.trim().isEmpty && state.filters.isEmpty)) {
      _next = null;
      emit(
        state.copyWith(
          status: MessageSearchStatus.idle,
          hits: const [],
          hasMore: false,
          loadingMore: false,
          moreFailed: false,
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        status: state.status == MessageSearchStatus.ready
            ? MessageSearchStatus.ready
            : MessageSearchStatus.loading,
        loadingMore: false,
        moreFailed: false,
      ),
    );
    try {
      final page = await search.search(_query(), limit: pageSize);
      if (isClosed || generation != _generation) return;
      _next = page.next;
      emit(
        state.copyWith(
          status: MessageSearchStatus.ready,
          hits: page.hits,
          hasMore: page.next != null,
        ),
      );
    } on RcException catch (error) {
      debugPrint('Szukanie lokalne: ${error.runtimeType}');
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(status: MessageSearchStatus.failed, hits: const []));
    }
  }

  /// Kolejna strona (starsze trafienia).
  Future<void> loadMore() async {
    final search = _search;
    final next = _next;
    if (search == null ||
        next == null ||
        state.status != MessageSearchStatus.ready ||
        state.loadingMore ||
        (_debounce?.isActive ?? false)) {
      return;
    }
    final generation = _generation;
    emit(state.copyWith(loadingMore: true, moreFailed: false));
    try {
      final page = await search.search(_query(), next: next, limit: pageSize);
      if (isClosed || generation != _generation) return;
      _next = page.next;
      emit(
        state.copyWith(
          loadingMore: false,
          hits: [...state.hits, ...page.hits],
          hasMore: page.next != null,
        ),
      );
    } on RcException {
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(loadingMore: false, moreFailed: true));
    }
  }

  @override
  Future<void> close() async {
    _debounce?.cancel();
    _recheck?.cancel();
    await _index?.cancel();
    await _changes?.cancel();
    return super.close();
  }
}
