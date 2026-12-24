import 'dart:async';

import 'package:flutchat/src/notifications/app_activity.dart';
import 'package:flutchat/src/notifications/missed_messages.dart';
import 'package:flutchat/src/notifications/notification_decision.dart';
import 'package:flutchat/src/notifications/notification_hub.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_text.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Wysyła szybką odpowiedź (zwykle `MessageRepository.send`).
typedef ReplySender = Future<void> Function(
  String rid,
  String text, {
  String? threadId,
});

/// Pobiera wiadomość powiadomienia (zwykle `RcRestApi.message`); null, gdy jej nie ma.
typedef MessageLookup = Future<Message?> Function(String messageId);

/// Ile ostatnich zdarzeń pamiętać, żeby rozpoznać powtórki.
const _rememberedEvents = 500;

/// Powiadomienia jednego konta: decyzja dla każdego `NotificationReceived`, baner w aplikacji
/// albo powiadomienie systemowe (jedno na pokój, kolejne je zastępuje), usuwanie po
/// przeczytaniu (także na innym urządzeniu), kliknięcie, szybka odpowiedź i licznik
/// nieprzeczytanych.
///
/// Wiadomości z czasu przerwy w połączeniu (`connection`; także sprzed startu, z bazy) serwer
/// nie zgłasza: gdy aplikacja jest w tle, przez [catchUpWindow] po połączeniu powiadomienie
/// dostają pokoje, których ostatnia wiadomość jest nowsza niż przed przerwą
/// ([missedMessages]): raz na pokój, najwyżej [missedMessagesLimit] z jednej przerwy,
/// a `missedMark` pamięta, o czym już było, także po restarcie. Na wierzchu jak w oryginale:
/// tylko zdarzenia na żywo.
class NotificationCenter {
  NotificationCenter({
    required NotificationHub hub,
    required this.accountKey,
    required this._ownUserId,
    String? Function()? ownUsername,
    this._serverLabel,
    this._muted,
    required Stream<RealtimeEvent> events,
    required Stream<List<RoomEntry>> rooms,
    required Stream<UserPreferences> preferences,
    required Stream<OwnStatus> status,
    required this._sendReply,
    this._lookupMessage,
    ValueListenable<NotificationOptions>? options,
    ValueListenable<AppActivity>? activity,
    this._sound = const SystemAlertSound(),
    this._drawAttention,
    this._locked,
    NotificationTexts? texts,
    this._lookupTimeout = const Duration(seconds: 2),
    void Function(String message)? log,
    Stream<RealtimeStatus>? connection,
    this._missedMark,
    this.catchUpWindow = const Duration(minutes: 1),
  }) : _hub = hub,
       _ownUsername = ownUsername ?? _noUsername,
       _options = options ?? ValueNotifier(const NotificationOptions()),
       _activity = activity ?? ValueNotifier(AppActivity.active),
       _texts = texts ?? NotificationTexts.polish,
       _log = log ?? debugPrint {
    _unregister = hub.register(accountKey, _onResponse);
    _activity.addListener(_onActivityChanged);
    _subscriptions.addAll([
      events.listen(_onEvent, onError: (Object _) {}),
      rooms.listen(_onRooms, onError: (Object _) {}),
      preferences.listen(_onPreferences, onError: (Object _) {}),
      status.listen((s) => _presence = s.presence, onError: (Object _) {}),
      ?connection?.listen(_onConnection, onError: (Object _) {}),
    ]);
  }

  /// Jak długo po połączeniu lista pokoi może jeszcze przynieść wiadomości z przerwy.
  final Duration catchUpWindow;
  final MissedMessagesMark? _missedMark;

  /// Ostatnie wiadomości pokoi przed przerwą; null bez przerwy. Na starcie z pierwszej listy.
  MissedBaseline? _baseline;
  bool _baselineFromStart = true;
  bool _connected = false;
  Timer? _catchUp;
  final _missedRooms = <String>{};

  /// Konto (`Session.accountKey`).
  final String accountKey;

  final NotificationHub _hub;
  final String _ownUserId;

