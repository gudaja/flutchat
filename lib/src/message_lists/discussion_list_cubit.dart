import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/message_lists/message_list_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

@immutable
final class DiscussionListState {
  const DiscussionListState({
    this.status = MessageListStatus.idle,
    this.discussions = const [],
    this.total = 0,
    this.loadingMore = false,
    this.failure,
    this.text = '',
  });

  final MessageListStatus status;
  final List<Room> discussions;
  final int total;
  final bool loadingMore;

  /// Błąd pierwszej albo kolejnej strony.
  final Failure? failure;

  /// Szukana nazwa.
  final String text;

  bool get hasMore =>
      status == MessageListStatus.ready && discussions.length < total;

  DiscussionListState copyWith({
    MessageListStatus? status,
    List<Room>? discussions,
    int? total,
    bool? loadingMore,
    Failure? Function()? failure,
    String? text,
  }) => DiscussionListState(
    status: status ?? this.status,
    discussions: discussions ?? this.discussions,
    total: total ?? this.total,
    loadingMore: loadingMore ?? this.loadingMore,
    failure: failure != null ? failure() : this.failure,
    text: text ?? this.text,
  );

  @override
  bool operator ==(Object other) =>
      other is DiscussionListState &&
      other.status == status &&
      listEquals(other.discussions, discussions) &&
      other.total == total &&
      other.loadingMore == loadingMore &&
      other.failure == failure &&
      other.text == text;

  @override
  int get hashCode => Object.hash(
    status,
    Object.hashAll(discussions),
    total,
    loadingMore,
    failure,
    text,
  );
}

/// Dyskusje pokoju stronami (`rooms.getDiscussions`), z szukaniem po nazwie po [searchDelay].
/// Odpowiedzi na nieaktualny tekst są odrzucane.
class DiscussionListCubit extends Cubit<DiscussionListState> {
  DiscussionListCubit({
    required this._rest,
    required this.rid,
    this.pageSize = 25,
    this.searchDelay = const Duration(milliseconds: 300),
  }) : super(const DiscussionListState());

  final String rid;
  final int pageSize;
  final Duration searchDelay;
  final RcRestApi _rest;
  int _generation = 0;
  Timer? _debounce;

  Future<DiscussionPage> _fetch(int offset) => _rest.discussions(
    rid,
    text: state.text.trim().isEmpty ? null : state.text.trim(),
    count: pageSize,
    offset: offset,
  );

  Future<void> refresh() async {
    _debounce?.cancel();
    final generation = ++_generation;
    emit(
      state.copyWith(
        status: MessageListStatus.loading,
        loadingMore: false,
        failure: () => null,
      ),
    );
    try {
      final page = await _fetch(0);
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: MessageListStatus.ready,
          discussions: page.discussions,
          total: page.total,
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: MessageListStatus.failed,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  Future<void> loadMore() async {
    if (!state.hasMore || state.loadingMore || (_debounce?.isActive ?? false)) {
      return;
    }
    final generation = _generation;
    emit(state.copyWith(loadingMore: true, failure: () => null));
    try {
      final page = await _fetch(state.discussions.length);
      if (isClosed || generation != _generation) return;
      final known = {for (final d in state.discussions) d.id};
      emit(
        state.copyWith(
          loadingMore: false,
          discussions: [
            ...state.discussions,
            for (final d in page.discussions)
              if (!known.contains(d.id)) d,
          ],
          // Pusta strona kończy listę, nawet gdy liczba z serwera mówi inaczej.
          total: page.discussions.isEmpty
              ? state.discussions.length
              : page.total,
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          loadingMore: false,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  void search(String text) {
    if (text == state.text) return;
    emit(state.copyWith(text: text));
    _debounce?.cancel();
    _generation++;
    _debounce = Timer(searchDelay, () => unawaited(refresh()));
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
