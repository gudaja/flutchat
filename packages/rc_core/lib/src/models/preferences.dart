import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/room_admin.dart';
import 'package:rc_core/src/models/user.dart';

// Preferencje użytkownika używane przez klienta (zadanie f4-pokoje).

/// Klucze preferencji na serwerze (`settings.preferences`, `users.setPreferences`).
abstract final class PreferenceKeys {
  static const sidebarSortby = 'sidebarSortby';
  static const sidebarGroupByType = 'sidebarGroupByType';
  static const sidebarShowUnread = 'sidebarShowUnread';
  static const sidebarShowFavorites = 'sidebarShowFavorites';
  static const sidebarViewMode = 'sidebarViewMode';
  static const sidebarDisplayAvatar = 'sidebarDisplayAvatar';
  static const sidebarSectionsOrder = 'sidebarSectionsOrder';
  static const clockMode = 'clockMode';
  static const sendOnEnter = 'sendOnEnter';
  static const desktopNotifications = 'desktopNotifications';
  static const pushNotifications = 'pushNotifications';
  static const emailNotificationMode = 'emailNotificationMode';
  static const newMessageNotification = 'newMessageNotification';
  static const newRoomNotification = 'newRoomNotification';
  static const notificationsSoundVolume = 'notificationsSoundVolume';
  static const masterVolume = 'masterVolume';
  static const muteFocusedConversations = 'muteFocusedConversations';
  static const unreadAlert = 'unreadAlert';
  static const showThreadsInMainChannel = 'showThreadsInMainChannel';
  static const alsoSendThreadToChannel = 'alsoSendThreadToChannel';
  static const hideUsernames = 'hideUsernames';
  static const hideRoles = 'hideRoles';
  static const displayAvatars = 'displayAvatars';
  static const useEmojis = 'useEmojis';
  static const convertAsciiEmoji = 'convertAsciiEmoji';
  static const autoImageLoad = 'autoImageLoad';
  static const saveMobileBandwidth = 'saveMobileBandwidth';
  static const collapseMediaByDefault = 'collapseMediaByDefault';
  static const themeAppearence = 'themeAppearence';
  static const enableAutoAway = 'enableAutoAway';
  static const idleTimeLimit = 'idleTimeLimit';
}

/// Sortowanie listy pokoi (`sidebarSortby`).
enum RoomSortBy {
  /// Od ostatniej aktywności.
  activity,

  /// Alfabetycznie po nazwie wyświetlanej.
  alphabetical;

  static RoomSortBy parse(Object? value) =>
      value == 'alphabetical' ? alphabetical : activity;
}

/// Format godziny (`clockMode`): liczba na serwerze.
enum ClockMode {
  /// Według ustawienia serwera `Message_TimeFormat` (0).
  byServer(0),

  /// 12-godzinny (1).
  h12(1),

  /// 24-godzinny (2).
  h24(2);

  const ClockMode(this.value);

  final int value;

  static ClockMode parse(Object? value) => switch (value) {
    1 => h12,
    2 => h24,
    _ => byServer,
  };
}

/// Co robi Enter w polu wiadomości (`sendOnEnter`).
enum SendOnEnter {
  /// Enter wysyła, Shift+Enter dodaje wiersz.
  normal,

  /// Enter dodaje wiersz, Ctrl/Cmd+Enter wysyła.
  alternative,

  /// Enter wysyła tylko na komputerze; na telefonie dodaje wiersz.
  desktop;

  static SendOnEnter parse(Object? value) => switch (value) {
    'alternative' => alternative,
    'desktop' => desktop,
    _ => normal,
  };
}

/// Wygląd pozycji listy pokoi (`sidebarViewMode`).
enum SidebarViewMode {
  extended,
  medium,
  condensed;

  static SidebarViewMode parse(Object? value) => switch (value) {
    'extended' => extended,
    'condensed' => condensed,
    _ => medium,
  };
}

/// Odpowiedź w wątku także na kanale (`alsoSendThreadToChannel`).
enum ThreadToChannel {
  /// Pole zaznaczone tylko przy pierwszej odpowiedzi (`default`).
  byDefault('default'),
  always('always'),
  never('never');

  const ThreadToChannel(this.value);

  final String value;

  static ThreadToChannel parse(Object? value) => switch (value) {
    'always' => always,
    'never' => never,
    _ => byDefault,
  };
}

