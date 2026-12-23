import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/room/clock.dart';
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
    this.failure,
  });

  final DirectoryType type;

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
    failure,
  );

  @override
  String toString() =>
      'CatalogState($type, "$text", ${sort.query}, ${entries.length}/$total, '
      'loading: $loading, more: $loadingMore, emails: $canSeeEmails, $failure)';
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
    if (type == state.type) return;
    final sort = type.sortFields.contains(state.sort.field)
        ? state.sort
        : DirectorySort.byName;
    _query(state.copyWith(type: type, sort: sort, entries: const [], total: 0));
  }

  void setText(String text) {
    if (text == state.text) return;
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

  @override
  Future<void> close() async {
    _debounceTimer?.cancel();
    await _permissionsSub.cancel();
    return super.close();
  }
}