  static String? _noUsername() => null;

  /// Bieżąca własna nazwa użytkownika (zmienia się bez ponownego logowania, NAP-15):
  /// wzmiankę rozpoznajemy wtedy w treści powiadomienia, bez pobierania wiadomości.
  final String? Function() _ownUsername;

  /// Nazwa serwera dopisywana do tytułu, gdy kont jest kilka (KS-06); null: bez niej.
  final String? Function()? _serverLabel;

  /// Wyciszony serwer (KS-06): bez powiadomień, banerów, dźwięku i zwracania uwagi. Licznik
  /// nieprzeczytanych liczy się dalej.
  final bool Function()? _muted;
  final ReplySender _sendReply;
  final MessageLookup? _lookupMessage;
  final ValueListenable<NotificationOptions> _options;
  final ValueListenable<AppActivity> _activity;
  final NotificationSoundPlayer _sound;
  final void Function()? _drawAttention;

  /// Blokada aplikacji (PRF-08): bez odpowiedzi z powiadomienia, bo wysłałaby wiadomość
  /// bez kodu.
  final bool Function()? _locked;
  NotificationTexts _texts;

  /// Napisy w nowym języku dla kolejnych powiadomień.
  set texts(NotificationTexts value) => _texts = value;
  final Duration _lookupTimeout;
  final void Function(String message) _log;

  final _subscriptions = <StreamSubscription<Object?>>[];
  late final void Function() _unregister;
  final _banners = StreamController<InAppBanner>.broadcast();
  // Bez nadawania: kliknięcie z czasu, zanim ekran zaczął słuchać, czeka w buforze.
  final _openRequests = StreamController<NotificationTarget>();
  final _unread = ValueNotifier(UnreadSummary.none);

  final _handled = <String>{};
  final _roomsByRid = <String, RoomEntry>{};

  /// Ile razy pokój przeczytano (tu albo na innym urządzeniu) od startu.
  final _reads = <String, int>{};

  /// Pokoje z widocznym powiadomieniem systemowym: ile wiadomości je zastąpiło.
  final _shown = <String, int>{};

  /// Wiadomość, której treść widać w powiadomieniu pokoju.
  final _shownMessage = <String, String>{};
  List<RoomEntry> _rooms = const [];

  /// Przyszła już pierwsza lista pokoi: zaproszenia z niej nie dają powiadomień.
  bool _roomsSeeded = false;
  var _preferences = UserPreferences.empty;
  var _presence = UserPresence.online;
  VisibleConversation? _visible;
  Future<void> _queue = Future.value();
  bool _closed = false;
  bool _clearOnClose = false;

  /// Banery dla ekranu; pokazuje je, gdy aplikacja jest na wierzchu.
  Stream<InAppBanner> get banners => _banners.stream;

  /// Kliknięte powiadomienia i banery: dokąd przejść. Jeden słuchacz (nawigacja).
  Stream<NotificationTarget> get openRequests => _openRequests.stream;

  /// Nieprzeczytane w tym koncie (do licznika na ikonie i w tytule).
  ValueListenable<UnreadSummary> get unread => _unread;

  /// Ustawia rozmowę widoczną na ekranie (null: żadna). Powiadomienie systemowe z tego pokoju
  /// znika, gdy aplikacja jest na wierzchu.
  void setVisibleConversation(VisibleConversation? conversation) {
    _visible = conversation;
    _clearVisible();
  }

  /// Dotknięto banera.
  void openBanner(InAppBanner banner) => _open(banner.target);

  /// Czeka, aż obsłużone zostaną zdarzenia, które już przyszły (do testów).
  @visibleForTesting
  Future<void> get idle => _queue;

