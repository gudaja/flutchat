import 'dart:async';

import 'package:flutchat/src/local_search/search_operators.dart';
import 'package:flutchat/src/rooms/search_key.dart';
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

/// Pokoje konta do rozstrzygania operatora `w:`: każda nazwa pokoju osobno (np. nazwa
/// i imię i nazwisko w rozmowie bezpośredniej), ten sam `rid` może wystąpić kilka razy.
typedef SearchRoomLookup = List<SearchRoom> Function();

/// Ograniczenia z operatorów w tekście (SRCH-05) po rozstrzygnięciu nazw osób i pokoi.
/// Mają pierwszeństwo przed filtrami, a filtry na ekranie pokazują wynik połączenia.
@immutable
final class SearchOperatorFilters {
  const SearchOperatorFilters({
    this.author,
    this.room,
    this.after,
    this.before,
    this.files = false,
    this.links = false,
    this.pinned = false,
    this.missingAuthor,
    this.missingRoom,
  });

  final UserRef? author;
  final SearchRoom? room;

  /// Dni z `po:` i `przed:` (bez obu dni granicznych).
  final SearchDay? after;
  final SearchDay? before;
  final bool files;
  final bool links;
  final bool pinned;

  /// Nazwa z `od:`, której nie ma jednoznacznie wśród autorów na urządzeniu.
  final String? missingAuthor;

  /// Nazwa z `w:`, której nie ma jednoznacznie wśród pokoi konta.
  final String? missingRoom;

  bool get hasDates => after != null || before != null;

  @override
  bool operator ==(Object other) =>
      other is SearchOperatorFilters &&
      other.author == author &&
      other.room == room &&
      other.after == after &&
      other.before == before &&
      other.files == files &&
      other.links == links &&
      other.pinned == pinned &&
      other.missingAuthor == missingAuthor &&
      other.missingRoom == missingRoom;

  @override
  int get hashCode => Object.hash(
    author,
    room,
    after,
    before,
    files,
    links,
    pinned,
    missingAuthor,
    missingRoom,
  );
}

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
    this.operators = const SearchOperatorFilters(),
  });

  final String text;
  final MessageSearchFilters filters;

  /// Operatory z [text] ostatniego szukania po rozstrzygnięciu nazw.
  final SearchOperatorFilters operators;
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
    SearchOperatorFilters? operators,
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
    operators: operators ?? this.operators,
  );

  /// Osoba widoczna w filtrze: z `od:` albo z wyboru.
  UserRef? get author => operators.author ?? filters.author;

  /// Pokój widoczny w filtrze: z `w:` albo z wyboru.
  SearchRoom? get room => operators.room ?? filters.room;

  /// Tylko z plikami: z `ma:plik` albo z wyboru.
  bool get files => operators.files || filters.files;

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
      other.focusRequests == focusRequests &&
      other.operators == operators;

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
    operators,
  );
}

