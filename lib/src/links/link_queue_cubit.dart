import 'dart:async';

import 'package:flutchat/src/links/deep_link.dart';
import 'package:flutchat/src/links/link_source.dart';
import 'package:flutchat/src/links/server_address.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Co dalej z linkiem w kolejce.
enum LinkStep {
  /// Obcy serwer: zapytać, czy go dodać (pokazać [DeepLink.server]). Bez zgody do serwera nic
  /// nie jest wysyłane.
  confirmServer,

  /// Logowanie tokenem z linku: zawsze pytać (adres serwera, czy jest znany). Dotyczy tylko
  /// [AuthDeepLink].
  confirmLogin,

  /// Trzeba być zalogowanym na [DeepLink.target]; link czeka do [LinkQueueCubit.sessionsChanged].
  waitingForLogin,

  /// Do wykonania przez ekran; potem [LinkQueueCubit.complete].
  ready,
}

/// Link w kolejce.
@immutable
final class LinkRequest {
  const LinkRequest(this.id, this.link, this.step);

  /// Numer nadany przez kolejkę, do [LinkQueueCubit.confirm] i pokrewnych.
  final int id;
  final DeepLink link;
  final LinkStep step;

  LinkRequest withStep(LinkStep next) => LinkRequest(id, link, next);

  @override
  bool operator ==(Object other) =>
      other is LinkRequest &&
      other.id == id &&
      other.link == link &&
      other.step == step;

  @override
  int get hashCode => Object.hash(id, link, step);

  /// [DeepLink.toString] nie zawiera tokenów.
  @override
  String toString() => 'LinkRequest($id, $link, ${step.name})';
}

@immutable
final class LinkQueueState {
  const LinkQueueState({this.requests = const [], this.invalid = 0});

  /// W kolejności nadejścia.
  final List<LinkRequest> requests;

  /// Ile linków odrzucono jako nieznane albo podejrzane (licznik rośnie; ekran może pokazać
  /// krótki komunikat przy zmianie).
  final int invalid;

  /// Pierwszy link wymagający decyzji użytkownika ([LinkStep.confirmServer] albo
  /// [LinkStep.confirmLogin]). Pytamy po jednym, w kolejności nadejścia.
  LinkRequest? get prompt {
    for (final request in requests) {
      if (request.step == LinkStep.confirmServer ||
          request.step == LinkStep.confirmLogin) {
        return request;
      }
    }
    return null;
  }