  void _onEvent(RealtimeEvent event) {
    // Po kolejce: usunięcie w trakcie pokazywania dotyczy już pokazanego powiadomienia.
    switch (event) {
      case MessageDeleted(:final rid, :final id):
        _enqueue(() async => _onDeleted(rid, [id]));
        return;
      case MessagesDeleted(:final rid, :final ids):
        _enqueue(() async => _onDeleted(rid, ids));
        return;
      case final NotificationReceived n when n.rid.isNotEmpty:
        // Odczyty liczymy od chwili, w której zdarzenie przyszło, nie od chwili obsługi.
        final reads = _reads[n.rid] ?? 0;
        _enqueue(
          () => _handle(
            IncomingNotification.fromEvent(n, ownUsername: _ownUsername()),
            reads,
            encrypted: n.messageType == 'e2e',
          ),
        );
      default:
    }
  }

  void _enqueue(Future<void> Function() action) {
    _queue = _queue.then((_) => action()).catchError((Object error) {
      _log('Powiadomienie: ${error.runtimeType}');
    });
  }

  /// Usunięta wiadomość, której treść jest w widocznym powiadomieniu: zdejmujemy je.
  void _onDeleted(String rid, List<String> ids) {
    if (_closed) return;
    final shown = _shownMessage[rid];
    if (shown != null && ids.contains(shown)) _cancel(rid);
  }

  NotificationContext _context(
    IncomingNotification n, {
    bool handled = false,
  }) => NotificationContext(
    notification: n,
    ownUserId: _ownUserId,
    room: _roomsByRid[n.rid],
    preferences: _preferences,
    presence: _presence,
    activity: _activity.value,
    visible: _visible,
    systemAvailable: _hub.systemAvailable,
    options: _options.value,
    alreadyHandled: handled,
  );

  /// Czy pokój przeczytano (tu albo na innym urządzeniu), odkąd było [reads] odczytów.
  bool _readSince(String rid, int reads) => (_reads[rid] ?? 0) != reads;

  Future<void> _handle(
    IncomingNotification incoming,
    int reads, {
    bool encrypted = false,
  }) async {
    if (_closed) return;
    final handled = !_remember(incoming.dedupKey);
    if (_muted?.call() ?? false) return;
    var n = incoming;
    var decision = decideNotification(_context(n, handled: handled));
    Message? fetched;
    if (_needsLookup(n, decision)) {
      final (answered, message) = await _lookup(n.messageId!);
      if (_closed) return;
      // Wiadomość usunięta, zanim powiadomienie się pokazało: nie pokazujemy jej treści.
      if (answered && message == null) return;
      if (message != null) {
        fetched = message;
        n = n.withMessage(message, ownUserId: _ownUserId);
        decision = decideNotification(_context(n));
      }
    }
    if (decision.skip != null) return;
    // Wiadomość szyfrowana end-to-end: serwer zna tylko „Encrypted message”. Treść
    // odszyfrowana (pobranie wiadomości przechodzi przez odszyfrowanie konta) tylko przy
    // włączonym podglądzie treści; inaczej nie ma po co jej pobierać.
    String? decrypted;
    if (encrypted && !_options.value.hideContent && n.messageId != null) {
      if (fetched == null && _lookupMessage != null) {
        final (_, message) = await _lookup(n.messageId!);
        if (_closed) return;
        fetched = message;
      }
      if (fetched != null && fetched.e2e == E2eMessageState.encrypted) {
        decrypted = _withSender(n, fetched.text);
      }
    }
    // Przeczytane w czasie pobierania wiadomości: nie ma już o czym powiadamiać.
    if (_readSince(n.rid, reads)) return;

    final target = NotificationTarget(
      accountKey: accountKey,
      rid: n.rid,
      threadId: n.threadId,
      messageId: n.messageId,
    );
    // Treść zaproszenia składa klient, już z uwzględnieniem ukrytej treści.
    final body = n.invitation
        ? n.text
        : _options.value.hideContent
        ? _texts.hiddenContent
        : notificationPlainText(decrypted ?? n.text);
    final server = _serverLabel?.call();
    final plainTitle = notificationPlainText(n.title, limit: 100);
    final title = server == null ? plainTitle : '$plainTitle · $server';

    var presentation = decision.presentation;
    if (presentation == NotificationPresentation.system) {
      final count = (_shown[n.rid] ?? 0) + 1;
      final shown = await _hub.show(
        SystemNotification(
          id: notificationIdFor(accountKey, n.rid),
          title: title,
          body: body,
          payload: NotificationPayload.encode(target),
          threadKey: accountKey,
          silent: !decision.playsSound,
          // Odpowiedź wysłałaby wiadomość do pokoju przed przyjęciem zaproszenia.
          allowReply: _hub.capabilities.reply && !n.invitation && !_isLocked,
          count: count,
        ),
      );
      if (_closed) {
        // Wylogowanie w czasie pokazywania: [close] nie wiedział jeszcze o tym powiadomieniu.
        if (shown && _clearOnClose) {
          unawaited(_hub.cancel(notificationIdFor(accountKey, n.rid)));
        }
        return;
      }
      if (shown && _readSince(n.rid, reads)) {
        // Przeczytane w czasie pokazywania: zdjęcie z [_onRooms] mogło przyjść za wcześnie,
        // a później nikt by go już nie zdjął.
        unawaited(_hub.cancel(notificationIdFor(accountKey, n.rid)));
        return;
      }
      if (shown) {
        _shown[n.rid] = count;
        final id = n.messageId;
        if (id != null) {
          _shownMessage[n.rid] = id;
        } else {
          _shownMessage.remove(n.rid);
        }
      } else {
        presentation = NotificationPresentation.banner;
      }
    }
    if (presentation != NotificationPresentation.system &&
        decision.playsSound) {
      _sound.play(decision.sound!, decision.volume);
    }
    if (presentation == NotificationPresentation.banner) {
      _banners.add(
        InAppBanner(
          target: target,
          title: title,
          body: body,
          senderUsername: n.senderUsername,
        ),
      );
    }
    if (decision.drawAttention) _drawAttention?.call();
  }

