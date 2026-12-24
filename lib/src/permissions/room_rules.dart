import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Powód, dla którego w pokoju nie można pisać. Kolejność wartości to pierwszeństwo:
/// gdy powodów jest kilka, pokazujemy pierwszy.
enum WriteBlock {
  /// Pokój opuszczony: to tylko historia zostawiona na urządzeniu (ARC-09).
  left,

  /// Pokój zarchiwizowany.
  archived,

  /// Zablokowałem rozmówcę w rozmowie bezpośredniej (`blocker`).
  blockedByMe,

  /// Rozmówca zablokował mnie (`blocked`).
  blockedByOther,

  /// Pokój tylko do odczytu (`ro`), a ja nie mam uprawnienia `post-readonly` ani nie
  /// jestem na liście `unmuted`.
  readOnly,

  /// Jestem wyciszony w pokoju (`muted`).
  muted,
}

/// Uprawnienia operacji na wiadomościach (zadanie f3-watki).
abstract final class MessagePermissionIds {
  static const pinMessage = 'pin-message';
  static const startDiscussion = 'start-discussion';
  static const startDiscussionOtherUser = 'start-discussion-other-user';
}

/// Ustawienia serwera dotyczące edycji, usuwania i innych operacji na wiadomościach.
@immutable
final class MessageEditSettings {
  const MessageEditSettings({
    this.allowEditing = true,
    this.editBlock = Duration.zero,
    this.allowDeleting = true,
    this.deleteBlock = Duration.zero,
    this.allowPinning = true,
    this.allowStarring = true,
    this.threadsEnabled = true,
    this.discussionEnabled = true,
  });

  /// Domyślne wartości serwera tam, gdzie ustawienia nie przyszły.
  factory MessageEditSettings.from(ServerSettings settings) =>
      MessageEditSettings(
        allowEditing: settings.flag('Message_AllowEditing', orElse: true),
        editBlock: Duration(
          minutes: settings.integer('Message_AllowEditing_BlockEditInMinutes'),
        ),
        allowDeleting: settings.flag('Message_AllowDeleting', orElse: true),
        deleteBlock: Duration(
          minutes: settings.integer(
            'Message_AllowDeleting_BlockDeleteInMinutes',
          ),
        ),
        allowPinning: settings.flag('Message_AllowPinning', orElse: true),
        allowStarring: settings.flag('Message_AllowStarring', orElse: true),
        threadsEnabled: settings.flag('Threads_enabled', orElse: true),
        discussionEnabled: settings.flag('Discussion_enabled', orElse: true),
      );

  /// `Message_AllowEditing`.
  final bool allowEditing;

  /// `Message_AllowEditing_BlockEditInMinutes`; zero oznacza brak limitu.
  final Duration editBlock;

  /// `Message_AllowDeleting`.
  final bool allowDeleting;

  /// `Message_AllowDeleting_BlockDeleteInMinutes`; zero oznacza brak limitu.
  final Duration deleteBlock;

  /// `Message_AllowPinning`.
  final bool allowPinning;

  /// `Message_AllowStarring`.
  final bool allowStarring;

  /// `Threads_enabled`.
  final bool threadsEnabled;

  /// `Discussion_enabled`.
  final bool discussionEnabled;

  @override
  bool operator ==(Object other) =>
      other is MessageEditSettings &&
      other.allowEditing == allowEditing &&
      other.editBlock == editBlock &&
      other.allowDeleting == allowDeleting &&
      other.deleteBlock == deleteBlock &&
      other.allowPinning == allowPinning &&
      other.allowStarring == allowStarring &&
      other.threadsEnabled == threadsEnabled &&
      other.discussionEnabled == discussionEnabled;

  @override
  int get hashCode => Object.hash(
    allowEditing,
    editBlock,
    allowDeleting,
    deleteBlock,
    allowPinning,
    allowStarring,
    threadsEnabled,
    discussionEnabled,
  );

  @override
  String toString() =>
      'MessageEditSettings(edit: $allowEditing/$editBlock, '
      'delete: $allowDeleting/$deleteBlock, pin: $allowPinning, '
      'star: $allowStarring, threads: $threadsEnabled, '
      'discussions: $discussionEnabled)';
}

/// Co wolno zalogowanemu użytkownikowi w jednym pokoju.
///
/// Reguły jak w metodach serwera `updateMessage`, `deleteMessage` i `setReaction`
/// (research/01 §6.2, §7.3; research/03 MSG-07, MSG-08, MSG-22). Czas porównujemy z `now`
/// podanym przez wywołującego, czyli z zegarem wstrzykniętym do cubitu.
@immutable
final class RoomRules {
  const RoomRules({
    required this.me,
    this.entry,
    this.permissions = Permissions.unknown,
    this.settings = const MessageEditSettings(),
    this.leftAt,
    this.leftFromFile = false,
  });

