import 'package:flutchat/src/notifications/notification_decision.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

const _me = 'me';
const _rid = 'r1';

RoomEntry _room({
  RoomType type = RoomType.channel,
  bool disableNotifications = false,
  String? desktop,
  String? audio,
  bool invited = false,
}) => RoomEntry(
  subscription: Subscription(
    id: 's-$_rid',
    rid: _rid,
    type: type,
    name: 'ogolny',
    status: invited ? SubscriptionStatus.invited : null,
    inviter: invited ? const UserRef(id: 'u2', username: 'bob') : null,
    disableNotifications: disableNotifications,
    desktopNotifications: desktop,
    audioNotificationValue: audio,
  ),
);

IncomingNotification _n({
  String rid = _rid,
  String sender = 'alice',
  String? threadId,
  bool showInChannel = false,
  bool? mentionsMe,
}) => IncomingNotification(
  rid: rid,
  title: '#ogolny',
  text: 'alice: cześć',
  messageId: 'm1',
  senderId: sender,
  threadId: threadId,
  showInChannel: showInChannel,
  mentionsMe: mentionsMe,
);

/// Jeden wiersz tabeli: opis, kontekst i oczekiwany wynik.
typedef _Row = (String, NotificationContext, Object);

const _banner = NotificationPresentation.banner;
const _system = NotificationPresentation.system;
const _soundOnly = NotificationPresentation.none;

