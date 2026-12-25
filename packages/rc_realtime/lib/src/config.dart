/// Czasy i limity połączenia DDP. Wartości domyślne według `docs/research/02-realtime-ddp.md`.
class DdpConfig {
  const DdpConfig({
    this.openTimeout = const Duration(seconds: 30),
    this.handshakeTimeout = const Duration(seconds: 10),
    this.loginTimeout = const Duration(seconds: 15),
    this.subscribeTimeout = const Duration(seconds: 30),
    this.idleTimeout = const Duration(seconds: 12),
    this.pingTimeout = const Duration(seconds: 8),
    this.backgroundIdleTimeout = const Duration(seconds: 35),
    this.backgroundPingTimeout = const Duration(seconds: 10),
    this.probeTimeout = const Duration(seconds: 2),
    this.nudgeInterval = const Duration(seconds: 3),
    this.minBackoff = const Duration(seconds: 1),
    this.maxBackoff = const Duration(seconds: 30),
    this.backoffJitter = 0.2,
    this.rateLimitMargin = const Duration(milliseconds: 250),
    this.defaultRateLimitWait = const Duration(seconds: 40),
    this.lateSubscriptionBatch = const Duration(milliseconds: 500),
    this.presenceBatch = const Duration(seconds: 2),
    this.activityDebounce = const Duration(seconds: 1),
    this.typingStartDelay = const Duration(milliseconds: 500),
    this.typingRenew = const Duration(seconds: 5),
    this.typingIdleStop = const Duration(seconds: 15),
    this.typingExpiry = const Duration(seconds: 15),
  });

  /// Od rozpoczęcia łączenia do otwarcia gniazda: DNS, TCP, TLS i upgrade WebSocket,
  /// czyli kilka okrążeń sieci. Przy opóźnieniu 5 s to 10–20 s, stąd zapas.
  final Duration openTimeout;

  /// Od wysłania `connect` do ramki `connected`, wydłużany o czas otwierania gniazda:
  /// w szybkiej sieci milczący serwer wychodzi po tym czasie, w wolnej limit rośnie
  /// razem ze zmierzonym opóźnieniem.
  final Duration handshakeTimeout;

  /// Na odpowiedź na `login {resume}`.
  final Duration loginTimeout;

  /// Na odpowiedzi na wszystkie subskrypcje po zalogowaniu.
  final Duration subscribeTimeout;

  /// Cisza od serwera, po której wysyłamy własny `ping`. Razem z [pingTimeout] daje
  /// najdłuższy czas do wykrycia cichego zerwania (np. rozłączony VPN): 20 s.
  final Duration idleTimeout;

  /// Czas na `pong` po pingu z [idleTimeout]. Brak odpowiedzi kończy połączenie.
  /// Nie krótszy niż dwa okrążenia zmierzone między `connect` a `connected`.
  final Duration pingTimeout;

  /// [idleTimeout] i [pingTimeout] aplikacji w tle na telefonie: serwer sam pinguje co
  /// kilkanaście sekund, więc własne pingi nie budzą wtedy radia (bateria).
  final Duration backgroundIdleTimeout;
  final Duration backgroundPingTimeout;

  /// Czas na `pong` przy sprawdzaniu gniazda w `reconnectNow`. Też nie krótszy niż dwa
  /// zmierzone okrążenia.
  final Duration probeTimeout;

  /// Najkrótszy odstęp między początkami prób wymuszonych przez `reconnectNow` (powrót
  /// sieci, wznowienie aplikacji, ruch użytkownika): częste wywołania nie zasypują serwera.
  /// Tyle też musi trwać otwieranie gniazda, zanim `reconnectNow` zacznie je od nowa.
  final Duration nudgeInterval;

  /// Pierwsze opóźnienie ponowienia; kolejne są dwa razy dłuższe aż do [maxBackoff].
  final Duration minBackoff;
  final Duration maxBackoff;

  /// Rozrzut opóźnienia: 0.2 oznacza mnożnik z przedziału 0.8–1.2.
  final double backoffJitter;

  /// Zapas dodawany do `timeToReset` z błędu `too-many-requests`.
  final Duration rateLimitMargin;

  /// Czekanie po `too-many-requests`, gdy serwer nie podał `timeToReset`.
  final Duration defaultRateLimitWait;

  /// Zbieranie subskrypcji użytkownika, które ruszyły po limicie, w jedno ponowne `connected`
  /// (każde uruchamia pełną synchronizację).
  final Duration lateSubscriptionBatch;

  /// Zbieranie zmian listy obserwowanych użytkowników w jedną subskrypcję.
  final Duration presenceBatch;

  /// Zbieranie zmian aktywności aplikacji przed `UserPresence:*`.
  final Duration activityDebounce;

  /// Opóźnienie pierwszego „pisze…”, żeby krótkie wpisy nie migały u innych.
  final Duration typingStartDelay;

  /// Co ile powtarzamy „pisze…”, dopóki użytkownik pisze.
  final Duration typingRenew;

  /// Po takim czasie bez `setTyping` z `typing: true` wysyłamy koniec pisania.
  final Duration typingIdleStop;

  /// Po takim czasie bez odświeżenia gasimy cudzy wskaźnik pisania.
  final Duration typingExpiry;
}
