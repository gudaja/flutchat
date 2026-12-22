import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/rooms/search_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Stan wyszukiwania na serwerze.
enum DirectorySearchStatus {
  /// Puste zapytanie: brak wyników i brak wyszukiwania.
  idle,

  /// Czekamy na odpowiedź serwera (także w czasie opóźnienia przed zapytaniem). Lokalne
  /// trafienia i poprzednie wyniki z serwera są już widoczne.
  searching,
  ready,

  /// Serwer nie odpowiedział; powód w [DirectorySearchState.failure], ponowienie przez
  /// [DirectorySearchCubit.retry]. Lokalne trafienia zostają.
  failed,
}

/// Ustawienie serwera z limitem osób w rozmowie grupowej (z literówką jak w oryginale).
const directMessageMaxUsersSetting = 'DirectMesssage_maxUsers';

@immutable
final class DirectorySearchState {
  const DirectorySearchState({
    this.query = '',
    this.status = DirectorySearchStatus.idle,
    this.myRooms = const [],
    this.people = const [],
    this.channels = const [],
    this.failure,
    this.selected = const [],
    this.maxSelected = 7,
    this.opening = false,
    this.useRealName = false,
  });

  /// Zapytanie po przycięciu.
  final String query;
  final DirectorySearchStatus status;

  /// Pasujące pokoje z lokalnej listy (od razu, bez serwera), od ostatnio aktywnego.
  final List<RoomEntry> myRooms;

  /// Osoby z serwera: bez siebie i bez osób, których rozmowa jest już w [myRooms].
  final List<UserRef> people;

  /// Kanały z serwera, których nie ma na lokalnej liście.
  final List<Room> channels;
  final Failure? failure;

  /// Osoby wybrane do rozmowy grupowej, w kolejności wyboru.
  final List<UserRef> selected;

  /// Ile osób oprócz siebie można wybrać (`DirectMesssage_maxUsers` − 1).
  final int maxSelected;

  /// Trwa otwieranie rozmowy: ekran wyłącza przyciski.
  final bool opening;

  /// Ustawienie serwera `UI_Use_Real_Name`.
  final bool useRealName;

  bool get hasResults =>
      myRooms.isNotEmpty || people.isNotEmpty || channels.isNotEmpty;

  /// Wyszukiwanie zakończone bez żadnego trafienia.
  bool get noResults => status == DirectorySearchStatus.ready && !hasResults;

  bool get canSelectMore => selected.length < maxSelected;

  bool isSelected(String userId) => selected.any((user) => user.id == userId);

  String titleOf(RoomEntry entry) => entry.title(useRealName: useRealName);

  String nameOf(UserRef user) => user.displayName(useRealName: useRealName);

  @override
  bool operator ==(Object other) =>
      other is DirectorySearchState &&
      other.query == query &&
      other.status == status &&
      listEquals(other.myRooms, myRooms) &&
      listEquals(other.people, people) &&
      listEquals(other.channels, channels) &&
      other.failure == failure &&
      listEquals(other.selected, selected) &&
      other.maxSelected == maxSelected &&
      other.opening == opening &&
      other.useRealName == useRealName;

  @override
  int get hashCode => Object.hash(
    query,
    status,
    Object.hashAll(myRooms),
    Object.hashAll(people),
    Object.hashAll(channels),
    failure,
    Object.hashAll(selected),
    maxSelected,
    opening,
    useRealName,
  );

  @override
  String toString() =>
      'DirectorySearchState("$query", $status, pokoje: ${myRooms.length}, '
      'osoby: ${people.length}, kanały: ${channels.length}, $failure, '
      'wybrane: ${selected.length}/$maxSelected, otwieranie: $opening)';
}

/// Wynik otwierania rozmowy bezpośredniej.
@immutable
sealed class OpenDirectResult {
  const OpenDirectResult();
}

/// Rozmowa gotowa (nowa albo istniejąca): ekran przechodzi do [rid].
final class OpenDirectDone extends OpenDirectResult {
  const OpenDirectDone(this.rid);

  final String rid;

  @override
  bool operator ==(Object other) => other is OpenDirectDone && other.rid == rid;

  @override
  int get hashCode => rid.hashCode;

  @override
  String toString() => 'OpenDirectDone($rid)';
}

final class OpenDirectFailed extends OpenDirectResult {
  const OpenDirectFailed(this.failure);

  final Failure failure;

  @override
  bool operator ==(Object other) =>
      other is OpenDirectFailed && other.failure == failure;

  @override
  int get hashCode => failure.hashCode;