  final Me me;

  /// Chwila opuszczenia pokoju, gdy [entry] to historia opuszczonego pokoju (ARC-09):
  /// wtedy żadna operacja serwera nie jest dostępna.
  final DateTime? leftAt;

  /// Historia z pliku, w którym pokój był dołączony: [leftAt] to chwila zapisu pliku.
  final bool leftFromFile;

  bool get isLeft => leftAt != null;

  /// Subskrypcja i pokój; brak oznacza, że nic nie wiadomo o pokoju.
  final RoomEntry? entry;
  final Permissions permissions;
  final MessageEditSettings settings;

  RoomRules copyWithEntry(
    RoomEntry? entry, {
    DateTime? leftAt,
    bool leftFromFile = false,
  }) => RoomRules(
    me: me,
    entry: entry,
    permissions: permissions,
    settings: settings,
    leftAt: leftAt,
    leftFromFile: leftFromFile,
  );

  RoomRules copyWithPermissions(Permissions permissions) => RoomRules(
    me: me,
    entry: entry,
    permissions: permissions,
    settings: settings,
    leftAt: leftAt,
    leftFromFile: leftFromFile,
  );

  RoomRules copyWithSettings(MessageEditSettings settings) => RoomRules(
    me: me,
    entry: entry,
    permissions: permissions,
    settings: settings,
    leftAt: leftAt,
    leftFromFile: leftFromFile,
  );

  /// Członek pokoju: pokój znany i nie opuszczony.
  bool get _member => entry != null && !isLeft;

  Room? get _room => entry?.room;
  Subscription? get _subscription => entry?.subscription;

  /// Pokój omnichannel (`l`): web nie pokazuje w nim m.in. przypinania, „nieprzeczytane od
  /// tej”, zgłoszenia ani dyskusji.
  bool get _isOmnichannel =>
      (_room?.type ?? _subscription?.type) == RoomType.omnichannel;

  bool has(String permission) => permissions.has(
    permission,
    userRoles: me.roles,
    roomRoles: _subscription?.roles ?? const [],
  );

  /// Powód, dla którego nie można pisać, albo null, gdy można.
  WriteBlock? get writeBlock {
    final room = _room;
    final subscription = _subscription;
    if (isLeft) return WriteBlock.left;
    if ((room?.archived ?? false) || (subscription?.archived ?? false)) {
      return WriteBlock.archived;
    }
    if (subscription?.blocker ?? false) return WriteBlock.blockedByMe;
    if (subscription?.blocked ?? false) return WriteBlock.blockedByOther;
    if (room == null) return null;
    if (room.readOnly &&
        !room.unmuted.contains(me.username) &&
        !has(PermissionIds.postReadonly)) {
      return WriteBlock.readOnly;
    }
    if (room.muted.contains(me.username)) return WriteBlock.muted;
    return null;
  }

  bool get canPost => writeBlock == null;

  bool _isOwn(Message message) => message.author.id == me.id;

  /// Wiadomość, na której można wykonywać operacje serwera: wysłana i nie systemowa.
  static bool _isRegular(Message message) =>
      message.delivery == DeliveryStatus.sent && !message.isSystem;

  bool _withinLimit(Message message, Duration block, DateTime now) =>
      block <= Duration.zero ||
      has(PermissionIds.bypassTimeLimit) ||
      now.difference(message.ts) < block;

  /// Edycja: `edit-message` albo własna wiadomość przy `Message_AllowEditing`, w limicie czasu
  /// (chyba że `bypass-time-limit-edit-and-delete`). W pokoju, w którym nie można pisać, nie.
  bool canEdit(Message message, DateTime now) {
    if (!_isRegular(message) || !canPost) return false;
    if (!has(PermissionIds.editMessage) &&
        !(settings.allowEditing && _isOwn(message))) {
      return false;
    }
    return _withinLimit(message, settings.editBlock, now);
  }

  /// Usunięcie z serwera: `delete-message` albo własna z `delete-own-message` przy
  /// `Message_AllowDeleting`, w limicie czasu. `force-delete-message` omija ustawienie i limit.
  /// Nieudaną wysyłkę można zawsze usunąć z urządzenia, patrz [canDiscard].
  bool canDelete(Message message, DateTime now) {
    if (!_isRegular(message) || !canPost) return false;
    if (has(PermissionIds.forceDeleteMessage)) return true;
    if (!has(PermissionIds.deleteMessage) &&
        !(settings.allowDeleting &&
            _isOwn(message) &&
            has(PermissionIds.deleteOwnMessage))) {
      return false;
    }
    return _withinLimit(message, settings.deleteBlock, now);
  }

