import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Rodzaj listy wiadomości pokoju.
enum MessageListKind {
  /// `chat.getPinnedMessages`.
  pinned,

  /// `chat.getStarredMessages`.
  starred,

  /// `chat.getMentionedMessages`.
  mentions,

  /// `chat.search` (wymaga tekstu, serwer nie podaje łącznej liczby).
  search,

  /// `chat.getThreadsList` (wiadomości początkowe wątków, z filtrem).
  threads,
}

enum MessageListStatus {
  /// Nic jeszcze nie pobrano (albo wyszukiwanie bez tekstu).
  idle,
  loading,
  ready,
  failed,
}

@immutable
final class MessageListState {
  const MessageListState({
    this.status = MessageListStatus.idle,
    this.messages = const [],
    this.hasMore = false,
    this.loadingMore = false,
    this.failure,
    this.total,
    this.text = '',
    this.filter = ThreadFilter.all,
  });

  final MessageListStatus status;

  /// W kolejności serwera: przypięte od najstarszej, pozostałe listy od najnowszej.
  final List<Message> messages;
  final bool hasMore;

  /// Trwa pobieranie kolejnej strony.
  final bool loadingMore;

  /// Błąd pierwszej albo kolejnej strony.
  final Failure? failure;

  /// Łączna liczba z serwera; null, gdy jej nie podaje (wyszukiwanie).
  final int? total;

  /// Szukany tekst (wyszukiwanie i lista wątków).
  final String text;

  /// Filtr listy wątków.
  final ThreadFilter filter;

  MessageListState copyWith({
    MessageListStatus? status,
    List<Message>? messages,
    bool? hasMore,
    bool? loadingMore,
    Failure? Function()? failure,
    int? Function()? total,
    String? text,
    ThreadFilter? filter,
  }) => MessageListState(
    status: status ?? this.status,
    messages: messages ?? this.messages,
    hasMore: hasMore ?? this.hasMore,
    loadingMore: loadingMore ?? this.loadingMore,
    failure: failure != null ? failure() : this.failure,
    total: total != null ? total() : this.total,
    text: text ?? this.text,
    filter: filter ?? this.filter,
  );

  @override
  bool operator ==(Object other) =>
      other is MessageListState &&
      other.status == status &&
      listEquals(other.messages, messages) &&
      other.hasMore == hasMore &&
      other.loadingMore == loadingMore &&
      other.failure == failure &&
      other.total == total &&
      other.text == text &&
      other.filter == filter;

  @override
  int get hashCode => Object.hash(
    status,
    Object.hashAll(messages),
    hasMore,
    loadingMore,
    failure,
    total,
    text,
    filter,
  );

  @override
  String toString() =>
      'MessageListState($status, ${messages.length}/$total, więcej: $hasMore, '
      '"$text", $filter)';
}

/// Lista wiadomości pokoju pobierana stronami z REST: przypięte, z gwiazdką, wzmianki,
/// wyszukiwanie ([search]) i wątki ([setFilter], [search]).
///
/// Strony liczone przesunięciem; kolejna strona pomija wiadomości już pokazane (lista mogła
/// się przesunąć). Odpowiedź na nieaktualne zapytanie (zmieniony tekst albo filtr) jest
/// odrzucana. [refresh] pobiera od nowa, np. po przypięciu albo zdarzeniu z pokoju.
class MessageListCubit extends Cubit<MessageListState> {
  MessageListCubit({
    required this._rest,
    required this.rid,
    required this.kind,
    this.pageSize = 25,
    this.searchDelay = const Duration(milliseconds: 300),
  }) : super(const MessageListState());

  final String rid;
  final MessageListKind kind;
  final int pageSize;

  /// Opóźnienie wyszukiwania po ostatniej zmianie tekstu.
  final Duration searchDelay;

  final RcRestApi _rest;
  int _generation = 0;
  Timer? _debounce;

  /// Przesunięcie kolejnej strony na serwerze: suma długości pobranych stron minus usunięte
  /// z listy. Nie długość listy, bo powtórki (lista przesunęła się między żądaniami) są
  /// pomijane, a strona samych powtórek zatrzymałaby stronicowanie.
  int _offset = 0;

  Future<MessagePage> _fetch(int offset) => switch (kind) {
    MessageListKind.pinned => _rest.pinnedMessages(
      rid,
      count: pageSize,
      offset: offset,
    ),
    MessageListKind.starred => _rest.starredMessages(
      rid,
      count: pageSize,
      offset: offset,
    ),
    MessageListKind.mentions => _rest.mentionedMessages(
      rid,
      count: pageSize,
      offset: offset,
    ),
    MessageListKind.search => _rest.searchMessages(
      rid,
      state.text,
      count: pageSize,
      offset: offset,
    ),
    MessageListKind.threads => _rest.threads(
      rid,
      filter: state.filter,
      text: state.text.isEmpty ? null : state.text,
      count: pageSize,
      offset: offset,
    ),
  };

  bool get _needsText => kind == MessageListKind.search;