/// Sekcja listy pokoi przy grupowaniu (`sidebarSectionsOrder`), w kolejności domyślnej.
enum RoomSectionKind {
  /// Zaproszenia do pokoi czekające na odpowiedź (RL-15): zawsze na górze, poza kolejnością
  /// z preferencji ([UserPreferences.sectionsOrder] jej nie zawiera).
  invites('Invites'),
  unread('Unread'),
  favorites('Favorites'),
  teams('Teams'),
  discussions('Discussions'),
  channels('Channels'),
  directMessages('Direct_Messages'),

  /// Wszystko razem, gdy grupowanie według typu jest wyłączone.
  conversations('Conversations');

  const RoomSectionKind(this.value);

  /// Nazwa sekcji w `sidebarSectionsOrder`.
  final String value;

  static RoomSectionKind? parse(Object? value) {
    for (final kind in values) {
      if (kind.value == value) return kind;
    }
    return null;
  }
}

/// Preferencje użytkownika, których używa klient, odczytane z `me.settings.preferences`.
///
/// Serwer nie sprawdza wartości większości preferencji (przyjmie np. `sidebarSortby: "zzz"`),
/// więc nieznane i brakujące wartości dają domyślne tego klienta. [raw] zawiera wszystko,
/// co przyszło, także klucze nieznane klientowi.
@immutable
final class UserPreferences {
  const UserPreferences([this.raw = const {}]);

  /// Preferencje jak na serwerze, z wartościami domyślnymi serwera (`/me` je dołącza).
  final Json raw;

  /// Wartości przed pierwszym odczytem.
  static const empty = UserPreferences();

  Object? operator [](String key) => raw[key];

  bool _flag(String key, bool orElse) => switch (raw[key]) {
    final bool value => value,
    _ => orElse,
  };

  int _int(String key, int orElse) => switch (raw[key]) {
    final num value => value.toInt(),
    _ => orElse,
  };

  String? _text(String key) => switch (raw[key]) {
    final String value when value.isNotEmpty => value,
    _ => null,
  };

  RoomSortBy get sortBy => RoomSortBy.parse(raw[PreferenceKeys.sidebarSortby]);
  bool get groupByType => _flag(PreferenceKeys.sidebarGroupByType, true);
  bool get showUnread => _flag(PreferenceKeys.sidebarShowUnread, false);
  bool get showFavorites => _flag(PreferenceKeys.sidebarShowFavorites, true);
  SidebarViewMode get viewMode =>
      SidebarViewMode.parse(raw[PreferenceKeys.sidebarViewMode]);
  bool get sidebarDisplayAvatar =>
      _flag(PreferenceKeys.sidebarDisplayAvatar, true);

  /// Kolejność sekcji listy pokoi; brakujące sekcje dochodzą na końcu w kolejności domyślnej.
  /// Bez [RoomSectionKind.invites], które są zawsze na górze.
  List<RoomSectionKind> get sectionsOrder {
    final order = <RoomSectionKind>[];
    if (raw[PreferenceKeys.sidebarSectionsOrder]
        case final List<Object?> list) {
      for (final item in list) {
        final kind = RoomSectionKind.parse(item);
        if (kind != null &&
            kind != RoomSectionKind.invites &&
            !order.contains(kind)) {
          order.add(kind);
        }
      }
    }
    return [
      ...order,
      for (final kind in RoomSectionKind.values)
        if (kind != RoomSectionKind.invites && !order.contains(kind)) kind,
    ];
  }

  ClockMode get clockMode => ClockMode.parse(raw[PreferenceKeys.clockMode]);
  SendOnEnter get sendOnEnter =>
      SendOnEnter.parse(raw[PreferenceKeys.sendOnEnter]);

  /// Powiadomienia na pulpicie; [NotificationLevel.byDefault]: według serwera.
  NotificationLevel get desktopNotifications =>
      NotificationLevel.parse(raw[PreferenceKeys.desktopNotifications]);
  NotificationLevel get pushNotifications =>
      NotificationLevel.parse(raw[PreferenceKeys.pushNotifications]);

  /// E-mail: `mentions` albo `nothing` (serwer nie ma tu `all`).
  NotificationLevel get emailNotifications =>
      NotificationLevel.parse(raw[PreferenceKeys.emailNotificationMode]);