  /// Ponowienie i porzucenie dotyczą tylko własnych nieudanych wysyłek.
  bool canRetry(Message message) =>
      message.delivery == DeliveryStatus.failed && _isOwn(message);

  bool canDiscard(Message message) => canRetry(message);

  /// Reakcja: wiadomość wysłana, pokój nie zarchiwizowany ani zablokowany, użytkownik nie
  /// wyciszony. W pokoju tylko do odczytu, gdy pozwala na reakcje albo mam `post-readonly`.
  bool canReact(Message message) {
    if (!_isRegular(message)) return false;
    final room = _room;
    if (room != null && room.muted.contains(me.username)) return false;
    return switch (writeBlock) {
      null => true,
      WriteBlock.readOnly => room?.reactWhenReadOnly ?? false,
      _ => false,
    };
  }

  /// Przypięcie i odpięcie: `Message_AllowPinning` i `pin-message` (serwer: `pinMessage`,
  /// odmowa 403 `error-action-not-allowed`), członek pokoju spoza omnichannel (jak web).
  /// Przypięcie tylko w pokoju, do którego można pisać. Odpięcie zawsze: serwer nie sprawdza
  /// archiwum ani trybu tylko do odczytu, a web pokazuje „Odepnij” także w archiwum.
  bool canPin(Message message) =>
      _isRegular(message) &&
      _member &&
      !_isOmnichannel &&
      (message.pinned || canPost) &&
      settings.allowPinning &&
      has(MessagePermissionIds.pinMessage);

  /// Gwiazdka: `Message_AllowStarring`, dowolny członek pokoju.
  bool canStar(Message message) =>
      _isRegular(message) && settings.allowStarring && _member;

  /// Nieprzeczytane od wiadomości: tylko cudza (serwer odrzuca własne), członek pokoju spoza
  /// omnichannel (jak web). Serwer przestawia znacznik przeczytania głównej osi pokoju, więc
  /// odpowiedź w wątku tylko wtedy, gdy jest też na kanale (`tshow`).
  bool canMarkUnread(Message message) =>
      _isRegular(message) &&
      !_isOwn(message) &&
      _member &&
      !_isOmnichannel &&
      (message.threadId == null || message.showInChannel);

  /// Zgłoszenie: cudza wiadomość, członek pokoju spoza omnichannel (jak web).
  bool canReport(Message message) =>
      _isRegular(message) && !_isOwn(message) && _member && !_isOmnichannel;

  /// Odpowiedź w wątku: `Threads_enabled` i można pisać. Dla odpowiedzi (np. pokazanej na
  /// kanale) też: ekran otwiera wtedy wątek `message.threadId ?? message.id` (serwer i tak
  /// przypina odpowiedź na odpowiedź do pierwotnego wątku).
  bool canReplyInThread(Message message) =>
      _isRegular(message) && canPost && settings.threadsEnabled;

  /// Nowa dyskusja w pokoju: `Discussion_enabled` i `start-discussion` albo
  /// `start-discussion-other-user`; nie w samej dyskusji, w zarchiwizowanym pokoju ani w
  /// omnichannel. Pokój musi być wczytany: inaczej nie wiadomo, czy to nie dyskusja.
  bool get canStartDiscussion =>
      settings.discussionEnabled &&
      _room != null &&
      !_isOmnichannel &&
      canPost &&
      _room?.parentRoomId == null &&
      (has(MessagePermissionIds.startDiscussion) ||
          has(MessagePermissionIds.startDiscussionOtherUser));

  /// Dyskusja z wiadomości: jak [canStartDiscussion], dla zwykłej wiadomości spoza wątku.
  bool canStartDiscussionFrom(Message message) =>
      _isRegular(message) && message.threadId == null && canStartDiscussion;

  /// Cytat, przekazanie i link do wiadomości: każda wysłana, nie systemowa.
  bool canQuote(Message message) => _isRegular(message);

  @override
  bool operator ==(Object other) =>
      other is RoomRules &&
      other.me == me &&
      other.entry == entry &&
      other.permissions == permissions &&
      other.settings == settings &&
      other.leftAt == leftAt &&
      other.leftFromFile == leftFromFile;

  @override
  int get hashCode =>
      Object.hash(me, entry, permissions, settings, leftAt, leftFromFile);

  @override
  String toString() => 'RoomRules(${entry?.rid}, $permissions, $settings)';
}