  /// Prefiks nadawcy jak w tekście serwera: w pokojach, ale nie w rozmowie bezpośredniej.
  static String _withSender(IncomingNotification n, String text) {
    final sender = n.senderUsername;
    if (sender == null || n.roomType == RoomType.direct) return text;
    return '$sender: $text';
  }

  /// Wiadomość pobieramy tylko wtedy, gdy brakujące dane mogą zmienić wynik: `tshow` odpowiedzi
  /// w wątku, gdy widać oś tego pokoju (ale nie ten wątek), i wzmianka, od której zależy
  /// zwrócenie uwagi na okno.
  bool _needsLookup(IncomingNotification n, NotificationDecision decision) {
    if (n.messageId == null || _lookupMessage == null) return false;
    if (decision.skip != null &&
        decision.skip != NotificationSkip.focusedConversation) {
      return false;
    }
    final visible = _visible;
    final active = _activity.value == AppActivity.active;
    final threadUnknown =
        n.threadId != null &&
        n.showInChannel == null &&
        active &&
        visible != null &&
        visible.rid == n.rid &&
        visible.timelineVisible &&
        visible.threadId != n.threadId;
    final type = n.roomType ?? _roomsByRid[n.rid]?.type;
    final mentionUnknown =
        n.mentionsMe == null &&
        _drawAttention != null &&
        !active &&
        type != RoomType.direct;
    return threadUnknown || mentionUnknown;
  }

  /// (czy serwer odpowiedział, wiadomość); wiadomość null przy odpowiedzi: usunięta.
  Future<(bool, Message?)> _lookup(String messageId) async {
    try {
      return (true, await _lookupMessage!(messageId).timeout(_lookupTimeout));
    } on Object catch (error) {
      // Bez wiadomości decyzja jak w kliencie web: tylko po pokoju.
      _log('Powiadomienie: brak wiadomości (${error.runtimeType})');
      return (false, null);
    }
  }

  bool _remember(String key) {
    if (!_handled.add(key)) return false;
    if (_handled.length > _rememberedEvents) _handled.remove(_handled.first);
    return true;
  }

