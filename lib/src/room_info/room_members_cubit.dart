import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Stan listy pobieranej stronami.
enum PagedStatus {
  /// Nic jeszcze nie pobrano.
  idle,

  /// Pierwsza strona (także po zmianie filtra; poprzednie wyniki znikają).
  loading,
  ready,

  /// Pierwsza strona się nie udała; [RoomMembersState.failure] mówi dlaczego.
  failed,
}

@immutable
final class RoomMembersState {
  const RoomMembersState({
    this.status = PagedStatus.idle,
    this.members = const [],
    this.total = 0,
    this.filter = '',
    this.statusFilter = MemberStatusFilter.all,
    this.loadingMore = false,
    this.failure,
    this.busy = const {},
    this.actionFailure,
  });

  final PagedStatus status;

  /// Właściciele pierwsi, potem reszta (kolejność serwera).
  final List<RoomMember> members;

  /// Liczba wszystkich pasujących na serwerze.
  final int total;

  /// Tekst filtra (login albo nazwisko), jak wpisany.
  final String filter;
  final MemberStatusFilter statusFilter;
  final bool loadingMore;

  /// Błąd pierwszej albo kolejnej strony.
  final Failure? failure;

  /// Id członków, na których trwa operacja (rola, usunięcie).
  final Set<String> busy;

  /// Błąd ostatniej operacji na członku.
  final Failure? actionFailure;

  bool get hasMore => status == PagedStatus.ready && members.length < total;

  RoomMembersState copyWith({
    PagedStatus? status,
    List<RoomMember>? members,
    int? total,
    String? filter,
    MemberStatusFilter? statusFilter,
    bool? loadingMore,
    Failure? Function()? failure,
    Set<String>? busy,
    Failure? Function()? actionFailure,
  }) => RoomMembersState(
    status: status ?? this.status,
    members: members ?? this.members,
    total: total ?? this.total,
    filter: filter ?? this.filter,
    statusFilter: statusFilter ?? this.statusFilter,
    loadingMore: loadingMore ?? this.loadingMore,
    failure: failure != null ? failure() : this.failure,
    busy: busy ?? this.busy,
    actionFailure: actionFailure != null ? actionFailure() : this.actionFailure,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomMembersState &&
      other.status == status &&
      listEquals(other.members, members) &&
      other.total == total &&
      other.filter == filter &&
      other.statusFilter == statusFilter &&
      other.loadingMore == loadingMore &&
      other.failure == failure &&
      setEquals(other.busy, busy) &&
      other.actionFailure == actionFailure;

  @override
  int get hashCode => Object.hash(
    status,
    Object.hashAll(members),
    total,
    filter,
    statusFilter,
    loadingMore,
    failure,
    Object.hashAllUnordered(busy),
    actionFailure,
  );

  @override
  String toString() =>
      'RoomMembersState($status, ${members.length}/$total, "$filter", '
      '$statusFilter, więcej: $loadingMore, $failure)';
}

/// Członkowie pokoju stronami, z filtrem tekstu (po [searchDelay]) i obecności.
///
/// Każda zmiana filtra zaczyna od pierwszej strony; odpowiedzi na nieaktualny filtr (także
/// spóźnione kolejne strony) są odrzucane. Kolejna strona pomija już pokazanych (lista mogła
/// się przesunąć). Role i usunięcie zmieniają listę po zgodzie serwera; dodanie członków
/// pobiera listę od nowa.
class RoomMembersCubit extends Cubit<RoomMembersState> {
  RoomMembersCubit({
    required this.rid,
    required this._operations,
    this.pageSize = 50,
    this.searchDelay = const Duration(milliseconds: 300),
  }) : super(const RoomMembersState());

  final String rid;
  final int pageSize;
  final Duration searchDelay;
  final RoomOperations _operations;
  int _generation = 0;
  Timer? _debounce;

  Future<MemberPage> _fetch(int offset) => _operations.members(
    rid,
    filter: state.filter.trim(),
    status: state.statusFilter,
    offset: offset,
    count: pageSize,
  );