/// Szukanie wiadomości we wszystkich pokojach w bazie urządzenia (SRCH-06): wyniki na
/// bieżąco podczas pisania, filtry, operatory w tekście (SRCH-05) i kolejne strony.
/// Odpowiedź na nieaktualne zapytanie jest odrzucana. Jeden na konto, więc po przejściu do
/// wiadomości i powrocie wyniki zostają.
class MessageSearchCubit extends Cubit<MessageSearchState> {
  MessageSearchCubit(
    this._search, {
    DateTime Function()? now,
    this.delay = const Duration(milliseconds: 150),
    this.pageSize = 30,
    this.rooms,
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

  /// Pokoje do operatora `w:`; ustawia ekran szukania (zna listę pokoi). Null: operator
  /// `w:` niczego nie znajduje.
  SearchRoomLookup? rooms;

  StreamSubscription<SearchIndexState>? _index;
  StreamSubscription<Set<String>?>? _changes;
  Timer? _debounce;
  Timer? _recheck;
  int _generation = 0;
  String? _next;

  /// Zapytanie pokazanych wyników (kolejne strony i odświeżenie po zmianach).
  MessageSearchQuery? _shown;

  bool get available => _search != null;

  /// Dziś w kalendarzu urządzenia (operatory `dziś` i `wczoraj`).
  SearchDay get _today {
    final now = _now().toLocal();
    return (year: now.year, month: now.month, day: now.day);
  }

  /// Rozbiór bieżącego tekstu.
  ParsedSearch get parsed => parseSearch(state.text, today: _today);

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
    final query = _shown;
    if (search == null || hits.isEmpty || query == null) return;
    final generation = _generation;
    try {
      final fresh = await search.recheck(query, hits);
      if (isClosed || generation != _generation) return;
      // Kolejna strona doszła w trakcie: jeszcze raz z nią.
      if (!identical(hits, state.hits)) return _onChanged(null);
      emit(state.copyWith(hits: fresh));
    } on RcException catch (error) {
      debugPrint('Odświeżenie wyników: ${error.runtimeType}');
    }
  }

  /// Osoba z `od:`: nazwa użytkownika albo imię i nazwisko autora z bazy, bez znaczenia
  /// wielkości liter i ogonków; inaczej jedyny autor, którego nazwa zawiera [name].
  Future<UserRef?> _author(String name) async {
    final search = _search;
    if (search == null) return null;
    final key = searchKey(name);
    final found = await search.authors(text: name, limit: 50);
    for (final user in found) {
      if (searchKey(user.username ?? '') == key) return user;
    }
    final named = [
      for (final user in found)
        if (searchKey(user.name ?? '') == key) user,
    ];
    if (named.length == 1) return named.single;
    return found.length == 1 ? found.single : null;
  }

  /// Pokój z `w:`: nazwa bez znaczenia wielkości liter i ogonków; inaczej jedyny pokój,
  /// którego nazwa zawiera [name].
  SearchRoom? _room(String name) {
    final all = rooms?.call() ?? const <SearchRoom>[];
    final key = searchKey(name);
    final exact = {
      for (final room in all)
        if (searchKey(room.name) == key) room.rid: room,
    };
    if (exact.length == 1) return exact.values.single;
    if (exact.isNotEmpty) return null;
    final partial = {
      for (final room in all)
        if (searchKey(room.name).contains(key)) room.rid: room,
    };
    return partial.length == 1 ? partial.values.single : null;
  }

  Future<SearchOperatorFilters> _operators(ParsedSearch parsed) async {
    final authorName = parsed.author;
    final roomName = parsed.room;
    final author = authorName == null ? null : await _author(authorName);
    final room = roomName == null ? null : _room(roomName);
    return SearchOperatorFilters(
      author: author,
      room: room,
      after: parsed.after,
      before: parsed.before,
      files: parsed.hasFile,
      links: parsed.hasLink,
      pinned: parsed.pinned,
      missingAuthor: authorName != null && author == null ? authorName : null,
      missingRoom: roomName != null && room == null ? roomName : null,
    );
  }

  MessageSearchQuery _query(ParsedSearch parsed, SearchOperatorFilters ops) {
    final filters = state.filters;
    final now = _now();
    DateTime ago(int count) => now.subtract(Duration(days: count));
    final room = ops.room ?? filters.room;
    final days = filters.date == SearchDateRange.custom ? filters.days : null;
    // Daty z operatorów zastępują filtr daty (filtr pokazuje je jako własny zakres).
    final after = ops.after;
    final before = ops.before;
    return MessageSearchQuery(
      text: parsed.text,
      exclude: parsed.excluded,
      authorId: (ops.author ?? filters.author)?.id,
      rids: room == null ? null : {room.rid},
      from: ops.hasDates
          ? (after == null
                ? null
                : DateTime(after.year, after.month, after.day + 1))
          : switch (filters.date) {
              SearchDateRange.week => ago(7),
              SearchDateRange.month => ago(30),
              SearchDateRange.year => ago(365),
              _ => days?.first,
            },
      to: ops.hasDates
          ? (before == null
                ? null
                : DateTime(before.year, before.month, before.day))
          : switch (filters.date) {
              SearchDateRange.older => ago(365),
              // Do końca ostatniego dnia (północ następnego w strefie urządzenia).
              _ when days != null => DateTime(
                days.last.year,
                days.last.month,
                days.last.day + 1,
              ),
              _ => null,
            },
      hasFile: filters.files || ops.files,
      hasLink: ops.links,
      pinnedOnly: ops.pinned,
    );
  }

  Future<void> _loadOldest() async {
    final search = _search;
    if (search == null) return;
    final room = state.room;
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

  /// Nowe filtry działają od razu. Zmieniony filtr zastępuje operator tej samej rzeczy
  /// w tekście (usuwa go), żeby pole i filtry pokazywały to samo.
  Future<void> setFilters(MessageSearchFilters filters) async {
    final old = state.filters;
    final ops = <SearchOperator>{
      if (filters.author != old.author) SearchOperator.author,
      if (filters.room != old.room) SearchOperator.room,
      if (filters.date != old.date || filters.days != old.days) ...{
        SearchOperator.before,
        SearchOperator.after,
      },
      if (filters.files != old.files) SearchOperator.hasFile,
    };
    await _apply(filters, ops);
  }

  /// Osoba z okna wyboru (null: wszyscy); usuwa `od:` z tekstu.
  Future<void> setAuthor(UserRef? author) => _apply(
    state.filters.copyWith(author: () => author),
    {SearchOperator.author},
  );

  /// Pokój z okna wyboru (null: wszystkie); usuwa `w:` z tekstu.
  Future<void> setRoom(SearchRoom? room) =>
      _apply(state.filters.copyWith(room: () => room), {SearchOperator.room});

  /// Zakres dat z menu; usuwa `przed:` i `po:` z tekstu.
  Future<void> setDate(SearchDateRange date, {SearchDays? days}) => _apply(
    state.filters.copyWith(date: date, days: () => days),
    {SearchOperator.before, SearchOperator.after},
  );

  /// Tylko z plikami; wyłączenie usuwa też `ma:plik` z tekstu.
  Future<void> setFiles({required bool files}) => _apply(
    state.filters.copyWith(files: files),
    {if (!files) SearchOperator.hasFile},
  );

  Future<void> _apply(
    MessageSearchFilters filters,
    Set<SearchOperator> strip,
  ) async {
    final text = strip.isEmpty ? state.text : parsed.without(strip);
    if (filters == state.filters && text == state.text) return;
    emit(state.copyWith(filters: filters, text: text));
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
    final parsed = this.parsed;
    if (search == null || (parsed.isEmpty && state.filters.isEmpty)) {
      _next = null;
      _shown = null;
      emit(
        state.copyWith(
          status: MessageSearchStatus.idle,
          hits: const [],
          hasMore: false,
          loadingMore: false,
          moreFailed: false,
          operators: const SearchOperatorFilters(),
        ),
      );
      // Zakres na urządzeniu rośnie z pobieraniem historii.
      unawaited(_loadOldest());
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
      final ops = await _operators(parsed);
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(operators: ops));
      // Zakres na urządzeniu rośnie z pobieraniem historii i zależy od pokoju.
      unawaited(_loadOldest());
      // Nazwa spoza urządzenia: nic nie pasuje, ekran mówi dlaczego.
      if (ops.missingAuthor != null || ops.missingRoom != null) {
        _next = null;
        _shown = null;
        emit(
          state.copyWith(
            status: MessageSearchStatus.ready,
            hits: const [],
            hasMore: false,
          ),
        );
        return;
      }
      final query = _query(parsed, ops);
      final page = await search.search(query, limit: pageSize);
      if (isClosed || generation != _generation) return;
      _next = page.next;
      _shown = query;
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
    final query = _shown;
    if (search == null ||
        next == null ||
        query == null ||
        state.status != MessageSearchStatus.ready ||
        state.loadingMore ||
        (_debounce?.isActive ?? false)) {
      return;
    }
    final generation = _generation;
    emit(state.copyWith(loadingMore: true, moreFailed: false));
    try {
      final page = await search.search(query, next: next, limit: pageSize);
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
