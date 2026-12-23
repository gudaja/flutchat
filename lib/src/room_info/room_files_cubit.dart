import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/room_info/room_members_cubit.dart'
    show PagedStatus;
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

export 'package:flutchat/src/room_info/room_members_cubit.dart'
    show PagedStatus;

@immutable
final class RoomFilesState {
  const RoomFilesState({
    this.status = PagedStatus.idle,
    this.files = const [],
    this.total = 0,
    this.type = RoomFileType.all,
    this.name = '',
    this.loadingMore = false,
    this.failure,
  });

  final PagedStatus status;

  /// Od najnowszego.
  final List<RoomFile> files;
  final int total;
  final RoomFileType type;

  /// Szukana nazwa pliku, jak wpisana.
  final String name;
  final bool loadingMore;
  final Failure? failure;

  bool get hasMore => status == PagedStatus.ready && files.length < total;

  RoomFilesState copyWith({
    PagedStatus? status,
    List<RoomFile>? files,
    int? total,
    RoomFileType? type,
    String? name,
    bool? loadingMore,
    Failure? Function()? failure,
  }) => RoomFilesState(
    status: status ?? this.status,
    files: files ?? this.files,
    total: total ?? this.total,
    type: type ?? this.type,
    name: name ?? this.name,
    loadingMore: loadingMore ?? this.loadingMore,
    failure: failure != null ? failure() : this.failure,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomFilesState &&
      other.status == status &&
      listEquals(other.files, files) &&
      other.total == total &&
      other.type == type &&
      other.name == name &&
      other.loadingMore == loadingMore &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(
    status,
    Object.hashAll(files),
    total,
    type,
    name,
    loadingMore,
    failure,
  );

  @override
  String toString() =>
      'RoomFilesState($status, ${files.length}/$total, $type, "$name", $failure)';
}

/// Pliki pokoju stronami, z filtrem rodzaju (od razu) i nazwy (po [searchDelay]).
/// Odpowiedzi na nieaktualny filtr są odrzucane.
class RoomFilesCubit extends Cubit<RoomFilesState> {
  RoomFilesCubit({
    required this.rid,
    required this._operations,
    this.pageSize = 30,
    this.searchDelay = const Duration(milliseconds: 300),
  }) : super(const RoomFilesState());

  final String rid;
  final int pageSize;
  final Duration searchDelay;
  final RoomOperations _operations;
  int _generation = 0;
  Timer? _debounce;

  Future<FilePage> _fetch(int offset) => _operations.files(
    rid,
    type: state.type,
    name: state.name.trim().isEmpty ? null : state.name.trim(),
    offset: offset,
    count: pageSize,
  );

  Future<void> load() async {
    _debounce?.cancel();
    final generation = ++_generation;
    emit(
      state.copyWith(
        status: PagedStatus.loading,
        loadingMore: false,
        failure: () => null,
      ),
    );
    try {
      final page = await _fetch(0);
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: PagedStatus.ready,
          files: page.files,
          total: page.total,
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: PagedStatus.failed,
          files: const [],
          total: 0,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  Future<void> loadMore() async {
    // W trakcie opóźnienia filtra lista jest jeszcze dla starego filtra, a strona byłaby
    // już dla nowego.
    if (!state.hasMore || state.loadingMore || (_debounce?.isActive ?? false)) {
      return;
    }
    final generation = _generation;
    final offset = state.files.length;
    emit(state.copyWith(loadingMore: true, failure: () => null));
    try {
      final page = await _fetch(offset);
      if (isClosed || generation != _generation) return;
      final known = {for (final f in state.files) f.id};
      final added = [
        for (final f in page.files)
          if (!known.contains(f.id)) f,
      ];
      final files = [...state.files, ...added];
      emit(
        state.copyWith(
          loadingMore: false,
          files: files,
          // Strona bez nowych plików: dalej nie ma czego pobrać.
          total: added.isEmpty ? files.length : page.total,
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

  Future<void> setType(RoomFileType type) async {
    if (type == state.type) return;
    emit(state.copyWith(type: type, files: const [], total: 0));
    await load();
  }

  void setName(String name) {
    if (name == state.name) return;
    _generation++;
    emit(state.copyWith(name: name));
    _debounce?.cancel();
    _debounce = Timer(searchDelay, () => unawaited(load()));
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