  /// Pierwsza strona od nowa.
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
          members: page.members,
          total: page.total,
        ),
      );
    } on RcException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: PagedStatus.failed,
          members: const [],
          total: 0,
          failure: () => Failure.fromRc(error),
        ),
      );
    }
  }

  /// Kolejna strona; nic nie robi, gdy trwa, stron już nie ma albo czeka nowy filtr.
  Future<void> loadMore() async {
    // W trakcie opóźnienia filtra lista jest jeszcze dla starego filtra, a strona byłaby
    // już dla nowego.
    if (!state.hasMore || state.loadingMore || (_debounce?.isActive ?? false)) {
      return;
    }
    final generation = _generation;
    final offset = state.members.length;
    emit(state.copyWith(loadingMore: true, failure: () => null));
    try {
      final page = await _fetch(offset);
      if (isClosed || generation != _generation) return;
      final known = {for (final m in state.members) m.id};
      final added = [
        for (final m in page.members)
          if (!known.contains(m.id)) m,
      ];
      final members = [...state.members, ...added];
      emit(
        state.copyWith(
          loadingMore: false,
          members: members,
          // Strona bez nowych osób: lista się przesunęła albo skurczyła i dalej nie ma
          // czego pobrać (offset by stał w miejscu).
          total: added.isEmpty ? members.length : page.total,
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

  /// Filtr tekstu; pobiera po [searchDelay] od ostatniej zmiany.
  void setFilter(String text) {
    if (text == state.filter) return;
    _generation++;
    emit(state.copyWith(filter: text));
    _debounce?.cancel();
    _debounce = Timer(searchDelay, () => unawaited(load()));
  }

  /// Filtr obecności; pobiera od razu.
  Future<void> setStatusFilter(MemberStatusFilter filter) async {
    if (filter == state.statusFilter) return;
    emit(state.copyWith(statusFilter: filter, members: const [], total: 0));
    await load();
  }

  Future<bool> _onMember(
    String userId,
    Future<void> Function() action,
    RoomMembersState Function(RoomMembersState) onSuccess,
  ) async {
    emit(
      state.copyWith(busy: {...state.busy, userId}, actionFailure: () => null),
    );
    try {
      await action();
      if (!isClosed) {
        emit(onSuccess(state).copyWith(busy: {...state.busy}..remove(userId)));
      }
      return true;
    } on RcException catch (error) {
      if (!isClosed) {
        emit(
          state.copyWith(
            busy: {...state.busy}..remove(userId),
            actionFailure: () => Failure.fromRc(error),
          ),
        );
      }
      return false;
    }
  }

  /// Nadaje albo zabiera [role] członkowi [member].
  Future<bool> setRole(
    RoomMember member,
    RoomRole role, {
    required bool granted,
  }) => _onMember(
    member.id,
    () => _operations.setRole(rid, member.id, role, granted: granted),
    (state) => state.copyWith(
      members: [
        for (final m in state.members)
          if (m.id == member.id)
            m.copyWith(
              roles: [
                for (final r in m.roles)
                  if (r != role.id) r,
                if (granted) role.id,
              ],
            )
          else
            m,
      ],
    ),
  );

  /// Usuwa członka z pokoju.
  Future<bool> remove(RoomMember member) =>
      _onMember(member.id, () => _operations.kick(rid, member.id), (state) {
        final members = [
          for (final m in state.members)
            if (m.id != member.id) m,
        ];
        return state.copyWith(
          members: members,
          total: members.length < state.members.length
              ? state.total - 1
              : state.total,
        );
      });

  /// Dodaje użytkowników, potem pobiera listę od nowa (także po błędzie: część mogła już
  /// zostać dodana).
  Future<bool> invite(List<String> userIds) async {
    if (userIds.isEmpty) return true;
    emit(state.copyWith(actionFailure: () => null));
    Failure? failure;
    try {
      await _operations.invite(rid, userIds);
    } on RcException catch (error) {
      failure = Failure.fromRc(error);
    }
    if (isClosed) return failure == null;
    await load();
    if (failure != null && !isClosed) {
      emit(state.copyWith(actionFailure: () => failure));
    }
    return failure == null;
  }

  void clearActionFailure() {
    if (state.actionFailure != null) {
      emit(state.copyWith(actionFailure: () => null));
    }
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