  @override
  String toString() => 'OpenDirectFailed($failure)';
}

/// Nic nie zrobiono: otwieranie już trwa (podwójne naciśnięcie) albo nikogo nie wybrano.
final class OpenDirectIgnored extends OpenDirectResult {
  const OpenDirectIgnored();

  @override
  bool operator ==(Object other) => other is OpenDirectIgnored;

  @override
  int get hashCode => (OpenDirectIgnored).hashCode;

  @override
  String toString() => 'OpenDirectIgnored()';
}

/// Szukanie osób i pokoi (SRCH-02) oraz zakładanie rozmów bezpośrednich i grupowych
/// (RL-09).
///
/// Lokalne pokoje pasujące do zapytania są w stanie od razu; `spotlight` serwera idzie
/// po [debounce] od ostatniej zmiany zapytania, a odpowiedzi na wcześniejsze zapytania
/// są odrzucane. Przedrostek `@` zawęża wyniki do osób, `#` do pokoi, jak na serwerze.
/// Przy [peopleOnly] (wybór osób do rozmowy grupowej) są tylko osoby, także te, z
/// którymi rozmowa już istnieje.
class DirectorySearchCubit extends Cubit<DirectorySearchState> {
  DirectorySearchCubit({
    required this._account,
    required this._rest,
    required this._me,
    this._clock = const SystemRoomClock(),
    this.debounce = const Duration(milliseconds: 300),
    this.peopleOnly = false,
  }) : super(const DirectorySearchState()) {
    _rooms = _account.rooms.watchRooms().listen(
      (rooms) {
        _localRooms = rooms;
        _publish();
      },
      // Bez listy pokoi zostają wyniki z serwera.
      onError: (Object error) =>
          debugPrint('Szukanie: lista pokoi: ${error.runtimeType}'),
    );
    _settings = _account.watchSettings().listen((settings) {
      _useRealName = settings.useRealName;
      _maxUsers = settings.integer(directMessageMaxUsersSetting, orElse: 8);
      _publish();
    }, onError: (Object error) {});
  }

  final AccountRepository _account;
  final RcRestApi _rest;
  final Me _me;
  final RoomClock _clock;

  /// Opóźnienie zapytania do serwera po ostatniej zmianie tekstu.
  final Duration debounce;
  final bool peopleOnly;

  StreamSubscription<List<RoomEntry>>? _rooms;
  StreamSubscription<ServerSettings>? _settings;
  Timer? _timer;

  List<RoomEntry> _localRooms = const [];
  ({List<UserRef> users, List<Room> rooms})? _remote;
  String _query = '';
  var _status = DirectorySearchStatus.idle;
  Failure? _failure;
  List<UserRef> _selected = const [];
  var _maxUsers = 8;
  var _useRealName = false;
  var _opening = false;
  bool _closing = false;

  /// Numer bieżącego zapytania; odpowiedź z innym numerem jest spóźniona.
  var _generation = 0;

  /// Nowy tekst wyszukiwania (przy każdej zmianie pola).
  void search(String text) {
    final query = text.trim();
    if (query == _query) return;
    _query = query;
    _generation++;
    _timer?.cancel();
    _failure = null;
    if (query.isEmpty) {
      _remote = null;
      _status = DirectorySearchStatus.idle;
    } else {
      _status = DirectorySearchStatus.searching;
      final generation = _generation;
      _timer = _clock.timer(
        debounce,
        () => unawaited(_fetch(generation, query)),
      );
    }
    _publish();
  }

  /// Ponowienie po błędzie, od razu, bez opóźnienia.
  Future<void> retry() async {
    if (_status != DirectorySearchStatus.failed || _query.isEmpty) return;
    final generation = ++_generation;
    _timer?.cancel();
    _status = DirectorySearchStatus.searching;
    _failure = null;
    _publish();
    await _fetch(generation, _query);
  }

  Future<void> _fetch(int generation, String query) async {
    try {
      final result = await _rest.spotlight(_serverQuery(query));
      if (_closing || generation != _generation) return;
      _remote = result;
      _status = DirectorySearchStatus.ready;
    } on RcException catch (error) {
      if (_closing || generation != _generation) return;
      _status = DirectorySearchStatus.failed;
      _failure = Failure.fromRc(error);
    }
    _publish();
  }

