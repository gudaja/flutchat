import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/rooms/search_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Uprawnienie, które pokazuje adresy e-mail innych użytkowników w katalogu.
const viewFullOtherUserInfo = 'view-full-other-user-info';

@immutable
final class CatalogState {
  const CatalogState({
    this.type = DirectoryType.channels,
    this.text = '',
    this.sort = DirectorySort.byName,
    this.entries = const [],
    this.total = 0,
    this.fetched = 0,
    this.loading = true,
    this.loadingMore = false,
    this.canSeeEmails = false,
    this.myTeams = false,
    this.failure,
  });

  final DirectoryType type;

  /// Zakładka „Moje zespoły” (TEAM-06): zespoły użytkownika z `teams.list` zamiast katalogu
  /// serwera; [type] to wtedy [DirectoryType.teams].
  final bool myTeams;

  /// Tekst w polu wyszukiwania (zapytanie idzie po opóźnieniu).
  final String text;
  final DirectorySort sort;
  final List<DirectoryEntry> entries;

  /// Liczba wszystkich wyników zapytania na serwerze.
  final int total;

  /// Ile wierszy serwera już pobrano (przesunięcie następnej strony). Może być większe niż
  /// [entries]: wiersz, który między stronami przesunął się na serwerze, pojawia się drugi
  /// raz i jest pomijany.
  final int fetched;

  /// Trwa pobieranie pierwszej strony (nowe zapytanie).
  final bool loading;
  final bool loadingMore;

  /// Kolumna i sortowanie po e-mailu (tylko [DirectoryType.users]).
  final bool canSeeEmails;
  final Failure? failure;

  bool get hasMore => fetched < total;

  /// Pola sortowania dostępne dla bieżącego rodzaju.
  Set<DirectorySortField> get sortFields => {
    for (final field in type.sortFields)
      if (field != DirectorySortField.email || canSeeEmails) field,
  };

  CatalogState copyWith({
    DirectoryType? type,
    String? text,
    DirectorySort? sort,
    List<DirectoryEntry>? entries,
    int? total,
    int? fetched,
    bool? loading,
    bool? loadingMore,
    bool? canSeeEmails,
    bool? myTeams,
    Failure? Function()? failure,
  }) => CatalogState(
    type: type ?? this.type,
    text: text ?? this.text,
    sort: sort ?? this.sort,
    entries: entries ?? this.entries,
    total: total ?? this.total,
    fetched: fetched ?? this.fetched,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    canSeeEmails: canSeeEmails ?? this.canSeeEmails,
    myTeams: myTeams ?? this.myTeams,
    failure: failure == null ? this.failure : failure(),
  );

  @override
  bool operator ==(Object other) =>
      other is CatalogState &&
      other.type == type &&
      other.text == text &&
      other.sort == sort &&
      listEquals(other.entries, entries) &&
      other.total == total &&
      other.fetched == fetched &&
      other.loading == loading &&
      other.loadingMore == loadingMore &&
      other.canSeeEmails == canSeeEmails &&
      other.myTeams == myTeams &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(
    type,
    text,
    sort,
    Object.hashAll(entries),
    total,
    fetched,
    loading,
    loadingMore,
    canSeeEmails,
    myTeams,
    failure,
  );

  @override
  String toString() =>
      'CatalogState($type, "$text", ${sort.query}, ${entries.length}/$total, '
      'loading: $loading, more: $loadingMore, emails: $canSeeEmails, '
      'mine: $myTeams, $failure)';
}

/// Katalog (SRCH-03): kanały, użytkownicy i zespoły z `directory`, ze stronicowaniem,
/// sortowaniem i wyszukiwaniem.
///
/// Tekst idzie do serwera po [debounce] od ostatniej zmiany; zmiana rodzaju albo sortowania
/// od razu. Odpowiedzi na wcześniejsze zapytania (także spóźnione strony) są pomijane.
/// Sortowanie po e-mailu tylko z uprawnieniem [viewFullOtherUserInfo] (bez niego serwer
/// i tak nie zwraca adresów). Domyślny rodzaj z `Accounts_Directory_DefaultView`.
class CatalogCubit extends Cubit<CatalogState> {
  CatalogCubit({
    required this._rest,
    required this._permissions,
    required this._userRoles,
    this._teams,
    ServerSettings? settings,
    DirectoryType? type,
    this._clock = const SystemRoomClock(),
    this.debounce = const Duration(milliseconds: 300),
    this.pageSize = 25,
  }) : super(
         CatalogState(
           type:
               type ??
               DirectoryType.parse(
                 settings?.values['Accounts_Directory_DefaultView'],
               ),
         ),
       ) {
    emit(state.copyWith(canSeeEmails: _emailsAllowed(_permissions.state)));
    _permissionsSub = _permissions.stream.listen(_onPermissions);
    unawaited(_load(reset: true));
  }