  void _onConnection(RealtimeStatus status) {
    switch (status) {
      case RealtimeStatus.connected:
        _connected = true;
        _baselineFromStart = false;
        if (_baseline == null) return;
        _missedRooms.clear();
        _catchUp?.cancel();
        _catchUp = Timer(catchUpWindow, _endCatchUp);
        _notifyMissed();
      case RealtimeStatus.unauthorized:
        _connected = false;
        _endCatchUp();
      case RealtimeStatus.stopped:
        // Stan przed startem połączenia zostawia stan z listy pokoi z bazy.
        if (_connected || _catchUp != null) _endCatchUp();
        _connected = false;
      case RealtimeStatus.connecting || RealtimeStatus.waiting:
        if (_connected) {
          // Druga przerwa w czasie uzupełniania: zostaje stan sprzed pierwszej.
          final catchingUp = _catchUp?.isActive ?? false;
          _catchUp?.cancel();
          if (!catchingUp) _baseline = missedBaseline(_rooms);
        }
        _connected = false;
    }
  }

  void _endCatchUp() {
    _catchUp?.cancel();
    _catchUp = null;
    _baseline = null;
    _baselineFromStart = false;
  }

  void _notifyMissed() {
    final baseline = _baseline;
    if (baseline == null || !(_catchUp?.isActive ?? false) || _closed) return;
    if (_activity.value == AppActivity.active) return;
    final mark = _missedMark?.read();
    final missed = missedMessages(
      rooms: _rooms,
      baseline: baseline,
      ownUserId: _ownUserId,
      preferences: _preferences,
      notifiedUpTo: mark,
      skip: _missedRooms,
      limit: missedMessagesLimit - _missedRooms.length,
    );
    if (missed.isEmpty) return;
    var upTo = mark;
    for (final (room, last) in missed) {
      _missedRooms.add(room.rid);
      if (upTo == null || last.ts.isAfter(upTo)) upTo = last.ts;
      final reads = _reads[room.rid] ?? 0;
      _enqueue(
        () => _handle(
          missedNotification(room, last, ownUserId: _ownUserId),
          reads,
          encrypted: last.e2e != null,
        ),
      );
    }
    _missedMark?.write(upTo!);
  }

  void _onRooms(List<RoomEntry> rooms) {
    if (_baselineFromStart && _baseline == null && !_connected) {
      _baseline = missedBaseline(rooms);
    }
    _baselineFromStart = false;
    _rooms = rooms;
    final next = {for (final room in rooms) room.rid: room};
    _notifyInvites(next);
    // Odczyt to przejście z „nieprzeczytane” na „przeczytane” albo przesunięcie `ls` (serwer
    // przesuwa je tylko przy przeczytaniu): sam stan „przeczytane” może jeszcze nie znać nowej
    // wiadomości, a zdarzenie powiadomienia mogło wyprzedzić zmianę subskrypcji.
    for (final room in next.values) {
      final before = _roomsByRid[room.rid];
      if (before == null) continue;
      final read =
          (_isUnread(before) && !_isUnread(room)) ||
          _seenLater(room.subscription.lastSeen, before.subscription.lastSeen);
      // Zaproszenie przyjęte (także na innym urządzeniu): powiadomienie o nim nieaktualne.
      if (before.subscription.isInvite &&
          !room.subscription.isInvite &&
          _shown.containsKey(room.rid)) {
        _cancel(room.rid);
      }
      if (!read) continue;
      _reads[room.rid] = (_reads[room.rid] ?? 0) + 1;
      if (_shown.containsKey(room.rid)) _cancel(room.rid);
    }
    // Wyjście z pokoju, który był na liście.
    for (final rid in _shown.keys.toList()) {
      if (_roomsByRid.containsKey(rid) && !next.containsKey(rid)) _cancel(rid);
    }
    _roomsByRid
      ..clear()
      ..addAll(next);
    _updateUnread();
    _notifyMissed();
  }