  /// Pierwszy link gotowy do wykonania.
  LinkRequest? get ready {
    for (final request in requests) {
      if (request.step == LinkStep.ready) return request;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is LinkQueueState &&
      listEquals(other.requests, requests) &&
      other.invalid == invalid;

  @override
  int get hashCode => Object.hash(Object.hashAll(requests), invalid);

  @override
  String toString() => 'LinkQueueState($requests, invalid: $invalid)';
}

/// Kolejka linków systemowych (SYS-04): rozpoznanie, zgody i czekanie na zalogowanie.
///
/// * Obcy serwer zawsze wymaga zgody ([LinkStep.confirmServer]).
/// * `auth` z tokenem: zawsze potwierdzenie ([LinkStep.confirmLogin]), jedno pytanie także dla
///   obcego serwera (jak w oficjalnym kliencie mobilnym). Po zgodzie link jest
///   [LinkStep.ready]: ekran loguje przez `ExternalLoginCubit.loginWithLink`.
/// * `room` i `conference` czekają, aż użytkownik będzie zalogowany na serwerze z linku
///   ([sessionChanged]); `invite` nie wymaga logowania (obsługuje go ekran zaproszenia).
/// * Zimny start: link przychodzi przed przywróceniem sesji i czeka w kolejce. Lista znanych
///   serwerów bywa wtedy jeszcze pusta (odczyt z magazynu jest asynchroniczny), więc
///   [sessionChanged] i [serversChanged] rozpoznają czekające linki od nowa.
///
/// Kolejka ma limit [maxRequests]; powtórzony identyczny link nie jest dodawany drugi raz.
/// Tokeny nie trafiają do logów: [toString] linków i stanu ich nie zawiera.
class LinkQueueCubit extends Cubit<LinkQueueState> {
  LinkQueueCubit({required this._knownServers, Uri? loggedInServer})
    : _loggedIn = [?loggedInServer],
      super(const LinkQueueState());

  /// Najwięcej linków naraz; nadmiar (np. zalew linków z cudzej strony) jest odrzucany.
  static const maxRequests = 10;

  final Iterable<KnownServer> Function() _knownServers;

  /// Serwery otwartych kont (KS-06: może ich być kilka).
  List<Uri> _loggedIn;
  int _nextId = 1;
  StreamSubscription<Uri>? _subscription;

  /// Tekst linków w kolejce (po [LinkRequest.id]) do ponownego rozpoznania po zmianie listy
  /// serwerów. Tylko w pamięci, nie w stanie (może zawierać token).
  final _raw = <int, String>{};

  /// Słucha [source]; poprzednie źródło przestaje być słuchane.
  void attach(LinkSource source) {
    unawaited(_subscription?.cancel());
    _subscription = source.links.listen((uri) => open(uri.toString()));
  }

  /// Przyjmuje link (z systemu albo wklejony). Zwraca rozpoznany link albo null.
  DeepLink? open(String raw) {
    if (isClosed) return null;
    final link = parseDeepLink(raw, knownServers: _knownServers());
    if (link == null) {
      emit(
        LinkQueueState(requests: state.requests, invalid: state.invalid + 1),
      );
      return null;
    }
    if (state.requests.any((r) => r.link == link)) return link;
    if (state.requests.length >= maxRequests) {
      emit(
        LinkQueueState(requests: state.requests, invalid: state.invalid + 1),
      );
      return null;
    }
    final request = LinkRequest(_nextId++, link, _firstStep(link));
    _raw[request.id] = raw;
    _emitRequests([...state.requests, request]);
    return link;
  }

  /// Lista znanych serwerów się zmieniła (wczytanie przy starcie, dodanie, usunięcie): linki
  /// w kolejce są rozpoznawane od nowa. Link do serwera, który okazał się znany, nie pyta już
  /// o dodanie, a jego celem jest zapisany adres (link z `secure=no` nie obniża https).
  /// Zgody już udzielone zostają. [sessionChanged] robi to samo.
  void serversChanged() {
    if (isClosed) return;
    final known = _knownServers();
    _emitRequests([
      for (final request in state.requests) _reresolve(request, known),
    ]);
  }

  LinkRequest _reresolve(LinkRequest request, Iterable<KnownServer> known) {
    final raw = _raw[request.id];
    final link = raw == null ? null : parseDeepLink(raw, knownServers: known);
    if (link == null || link == request.link) return request;
    final LinkStep step;
    if (link is AuthDeepLink) {
      step = request.step == LinkStep.ready
          ? LinkStep.ready
          : LinkStep.confirmLogin;
    } else if (request.step == LinkStep.confirmServer && !link.isKnownServer) {
      step = LinkStep.confirmServer;
    } else {
      step = _afterServer(link);
    }
    return LinkRequest(request.id, link, step);
  }

  /// Użytkownik się zgodził (dodać serwer albo zalogować tokenem z linku).
  void confirm(int id) {
    _update(id, (request) {
      switch (request.step) {
        case LinkStep.confirmServer:
          return request.withStep(_afterServer(request.link));
        case LinkStep.confirmLogin:
          return request.withStep(LinkStep.ready);
        case LinkStep.waitingForLogin || LinkStep.ready:
          return request;
      }
    });
  }

  /// Użytkownik odmówił: link znika z kolejki.
  void reject(int id) => _remove(id);

  /// Ekran wykonał link (albo zrezygnował): znika z kolejki.
  void complete(int id) => _remove(id);

  /// Zalogowany serwer ([Uri] konta albo null po wylogowaniu); przy jednym koncie to samo co
  /// [sessionsChanged].
  void sessionChanged(Uri? server) => sessionsChanged([?server]);

  /// Serwery otwartych kont (KS-06). Linki czekające na któryś z nich stają się gotowe;
  /// gotowe linki do serwera bez konta wracają do czekania.
  void sessionsChanged(Iterable<Uri> servers) {
    _loggedIn = servers.toList();
    if (isClosed) return;
    serversChanged();
    _emitRequests([
      for (final request in state.requests)
        switch (request.step) {
          LinkStep.waitingForLogin ||
          LinkStep.ready when _needsSession(request.link) => request.withStep(
            _isLoggedIn(request.link)
                ? LinkStep.ready
                : LinkStep.waitingForLogin,
          ),
          _ => request,
        },
    ]);
  }

  LinkStep _firstStep(DeepLink link) {
    if (link is AuthDeepLink) return LinkStep.confirmLogin;
    if (!link.isKnownServer) return LinkStep.confirmServer;
    return _afterServer(link);
  }

  LinkStep _afterServer(DeepLink link) {
    if (link is AuthDeepLink) return LinkStep.confirmLogin;
    if (_needsSession(link) && !_isLoggedIn(link)) {
      return LinkStep.waitingForLogin;
    }
    return LinkStep.ready;
  }

  bool _needsSession(DeepLink link) =>
      link is RoomDeepLink || link is ConferenceDeepLink;

  bool _isLoggedIn(DeepLink link) {
    if (_loggedIn.isEmpty) return false;
    // Link z adresem `Site_Url` innym niż adres konta.
    final known = findKnownServer(link.target, _knownServers());
    return _loggedIn.any(
      (server) =>
          sameServer(server, link.target) ||
          (known != null && sameServer(known.baseUrl, server)),
    );
  }

  void _update(int id, LinkRequest Function(LinkRequest) change) {
    if (isClosed) return;
    _emitRequests([
      for (final request in state.requests)
        if (request.id == id) change(request) else request,
    ]);
  }

  void _remove(int id) {
    if (isClosed) return;
    _raw.remove(id);
    _emitRequests([
      for (final request in state.requests)
        if (request.id != id) request,
    ]);
  }

  void _emitRequests(List<LinkRequest> requests) =>
      emit(LinkQueueState(requests: requests, invalid: state.invalid));

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
