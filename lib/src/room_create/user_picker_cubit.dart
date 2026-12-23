import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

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

  /// Pasujący użytkownicy bez siebie, wykluczonych i już wybranych.
  final List<UserRef> suggestions;

  /// Wybrani, w kolejności wyboru.
  final List<UserRef> selected;
  final Failure? failure;

  bool isSelected(String userId) => selected.any((u) => u.id == userId);

  UserPickerState copyWith({
    String? query,
    bool? searching,
    List<UserRef>? suggestions,
    List<UserRef>? selected,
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

/// Wybór osób do nowego pokoju albo do dodania do pokoju: podpowiedzi z `spotlight`
/// (po [searchDelay], spóźnione odpowiedzi odrzucane) i lista wybranych.
class UserPickerCubit extends Cubit<UserPickerState> {
  UserPickerCubit({
    required this._rest,
    required this.myId,
    this.excluded = const {},
    this.searchDelay = const Duration(milliseconds: 300),
  }) : super(const UserPickerState());

  /// Siebie nie podpowiadamy.
  final String myId;

  /// Id osób, których nie podpowiadać (np. już członkowie pokoju).
  final Set<String> excluded;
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
    try {
      // Spotlight szuka osób po prefiksie `@`, pokoi po `#`; bez niego obu.
      final result = await _rest.spotlight(
        query.startsWith('@') ? query : '@$query',
      );
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(searching: false, suggestions: _filter(result.users)),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(searching: false, failure: () => Failure.fromRc(error)),
      );
    }
  }

  List<UserRef> _filter(List<UserRef> users) => [
    for (final user in users)
      if (user.id != myId &&
          !excluded.contains(user.id) &&
          !state.isSelected(user.id))
        user,
  ];

  void select(UserRef user) {
    if (state.isSelected(user.id) || user.id == myId) return;
    emit(
      state.copyWith(
        selected: [...state.selected, user],
        suggestions: [
          for (final u in state.suggestions)
            if (u.id != user.id) u,
        ],
      ),
    );
  }

  void unselect(String userId) {
    if (!state.isSelected(userId)) return;
    emit(
      state.copyWith(
        selected: [
          for (final u in state.selected)
            if (u.id != userId) u,
        ],
      ),
    );
  }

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