  /// Nowe zaproszenia do pokoi (RL-15): serwer nie wysyła o nich powiadomienia, a wiadomości
  /// z zaproszonego pokoju celowo pomijamy, więc o samym zaproszeniu mówi klient. Bez
  /// treści pokoju: tylko jego nazwa i zapraszający.
  ///
  /// Zaproszeń z pierwszej listy (start z bazy) i z pierwszej synchronizacji świeżego konta
  /// (poprzednia lista pusta) nie ogłaszamy: to stare zaproszenia, nie nowe zdarzenia.
  void _notifyInvites(Map<String, RoomEntry> next) {
    final seeded = _roomsSeeded && _roomsByRid.isNotEmpty;
    _roomsSeeded = true;
    if (!seeded || _closed) return;
    for (final room in next.values) {
      final subscription = room.subscription;
      if (!subscription.isInvite) continue;
      if (_roomsByRid[room.rid]?.subscription.isInvite ?? false) continue;
      final inviter = subscription.inviter!;
      final name = inviter.name?.trim();
      final who = name != null && name.isNotEmpty
          ? name
          : inviter.username ?? inviter.id;
      final reads = _reads[room.rid] ?? 0;
      _enqueue(
        () => _handle(
          IncomingNotification(
            rid: room.rid,
            title: room.title(useRealName: false),
            text: _texts.invitation(_options.value.hideContent ? null : who),
            senderId: inviter.id,
            senderUsername: inviter.username,
            mentionsMe: true,
            roomType: room.type,
            invitation: true,
          ),
          reads,
        ),
      );
    }
  }

  static bool _seenLater(DateTime? seen, DateTime? before) =>
      seen != null && (before == null || seen.isAfter(before));

  static bool _isUnread(RoomEntry room) {
    final s = room.subscription;
    return s.alert || s.unread > 0 || s.unreadThreads.isNotEmpty;
  }

  void _onPreferences(UserPreferences preferences) {
    _preferences = preferences;
    _updateUnread();
  }

  void _updateUnread() {
    if (_closed) return;
    _unread.value = UnreadSummary.of(_rooms, preferences: _preferences);
  }

  void _onActivityChanged() => _clearVisible();

  void _clearVisible() {
    final visible = _visible;
    if (visible == null || _activity.value != AppActivity.active) return;
    if (_shown.containsKey(visible.rid)) _cancel(visible.rid);
  }

  void _cancel(String rid) {
    _shown.remove(rid);
    _shownMessage.remove(rid);
    unawaited(_hub.cancel(notificationIdFor(accountKey, rid)));
  }

  void _open(NotificationTarget target) {
    if (_closed) return;
    _cancel(target.rid);
    _openRequests.add(target);
  }

  bool get _isLocked => _locked?.call() ?? false;

  void _onResponse(NotificationTarget target, NotificationResponse response) {
    // Pole odpowiedzi z powiadomienia sprzed blokady: zamiast wysłania pokój otworzy się
    // po odblokowaniu.
    if (!response.isReply || _isLocked) return _open(target);
    final text = response.input?.trim() ?? '';
    // Pusta odpowiedź: jak kliknięcie w akcję bez treści, nic nie wysyłamy.
    if (text.isEmpty) return;
    _cancel(target.rid);
    unawaited(_reply(target, text));
  }

  Future<void> _reply(NotificationTarget target, String text) async {
    try {
      await _sendReply(target.rid, text, threadId: target.threadId);
    } on Object catch (error) {
      _log('Szybka odpowiedź: ${error.runtimeType}');
    }
  }

  /// Kończy pracę. [clearNotifications] (np. przy wylogowaniu) usuwa też powiadomienia
  /// systemowe konta; bez niego zostają, żeby kliknięcie mogło później otworzyć aplikację.
  Future<void> close({bool clearNotifications = false}) async {
    if (_closed) return;
    _closed = true;
    _clearOnClose = clearNotifications;
    _catchUp?.cancel();
    _unregister();
    _activity.removeListener(_onActivityChanged);
    for (final s in _subscriptions) {
      await s.cancel();
    }
    if (clearNotifications) {
      for (final rid in _shown.keys.toList()) {
        _cancel(rid);
      }
    }
    await _banners.close();
    unawaited(_openRequests.close());
    _unread.dispose();
  }
}