  /// Dźwięk nowej wiadomości (id dźwięku albo `none`).
  String? get newMessageSound => _text(PreferenceKeys.newMessageNotification);

  /// Dźwięk nowego pokoju (id dźwięku albo `none`).
  String? get newRoomSound => _text(PreferenceKeys.newRoomNotification);

  /// Głośność powiadomień 0…100.
  int get notificationsVolume =>
      _int(PreferenceKeys.notificationsSoundVolume, 100).clamp(0, 100);

  /// Głośność ogólna 0…100.
  int get masterVolume => _int(PreferenceKeys.masterVolume, 100).clamp(0, 100);
  bool get muteFocusedConversations =>
      _flag(PreferenceKeys.muteFocusedConversations, true);
  bool get unreadAlert => _flag(PreferenceKeys.unreadAlert, true);
  bool get showThreadsInMainChannel =>
      _flag(PreferenceKeys.showThreadsInMainChannel, false);
  ThreadToChannel get alsoSendThreadToChannel =>
      ThreadToChannel.parse(raw[PreferenceKeys.alsoSendThreadToChannel]);
  bool get hideUsernames => _flag(PreferenceKeys.hideUsernames, false);
  bool get hideRoles => _flag(PreferenceKeys.hideRoles, false);
  bool get displayAvatars => _flag(PreferenceKeys.displayAvatars, true);
  bool get useEmojis => _flag(PreferenceKeys.useEmojis, true);
  bool get convertAsciiEmoji => _flag(PreferenceKeys.convertAsciiEmoji, true);
  bool get autoImageLoad => _flag(PreferenceKeys.autoImageLoad, true);
  bool get saveMobileBandwidth =>
      _flag(PreferenceKeys.saveMobileBandwidth, true);
  bool get collapseMediaByDefault =>
      _flag(PreferenceKeys.collapseMediaByDefault, false);

  /// `auto`, `light`, `dark`, `high-contrast` (nazwa klucza z literówką jak na serwerze).
  String get themeAppearance => _text(PreferenceKeys.themeAppearence) ?? 'auto';
  bool get enableAutoAway => _flag(PreferenceKeys.enableAutoAway, true);

  /// Czas bezczynności do stanu „zaraz wracam”.
  Duration get idleTimeLimit =>
      Duration(seconds: _int(PreferenceKeys.idleTimeLimit, 300));

  /// Preferencje z nałożoną zmianą (klucz z wartością null jest usuwany).
  UserPreferences merge(Json changes) {
    if (changes.isEmpty) return this;
    final next = {...raw};
    for (final MapEntry(:key, :value) in changes.entries) {
      if (value == null) {
        next.remove(key);
      } else {
        next[key] = value;
      }
    }
    return UserPreferences(next);
  }

  @override
  bool operator ==(Object other) =>
      other is UserPreferences && _jsonEquals(other.raw, raw);

  @override
  int get hashCode => Object.hashAllUnordered(
    raw.entries.map((e) => Object.hash(e.key, _jsonHash(e.value))),
  );

  @override
  String toString() => 'UserPreferences(${raw.length} kluczy)';
}

/// Własny status: wybrana obecność i opis.
@immutable
final class OwnStatus {
  const OwnStatus({this.presence = UserPresence.online, this.text = ''});

  final UserPresence presence;

  /// Opis statusu; pusty, gdy go nie ma.
  final String text;

  OwnStatus copyWith({UserPresence? presence, String? text}) =>
      OwnStatus(presence: presence ?? this.presence, text: text ?? this.text);

  @override
  bool operator ==(Object other) =>
      other is OwnStatus && other.presence == presence && other.text == text;

  @override
  int get hashCode => Object.hash(presence, text);

  @override
  String toString() => 'OwnStatus($presence, "$text")';
}

bool _jsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map<String, Object?> && b is Map<String, Object?>) {
    if (a.length != b.length) return false;
    for (final MapEntry(:key, :value) in a.entries) {
      if (!b.containsKey(key) || !_jsonEquals(value, b[key])) return false;
    }
    return true;
  }
  if (a is List<Object?> && b is List<Object?>) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

int _jsonHash(Object? value) => switch (value) {
  final Map<String, Object?> map => Object.hashAllUnordered(
    map.entries.map((e) => Object.hash(e.key, _jsonHash(e.value))),
  ),
  final List<Object?> list => Object.hashAll(list.map(_jsonHash)),
  _ => value.hashCode,
};