  final RcRestApi _rest;
  final StateStreamable<Permissions> _permissions;
  final Iterable<String> _userRoles;

  /// `teams.list` dla zakładki „Moje zespoły”; null: bez tej zakładki.
  final RcTeamsApi? _teams;
  final RoomClock _clock;
  final Duration debounce;
  final int pageSize;

  late final StreamSubscription<Permissions> _permissionsSub;
  Timer? _debounceTimer;
  var _generation = 0;

  bool _emailsAllowed(Permissions permissions) =>
      permissions.has(viewFullOtherUserInfo, userRoles: _userRoles);

  void _onPermissions(Permissions permissions) {
    final allowed = _emailsAllowed(permissions);
    if (allowed == state.canSeeEmails) return;
    emit(state.copyWith(canSeeEmails: allowed));
    if (!allowed && state.sort.field == DirectorySortField.email) {
      setSort(DirectorySort.byName);
    }
  }

  void setType(DirectoryType type) {
    if (type == state.type && !state.myTeams) return;
    final sort = type.sortFields.contains(state.sort.field)
        ? state.sort
        : DirectorySort.byName;
    _query(
      state.copyWith(
        type: type,
        sort: sort,
        entries: const [],
        total: 0,
        myTeams: false,
      ),
    );
  }

  /// Zakładka „Moje zespoły” jest dostępna (konto ma klienta zespołów).
  bool get canListMyTeams => _teams != null;

  /// Moje zespoły (TEAM-06): wszystkie strony `teams.list` naraz, potem szukanie
  /// i sortowanie na miejscu (serwer nie szuka po nazwie w tej liście). Użytkownik należy
  /// zwykle do kilku zespołów, a górna granica chroni przed bardzo długą listą.
  void showMyTeams() {
    if (_teams == null || state.myTeams) return;
    _mine = null;
    final sort = DirectoryType.teams.sortFields.contains(state.sort.field)
        ? state.sort
        : DirectorySort.byName;
    _query(
      state.copyWith(
        type: DirectoryType.teams,
        sort: sort,
        entries: const [],
        total: 0,
        myTeams: true,
      ),
    );
  }

  /// Najwięcej zespołów w zakładce „Moje zespoły”.
  static const myTeamsLimit = 1000;

  /// Wczytane „moje zespoły” (przed szukaniem i sortowaniem).
  List<DirectoryRoom>? _mine;

  void setText(String text) {
    if (text == state.text) return;
    if (state.myTeams) {
      emit(_withMine(state.copyWith(text: text)));
      return;
    }
    final changed = text.trim() != state.text.trim();
    emit(state.copyWith(text: text));
    if (!changed) return;
    _generation++;
    _debounceTimer?.cancel();
    _debounceTimer = _clock.timer(debounce, () {
      _debounceTimer = null;
      unawaited(_load(reset: true));
    });
  }

  void setSort(DirectorySort sort) {
    if (sort == state.sort || !state.sortFields.contains(sort.field)) return;
    if (state.myTeams) {
      emit(_withMine(state.copyWith(sort: sort)));
      return;
    }
    _query(state.copyWith(sort: sort));
  }

  /// Ta sama kolumna odwraca kierunek, inna sortuje rosnąco.
  void toggleSort(DirectorySortField field) => setSort(
    state.sort.field == field ? state.sort.reversed : DirectorySort(field),
  );

  void _query(CatalogState next) {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    emit(next);
    unawaited(_load(reset: true));
  }