void main() {
  final rows = <_Row>[
    // Pominięcia.
    (
      'powtórzone zdarzenie (np. po ponownym połączeniu)',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        alreadyHandled: true,
      ),
      NotificationSkip.duplicate,
    ),
    (
      'własna wiadomość z innego urządzenia',
      NotificationContext(
        notification: _n(sender: _me),
        ownUserId: _me,
      ),
      NotificationSkip.ownMessage,
    ),
    (
      'status zajęty',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        presence: UserPresence.busy,
        activity: AppActivity.hidden,
      ),
      NotificationSkip.busy,
    ),
    (
      'status zaraz wracam nie wycisza',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        presence: UserPresence.away,
        activity: AppActivity.hidden,
      ),
      _system,
    ),
    (
      'pokój wyciszony (disableNotifications)',
      NotificationContext(
        notification: _n(mentionsMe: true),
        ownUserId: _me,
        room: _room(disableNotifications: true),
        activity: AppActivity.hidden,
      ),
      NotificationSkip.roomMuted,
    ),
    (
      'zaproszenie przed przyjęciem: bez treści pokoju',
      NotificationContext(
        notification: _n(mentionsMe: true),
        ownUserId: _me,
        room: _room(invited: true),
        activity: AppActivity.hidden,
      ),
      NotificationSkip.invite,
    ),
    (
      'poziom pokoju „nic”',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        room: _room(desktop: 'nothing'),
        activity: AppActivity.hidden,
      ),
      NotificationSkip.levelNothing,
    ),
    (
      'poziom globalny „nic”, pokój domyślny',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        room: _room(),
        preferences: const UserPreferences({'desktopNotifications': 'nothing'}),
        activity: AppActivity.hidden,
      ),
      NotificationSkip.levelNothing,
    ),
    (
      'poziom globalny „nic”, ale pokój „wszystko”',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        room: _room(desktop: 'all'),
        preferences: const UserPreferences({'desktopNotifications': 'nothing'}),
        activity: AppActivity.hidden,
      ),
      _system,
    ),
    (
      'poziom „tylko wzmianki”: o tym zdecydował serwer',
      NotificationContext(
        notification: _n(mentionsMe: false),
        ownUserId: _me,
        room: _room(desktop: 'mentions'),
        activity: AppActivity.hidden,
      ),
      _system,
    ),
    // Otwarta i widoczna rozmowa.
    (
      'otwarty pokój w aktywnym oknie, muteFocusedConversations domyślnie',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        visible: const VisibleConversation(_rid),
      ),
      NotificationSkip.focusedConversation,
    ),
    (
      'otwarty pokój, muteFocusedConversations wyłączone: tylko dźwięk',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        visible: const VisibleConversation(_rid),
        preferences: const UserPreferences({'muteFocusedConversations': false}),
      ),
      _soundOnly,
    ),
    (
      'otwarty pokój, ale okno bez fokusu',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        visible: const VisibleConversation(_rid),
        activity: AppActivity.inactive,
      ),
      _system,
    ),
    (
      'otwarty pokój, okno schowane',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        visible: const VisibleConversation(_rid),
        activity: AppActivity.hidden,
      ),
      _system,
    ),
    (
      'inny pokój w aktywnym oknie: baner',
      NotificationContext(
        notification: _n(rid: 'r2'),
        ownUserId: _me,
        visible: const VisibleConversation(_rid),
      ),
      _banner,
    ),
    // Wątki.
    (
      'odpowiedź w otwartym wątku',
      NotificationContext(
        notification: _n(threadId: 't1'),
        ownUserId: _me,
        visible: const VisibleConversation(
          _rid,
          threadId: 't1',
          timelineVisible: false,
        ),
      ),
      NotificationSkip.focusedConversation,
    ),
    (
      'odpowiedź w innym wątku, oś widoczna: wątek jest zwinięty',
      NotificationContext(
        notification: _n(threadId: 't2'),
        ownUserId: _me,
        visible: const VisibleConversation(_rid),
      ),
      _banner,
    ),
    (
      'odpowiedź w wątku pokazana też na kanale, oś widoczna',
      NotificationContext(
        notification: _n(threadId: 't2', showInChannel: true),
        ownUserId: _me,
        visible: const VisibleConversation(_rid),
      ),
      NotificationSkip.focusedConversation,
    ),
    (
      'wiadomość na osi, gdy ekran wątku ją zasłania (telefon)',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        visible: const VisibleConversation(
          _rid,
          threadId: 't1',
          timelineVisible: false,
        ),
      ),
      _banner,
    ),
    // Usługa systemowa i ustawienia lokalne.
    (
      'w tle bez usługi powiadomień: baner zamiast systemowego',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        activity: AppActivity.hidden,
        systemAvailable: false,
      ),
      _banner,
    ),
    (
      'w tle, powiadomienia systemowe wyłączone na urządzeniu',
      NotificationContext(
        notification: _n(),
        ownUserId: _me,
        activity: AppActivity.hidden,
        options: const NotificationOptions(systemNotifications: false),
      ),
      _banner,
    ),
    (
      'nieznany pokój (przed synchronizacją) nie blokuje',
      NotificationContext(
        notification: _n(rid: 'nowy'),
        ownUserId: _me,
        activity: AppActivity.hidden,
      ),
      _system,
    ),
    (
      'zdarzenie bez nadawcy',
      const NotificationContext(
        notification: IncomingNotification(rid: _rid, title: 't', text: 'x'),
        ownUserId: _me,
      ),
      _banner,
    ),
  ];

  group('decideNotification', () {
    for (final (name, context, expected) in rows) {
      test(name, () {
        final decision = decideNotification(context);
        switch (expected) {
          case NotificationSkip():
            expect(decision.skip, expected, reason: '$decision');
            expect(decision.presentation, NotificationPresentation.none);
            expect(decision.playsSound, isFalse);
          case NotificationPresentation():
            expect(decision.skip, isNull, reason: '$decision');
            expect(decision.presentation, expected);
        }
      });
    }
  });

  group('dźwięk', () {
    final soundRows =
        <
          (
            String,
            RoomEntry?,
            UserPreferences,
            NotificationOptions,
            String?,
            double,
          )
        >[
          (
            'domyślny',
            null,
            UserPreferences.empty,
            const NotificationOptions(),
            'chime',
            1,
          ),
          (
            'z preferencji',
            null,
            const UserPreferences({'newMessageNotification': 'beep'}),
            const NotificationOptions(),
            'beep',
            1,
          ),
          (
            'preferencja none',
            null,
            const UserPreferences({'newMessageNotification': 'none'}),
            const NotificationOptions(),
            null,
            1,
          ),
          (
            'pokój ma własny dźwięk',
            _room(audio: 'ding'),
            const UserPreferences({'newMessageNotification': 'beep'}),
            const NotificationOptions(),
            'ding',
            1,
          ),
          (
            'pokój none wycisza mimo preferencji',
            _room(audio: 'none'),
            const UserPreferences({'newMessageNotification': 'beep'}),
            const NotificationOptions(),
            null,
            1,
          ),
          (
            'pokój default: według preferencji',
            _room(audio: 'default'),
            const UserPreferences({'newMessageNotification': 'beep'}),
            const NotificationOptions(),
            'beep',
            1,
          ),
          (
            'głośność: powiadomienia × ogólna',
            null,
            const UserPreferences({
              'notificationsSoundVolume': 50,
              'masterVolume': 50,
            }),
            const NotificationOptions(),
            'chime',
            0.25,
          ),
          (
            'dźwięk wyłączony na urządzeniu',
            null,
            UserPreferences.empty,
            const NotificationOptions(sound: false),
            null,
            0,
          ),
        ];
    for (final (name, room, prefs, options, sound, volume) in soundRows) {
      test(name, () {
        final d = decideNotification(
          NotificationContext(
            notification: _n(),
            ownUserId: _me,
            room: room,
            preferences: prefs,
            options: options,
            activity: AppActivity.hidden,
          ),
        );
        expect(d.sound, sound);
        expect(d.volume, closeTo(volume, 1e-9));
      });
    }

    test('głośność 0: brak dźwięku mimo wybranego', () {
      final d = decideNotification(
        NotificationContext(
          notification: _n(),
          ownUserId: _me,
          preferences: const UserPreferences({'notificationsSoundVolume': 0}),
        ),
      );
      expect(d.sound, 'chime');
      expect(d.playsSound, isFalse);
    });
  });

  group('dźwięk z powiadomienia', () {
    test('pokoju nie ma na liście: dźwięk pokoju z serwera', () {
      NotificationDecision decide(String? serverSound, {RoomEntry? room}) =>
          decideNotification(
            NotificationContext(
              notification: IncomingNotification(
                rid: _rid,
                title: '#ogolny',
                text: 'alice: cześć',
                senderId: 'alice',
                audioNotificationValue: serverSound,
              ),
              ownUserId: _me,
              room: room,
              activity: AppActivity.hidden,
            ),
          );
      expect(decide('none').sound, isNull);
      expect(decide('beep').sound, 'beep');
      expect(decide(null).sound, 'chime');
      expect(
        decide('none', room: _room(audio: 'ding')).sound,
        'ding',
        reason: 'lista pokoi jest świeższa niż powiadomienie',
      );
    });
  });

  group('zwrócenie uwagi', () {
    final attentionRows =
        <(String, IncomingNotification, RoomEntry?, AppActivity, bool)>[
          (
            'wzmianka w tle',
            _n(mentionsMe: true),
            _room(),
            AppActivity.hidden,
            true,
          ),
          (
            'wzmianka, okno bez fokusu',
            _n(mentionsMe: true),
            _room(),
            AppActivity.inactive,
            true,
          ),
          (
            'wzmianka w aktywnym oknie',
            _n(mentionsMe: true),
            _room(),
            AppActivity.active,
            false,
          ),
          (
            'rozmowa bezpośrednia w tle',
            _n(),
            _room(type: RoomType.direct),
            AppActivity.hidden,
            true,
          ),
          (
            'zwykła wiadomość w kanale',
            _n(mentionsMe: false),
            _room(),
            AppActivity.hidden,
            false,
          ),
          (
            'nie wiadomo, czy wzmianka',
            _n(),
            _room(),
            AppActivity.hidden,
            false,
          ),
        ];
    for (final (name, n, room, activity, attention) in attentionRows) {
      test(name, () {
        final d = decideNotification(
          NotificationContext(
            notification: n,
            ownUserId: _me,
            room: room,
            activity: activity,
          ),
        );
        expect(d.drawAttention, attention);
      });
    }
  });

  group('IncomingNotification.withMessage', () {
    Message message({
      String? tmid,
      bool tshow = false,
      List<UserRef> mentions = const [],
      String text = 'cześć',
    }) => Message(
      id: 'm1',
      rid: _rid,
      text: text,
      ts: DateTime.utc(2026),
      author: const UserRef(id: 'alice', username: 'alice'),
      threadId: tmid,
      showInChannel: tshow,
      mentions: mentions,
    );

    test('wątek i wzmianka o mnie', () {
      final n = _n().withMessage(
        message(
          tmid: 't1',
          tshow: true,
          mentions: [const UserRef(id: _me)],
        ),
        ownUserId: _me,
      );
      expect(n.threadId, 't1');
      expect(n.showInChannel, isTrue);
      expect(n.mentionsMe, isTrue);
    });

    test('@here w treści', () {
      final n = _n().withMessage(
        message(
          mentions: [const UserRef(id: 'here', username: 'here')],
        ),
        ownUserId: _me,
      );
      expect(n.mentionsMe, isTrue);
    });

    test('wzmianka o kimś innym', () {
      final n = _n().withMessage(
        message(mentions: [const UserRef(id: 'bob')]),
        ownUserId: _me,
      );
      expect(n.mentionsMe, isFalse);
      expect(n.threadId, isNull);
    });
  });
}
