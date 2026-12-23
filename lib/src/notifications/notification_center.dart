import 'dart:async';

import 'package:flutchat/src/notifications/app_activity.dart';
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
class NotificationCenter {
  NotificationCenter({
    required NotificationHub hub,
    required this.accountKey,
    required this._ownUserId,
    this._ownUsername,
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
    NotificationTexts? texts,
    this._lookupTimeout = const Duration(seconds: 2),
    void Function(String message)? log,
  }) : _hub = hub,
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
    ]);
  }

  /// Konto (`Session.accountKey`).
  final String accountKey;

  final NotificationHub _hub;
  final String _ownUserId;

  /// Własna nazwa użytkownika: wzmiankę rozpoznajemy wtedy w treści powiadomienia, bez
  /// pobierania wiadomości.
  final String? _ownUsername;
  final ReplySender _sendReply;
  final MessageLookup? _lookupMessage;
  final ValueListenable<NotificationOptions> _options;
  final ValueListenable<AppActivity> _activity;
  final NotificationSoundPlayer _sound;
  final void Function()? _drawAttention;
  final NotificationTexts _texts;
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
  final _wasUnread = <String, bool>{};

  /// Pokoje z widocznym powiadomieniem systemowym: ile wiadomości je zastąpiło.
  final _shown = <String, int>{};

  /// Wiadomość, której treść widać w powiadomieniu pokoju.
  final _shownMessage = <String, String>{};
  List<RoomEntry> _rooms = const [];
  var _preferences = UserPreferences.empty;
  var _presence = UserPresence.online;
  VisibleConversation? _visible;
  Future<void> _queue = Future.value();
  bool _closed = false;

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
        _enqueue(
          () => _handle(
            IncomingNotification.fromEvent(n, ownUsername: _ownUsername),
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

  Future<void> _handle(IncomingNotification incoming) async {
    if (_closed) return;
    final handled = !_remember(incoming.dedupKey);
    var n = incoming;
    var decision = decideNotification(_context(n, handled: handled));
    if (_needsLookup(n, decision)) {
      final (answered, message) = await _lookup(n.messageId!);
      if (_closed) return;
      // Wiadomość usunięta, zanim powiadomienie się pokazało: nie pokazujemy jej treści.
      if (answered && message == null) return;
      if (message != null) {
        n = n.withMessage(message, ownUserId: _ownUserId);
        decision = decideNotification(_context(n));
      }
    }
    if (decision.skip != null) return;

    final target = NotificationTarget(
      accountKey: accountKey,
      rid: n.rid,
      threadId: n.threadId,
      messageId: n.messageId,
    );
    final body = _options.value.hideContent
        ? _texts.hiddenContent
        : notificationPlainText(n.text);
    final title = notificationPlainText(n.title, limit: 100);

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
          allowReply: _hub.capabilities.reply,
          count: count,
        ),
      );
      if (_closed) return;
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

  void _onRooms(List<RoomEntry> rooms) {
    _rooms = rooms;
    final next = {for (final room in rooms) room.rid: room};
    // Usuwamy po przejściu z „nieprzeczytane” na „przeczytane” albo po zniknięciu pokoju,
    // który był na liście: sam stan „przeczytane” może jeszcze nie znać nowej wiadomości.
    for (final rid in _shown.keys.toList()) {
      final was = _wasUnread[rid];
      final room = next[rid];
      if (was == null) continue;
      if (room == null || (was && !_isUnread(room))) _cancel(rid);
    }
    _roomsByRid
      ..clear()
      ..addAll(next);
    _wasUnread
      ..clear()
      ..addEntries(next.values.map((r) => MapEntry(r.rid, _isUnread(r))));
    _updateUnread();
  }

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

  void _onResponse(NotificationTarget target, NotificationResponse response) {
    if (!response.isReply) return _open(target);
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