  /// Następna strona (przy końcu listy).
  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    // Nowe zapytanie czeka na opóźnienie: jego strona nie pasuje do pokazanych wyników.
    if (state.failure != null || _debounceTimer != null) return;
    await _load(reset: false);
  }

  /// Ponawia nieudane zapytanie albo stronę.
  Future<void> retry() async {
    if (state.failure == null) return;
    await _load(reset: state.entries.isEmpty);
  }

  Future<void> _load({required bool reset}) async {
    if (state.myTeams) return _loadMine();
    final generation = reset ? ++_generation : _generation;
    final offset = reset ? 0 : state.fetched;
    emit(
      state.copyWith(
        loading: reset,
        loadingMore: !reset,
        entries: reset ? const [] : null,
        total: reset ? 0 : null,
        fetched: reset ? 0 : null,
        failure: () => null,
      ),
    );
    try {
      final page = await _rest.directory(
        state.type,
        text: state.text,
        sort: state.sort,
        offset: offset,
        count: pageSize,
      );
      if (isClosed || generation != _generation) return;
      // Stronicowanie po przesunięciu: wiersze dodane lub usunięte na serwerze między
      // stronami przesuwają resztę, więc ten sam wiersz może przyjść drugi raz.
      final seen = {for (final entry in state.entries) entry.id};
      final fetched = offset + page.entries.length;
      emit(
        state.copyWith(
          entries: [
            ...state.entries,
            ...page.entries.where((entry) => seen.add(entry.id)),
          ],
          fetched: fetched,
          // Pusta strona kończy listę, nawet gdy liczba wyników jest już nieaktualna.
          total: page.entries.isEmpty ? fetched : page.total,
          loading: false,
          loadingMore: false,
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          loading: false,
          loadingMore: false,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  Future<void> _loadMine() async {
    final teams = _teams!;
    final generation = ++_generation;
    emit(
      state.copyWith(
        loading: true,
        loadingMore: false,
        entries: const [],
        total: 0,
        fetched: 0,
        failure: () => null,
      ),
    );
    try {
      final all = <TeamSummary>[];
      while (all.length < myTeamsLimit) {
        final page = await teams.myTeams(offset: all.length);
        if (isClosed || generation != _generation) return;
        all.addAll(page.teams);
        if (page.teams.isEmpty || all.length >= page.total) break;
      }
      final seen = <String>{};
      _mine = [
        for (final team in all)
          if (seen.add(team.roomId))
            DirectoryRoom(
              id: team.roomId,
              type: team.private ? RoomType.privateGroup : RoomType.channel,
              name: team.name,
              usersCount: team.members,
              roomsCount: team.channels,
              createdAt: team.createdAt,
              teamId: team.id,
              teamMain: true,
            ),
      ];
      emit(_withMine(state.copyWith(loading: false)));
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(loading: false, failure: () => Failure.fromRc(error)),
      );
    }
  }

  /// [next] z wierszami „moich zespołów” przefiltrowanymi po tekście i posortowanymi.
  CatalogState _withMine(CatalogState next) {
    final mine = _mine;
    if (mine == null) return next;
    final key = searchKey(next.text.trim());
    final rows = [
      for (final room in mine)
        if (key.isEmpty || searchKey(room.title).contains(key)) room,
    ];
    final sort = next.sort;
    int compare(DirectoryRoom a, DirectoryRoom b) {
      final primary = switch (sort.field) {
        DirectorySortField.usersCount => a.usersCount.compareTo(b.usersCount),
        DirectorySortField.createdAt => _compareDates(a.createdAt, b.createdAt),
        _ => 0,
      };
      return primary != 0
          ? primary
          : searchKey(a.title).compareTo(searchKey(b.title));
    }

    rows.sort((a, b) => sort.ascending ? compare(a, b) : compare(b, a));
    return next.copyWith(
      entries: rows,
      total: rows.length,
      fetched: rows.length,
    );
  }

  /// Bez daty przed datami.
  static int _compareDates(DateTime? a, DateTime? b) => a == null
      ? (b == null ? 0 : -1)
      : b == null
      ? 1
      : a.compareTo(b);

  @override
  Future<void> close() async {
    _debounceTimer?.cancel();
    await _permissionsSub.cancel();
    return super.close();
  }
}