  String _serverQuery(String query) {
    if (!peopleOnly) return query;
    return '@${query.replaceFirst(RegExp('^[@#]+'), '')}';
  }

  /// Dodaje osobę do rozmowy grupowej. Fałsz, gdy to ja, gdy osoba nie ma loginu albo
  /// gdy osiągnięto limit ([DirectorySearchState.canSelectMore]).
  bool select(UserRef user) {
    if (_isMe(user) || (user.username ?? '').isEmpty) return false;
    if (_selected.any((u) => u.id == user.id)) return true;
    if (_selected.length >= state.maxSelected) return false;
    _selected = [..._selected, user];
    _publish();
    return true;
  }

  void deselect(String userId) {
    final rest = [
      for (final user in _selected)
        if (user.id != userId) user,
    ];
    if (rest.length == _selected.length) return;
    _selected = rest;
    _publish();
  }

  /// Zaznacza albo odznacza; wynik jak w [select] (po odznaczeniu prawda).
  bool toggle(UserRef user) {
    if (state.isSelected(user.id)) {
      deselect(user.id);
      return true;
    }
    return select(user);
  }

  /// Otwiera rozmowę z wybranymi osobami: z jedną bezpośrednią, z kilkoma grupową.
  Future<OpenDirectResult> openSelected() =>
      _open([for (final user in _selected) user.username!]);

  /// Otwiera rozmowę jeden na jeden z [user] (np. po dotknięciu osoby na liście).
  Future<OpenDirectResult> openWith(UserRef user) {
    final username = user.username ?? '';
    if (username.isEmpty) return Future.value(const OpenDirectIgnored());
    return _open([username]);
  }

  Future<OpenDirectResult> _open(List<String> usernames) async {
    // Sprawdzane i ustawiane przed pierwszym `await`, więc drugie naciśnięcie w tym
    // czasie nie tworzy drugiej rozmowy.
    if (_opening || _closing || usernames.isEmpty) {
      return const OpenDirectIgnored();
    }
    _opening = true;
    _publish();
    try {
      return OpenDirectDone(await _account.rooms.openDirectMessage(usernames));
    } on RcException catch (error) {
      return OpenDirectFailed(Failure.fromRc(error));
    } finally {
      _opening = false;
      _publish();
    }
  }

  bool _isMe(UserRef user) =>
      user.id == _me.id ||
      (user.username != null && user.username == _me.username);

  void _publish() {
    if (isClosed) return;
    final myRooms = _matchingRooms();
    emit(
      DirectorySearchState(
        query: _query,
        status: _status,
        myRooms: myRooms,
        people: _people(myRooms),
        channels: _channels(),
        failure: _failure,
        selected: _selected,
        maxSelected: math.max(1, _maxUsers - 1),
        opening: _opening,
        useRealName: _useRealName,
      ),
    );
  }

  List<RoomEntry> _matchingRooms() {
    if (peopleOnly || _query.isEmpty) return const [];
    final bool Function(RoomEntry) kind = switch (_query[0]) {
      '@' => (entry) => entry.type == RoomType.direct,
      '#' => (entry) => entry.type != RoomType.direct,
      _ => (entry) => true,
    };
    final key = searchKey(_query.replaceFirst(RegExp('^[@#]'), '').trim());
    bool matches(String? text) =>
        text != null && text.isNotEmpty && searchKey(text).contains(key);
    return [
      for (final entry in _localRooms)
        if (kind(entry) &&
            (matches(entry.title(useRealName: _useRealName)) ||
                matches(entry.subscription.name) ||
                matches(entry.subscription.friendlyName)))
          entry,
    ];
  }

  List<UserRef> _people(List<RoomEntry> myRooms) {
    final users = _remote?.users ?? const [];
    // Osoba, z którą rozmowa jest już wśród moich pokoi, nie pojawia się drugi raz.
    final shown = peopleOnly
        ? const <String>{}
        : {
            for (final entry in myRooms)
              if (entry.type == RoomType.direct) entry.subscription.name,
          };
    final seen = <String>{};
    return [
      for (final user in users)
        if (!_isMe(user) &&
            (user.username ?? '').isNotEmpty &&
            !shown.contains(user.username) &&
            seen.add(user.id))
          user,
    ];
  }

  List<Room> _channels() {
    if (peopleOnly) return const [];
    final local = {for (final entry in _localRooms) entry.rid};
    final seen = <String>{};
    return [
      for (final room in _remote?.rooms ?? const <Room>[])
        if (room.type != RoomType.direct &&
            !local.contains(room.id) &&
            seen.add(room.id))
          room,
    ];
  }

  @override
  Future<void> close() async {
    _closing = true;
    _timer?.cancel();
    await _rooms?.cancel();
    await _settings?.cancel();
    return super.close();
  }
}