  /// Pierwsza strona (od nowa).
  Future<void> refresh() async {
    _debounce?.cancel();
    final generation = ++_generation;
    if (_needsText && state.text.trim().isEmpty) {
      emit(MessageListState(text: state.text, filter: state.filter));
      return;
    }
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
      _offset = page.messages.length;
      emit(
        state.copyWith(
          status: MessageListStatus.ready,
          messages: page.messages,
          total: () => page.total,
          hasMore: _hasMore(page, 0),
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

  bool _hasMore(MessagePage page, int offset) {
    final total = page.total;
    if (total != null) return offset + page.messages.length < total;
    return page.messages.length >= pageSize;
  }

  /// Kolejna strona; nic nie robi, gdy trwa albo stron już nie ma, ani gdy nowy tekst czeka
  /// na [searchDelay] (lista jest jeszcze ze starego zapytania).
  Future<void> loadMore() async {
    if (state.status != MessageListStatus.ready ||
        !state.hasMore ||
        state.loadingMore ||
        (_debounce?.isActive ?? false)) {
      return;
    }
    final generation = _generation;
    final offset = _offset;
    emit(state.copyWith(loadingMore: true, failure: () => null));
    try {
      final page = await _fetch(offset);
      if (isClosed || generation != _generation) return;
      _offset = offset + page.messages.length;
      final known = {for (final m in state.messages) m.id};
      emit(
        state.copyWith(
          loadingMore: false,
          messages: [
            ...state.messages,
            for (final m in page.messages)
              if (!known.contains(m.id)) m,
          ],
          total: () => page.total ?? state.total,
          hasMore: page.messages.isNotEmpty && _hasMore(page, offset),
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

  /// Szukany tekst (wyszukiwanie, lista wątków). Pobiera po [searchDelay] od ostatniej zmiany.
  void search(String text) {
    if (text == state.text) return;
    emit(state.copyWith(text: text));
    _debounce?.cancel();
    _generation++;
    _debounce = Timer(searchDelay, () => unawaited(refresh()));
  }

  /// Filtr listy wątków: wszystkie, obserwowane, nieprzeczytane. Pobiera od razu.
  Future<void> setFilter(ThreadFilter filter) async {
    if (filter == state.filter) return;
    emit(state.copyWith(filter: filter, messages: const []));
    await refresh();
  }

  /// Podmienia wiadomość na liście (np. po zdarzeniu albo operacji); [remove], gdy wypadła
  /// z listy (odpięta, bez gwiazdki).
  void replace(Message message, {bool remove = false}) {
    final index = state.messages.indexWhere((m) => m.id == message.id);
    if (index < 0) return;
    final messages = [...state.messages];
    if (remove) {
      messages.removeAt(index);
      if (_offset > 0) _offset--;
    } else {
      messages[index] = message;
    }
    emit(
      state.copyWith(
        messages: messages,
        total: () =>
            remove && state.total != null ? state.total! - 1 : state.total,
      ),
    );
  }

  /// Wiadomości pokoju z ostatniego [sync].
  Map<String, Message> _seen = const {};

  /// Uzgadnia listę ze zmianami wiadomości pokoju (oś, inne okno): zmienioną podmienia,
  /// a przypiętą lub z gwiazdką usuwa, gdy z listy wypadła. Nowa przypięta lub z gwiazdką
  /// pobiera listę od nowa. Liczą się tylko wiadomości zmienione od poprzedniego wywołania,
  /// bo starsze przypięte mogą być na dalszych stronach.
  void sync(Iterable<Message> messages, {required String myId}) {
    final seen = _seen;
    _seen = {for (final message in messages) message.id: message};
    if (seen.isEmpty || state.status != MessageListStatus.ready) return;
    bool? belongs(Message message) => switch (kind) {
      MessageListKind.pinned => message.pinned,
      MessageListKind.starred => message.starred.any((u) => u.id == myId),
      _ => null,
    };
    var missing = false;
    for (final message in _seen.values) {
      final before = seen[message.id];
      if (before == null || before == message) continue;
      if (state.messages.any((m) => m.id == message.id)) {
        replace(message, remove: belongs(message) == false);
      } else if (belongs(message) ?? false) {
        missing = true;
      }
    }
    if (missing) unawaited(refresh());
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}

/// Dane kafelka wiadomości `discussion-created` (`drid`, `dcount`, `dlm`; nazwa w `msg`).
@immutable
final class DiscussionTileData {
  const DiscussionTileData({
    required this.discussionRid,
    required this.name,
    required this.messageCount,
    this.lastMessageAt,
  });

  /// Null, gdy wiadomość nie jest kafelkiem dyskusji albo nie ma `drid`.
  static DiscussionTileData? of(Message message) {
    final rid = message.discussionId;
    if (message.systemType != 'discussion-created' || rid == null) return null;
    return DiscussionTileData(
      discussionRid: rid,
      name: message.text,
      messageCount: message.discussionCount,
      lastMessageAt: message.discussionLastMessageAt,
    );
  }

  final String discussionRid;

  /// Nazwa dyskusji (`msg` wiadomości systemowej).
  final String name;
  final int messageCount;
  final DateTime? lastMessageAt;

  @override
  bool operator ==(Object other) =>
      other is DiscussionTileData &&
      other.discussionRid == discussionRid &&
      other.name == name &&
      other.messageCount == messageCount &&
      other.lastMessageAt == lastMessageAt;

  @override
  int get hashCode =>
      Object.hash(discussionRid, name, messageCount, lastMessageAt);
}
