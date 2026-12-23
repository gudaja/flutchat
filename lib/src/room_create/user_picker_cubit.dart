import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Osoba albo pokój do wyboru (członkowie pokoju i dyskusji, adresaci przekazania).
@immutable
final class Recipient {
  Recipient.user(UserRef this.user)
    : id = user.id,
      label = user.username ?? user.name ?? user.id,
      username = user.username,
      rid = null,
      entry = null;

  Recipient.room(RoomEntry this.entry, {required bool useRealName})
    : id = entry.rid,
      label = entry.title(useRealName: useRealName),
      username = null,
      rid = entry.rid,
      user = null;

  final String id;
  final String label;

  /// Osoba; null dla pokoju.
  final UserRef? user;

  /// Login osoby; null dla pokoju.
  final String? username;

  /// Pokój z mojej listy; null dla osoby.
  final String? rid;

  /// Pokój z rodzajem (ikona); null dla osoby.
  final RoomEntry? entry;

  @override
  bool operator ==(Object other) => other is Recipient && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Recipient($id)';
}

@immutable
final class UserPickerState {
  const UserPickerState({
    this.query = '',
    this.searching = false,
    this.suggestions = const [],
    this.selected = const [],
    this.failure,
  });

  final String query;
  final bool searching;

  /// Pasujące pokoje i osoby bez siebie, wykluczonych i już wybranych.
  final List<Recipient> suggestions;

  /// Wybrani, w kolejności wyboru.
  final List<Recipient> selected;
  final Failure? failure;

  /// Wybrane osoby (bez pokoi).
  List<UserRef> get selectedUsers => [
    for (final recipient in selected) ?recipient.user,
  ];

  bool isSelected(String id) => selected.any((r) => r.id == id);

  UserPickerState copyWith({
    String? query,
    bool? searching,
    List<Recipient>? suggestions,
    List<Recipient>? selected,
    Failure? Function()? failure,
  }) => UserPickerState(
    query: query ?? this.query,
    searching: searching ?? this.searching,
    suggestions: suggestions ?? this.suggestions,
    selected: selected ?? this.selected,
    failure: failure != null ? failure() : this.failure,
  );

  @override
  bool operator ==(Object other) =>
      other is UserPickerState &&
      other.query == query &&
      other.searching == searching &&
      listEquals(other.suggestions, suggestions) &&
      listEquals(other.selected, selected) &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(
    query,
    searching,
    Object.hashAll(suggestions),
    Object.hashAll(selected),
    failure,
  );
}

/// Wybór osób (albo z [rooms] także pokoi): podpowiedzi z `spotlight` (po [searchDelay],
/// spóźnione odpowiedzi odrzucane) i lista wybranych.
class UserPickerCubit extends Cubit<UserPickerState> {
  UserPickerCubit({
    required this._rest,
    required this.myId,
    this.excluded = const {},
    this.rooms,
    this.searchDelay = const Duration(milliseconds: 300),
  }) : super(const UserPickerState());

  /// Siebie nie podpowiadamy.
  final String myId;

  /// Id osób, których nie podpowiadać (np. już członkowie pokoju).
  final Set<String> excluded;

  /// Pokoje z mojej listy pasujące do zapytania, podpowiadane przed osobami; osoby
  /// o tej samej nazwie (rozmowa już na liście) są pomijane.
  final List<Recipient> Function(String query)? rooms;
  final Duration searchDelay;
  final RcRestApi _rest;
  int _generation = 0;
  Timer? _debounce;

  void search(String query) {
    if (query == state.query) return;
    final generation = ++_generation;
    _debounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      emit(
        state.copyWith(
          query: query,
          searching: false,
          suggestions: const [],
          failure: () => null,
        ),
      );
      return;
    }
    emit(state.copyWith(query: query, searching: true, failure: () => null));
    _debounce = Timer(searchDelay, () => unawaited(_run(trimmed, generation)));
  }

  Future<void> _run(String query, int generation) async {
    final rooms = _rooms(query);
    try {
      // Spotlight szuka osób po prefiksie `@`, pokoi po `#`; bez niego obu.
      final result = await _rest.spotlight(
        query.startsWith('@') ? query : '@$query',
      );
      if (isClosed || generation != _generation) return;
      final names = {for (final room in rooms) room.label};
      emit(
        state.copyWith(
          searching: false,
          suggestions: _filter([
            ...rooms,
            for (final user in result.users)
              if (user.username != null && !names.contains(user.username))
                Recipient.user(user),
          ]),
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          searching: false,
          suggestions: _filter(rooms),
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  List<Recipient> _rooms(String query) =>
      rooms?.call(query).take(5).toList() ?? const [];

  List<Recipient> _filter(List<Recipient> found) => [
    for (final recipient in found)
      if (recipient.id != myId &&
          !excluded.contains(recipient.id) &&
          !state.isSelected(recipient.id))
        recipient,
  ];

  void select(Recipient recipient) {
    if (state.isSelected(recipient.id) || recipient.id == myId) return;
    emit(
      state.copyWith(
        selected: [...state.selected, recipient],
        suggestions: [
          for (final r in state.suggestions)
            if (r.id != recipient.id) r,
        ],
      ),
    );
  }

  void unselect(String id) {
    if (!state.isSelected(id)) return;
    emit(
      state.copyWith(
        selected: [
          for (final r in state.selected)
            if (r.id != id) r,
        ],
      ),
    );
  }

  /// Zastępuje wybranych (np. po nieudanej wysyłce zostają tylko ci, do których się nie udało).
  void setSelected(List<Recipient> selected) =>
      emit(state.copyWith(selected: selected));

  void clear() {
    _generation++;
    _debounce?.cancel();
    emit(const UserPickerState());
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
