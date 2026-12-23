import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/json.dart';

/// Komenda z `commands.list` (Rocket.Chat 9.1.2, `SlashCommand` bez funkcji).
///
/// [description] i [params] to zwykle klucze tłumaczeń serwera (np. `Slash_Topic_Description`,
/// `your_message_optional`), czasem gotowy tekst (komendy aplikacji, np. `Join xmpp rooms`).
@immutable
final class SlashCommand {
  const SlashCommand({
    required this.command,
    this.params = '',
    this.description = '',
    this.permissions = const [],
    this.clientOnly = false,
    this.providesPreview = false,
    this.appId,
  });

  /// Pozycja z odpowiedzi serwera. `permission` bywa napisem albo listą.
  factory SlashCommand.fromJson(Json json) {
    final permission = json['permission'];
    return SlashCommand(
      command: json['command']! as String,
      params: json['params'] as String? ?? '',
      description: json['description'] as String? ?? '',
      permissions: switch (permission) {
        final String one when one.isNotEmpty => [one],
        final List<Object?> many => List.unmodifiable(many.whereType<String>()),
        _ => const [],
      },
      clientOnly: json['clientOnly'] == true,
      providesPreview: json['providesPreview'] == true,
      appId: json['appId'] as String?,
    );
  }

  /// Nazwa bez ukośnika, np. `topic`.
  final String command;
  final String params;
  final String description;

  /// Wystarczy jedno z uprawnień (`hasAtLeastOnePermission`); pusta lista: dla każdego.
  final List<String> permissions;

  /// Komenda wykonywana przez klienta, nie przez `commands.run` (np. `shrug`).
  final bool clientOnly;

  /// Komenda ma podgląd wyników (`commands.preview`), np. wyszukiwarka GIF z aplikacji.
  final bool providesPreview;

  /// Aplikacja, która dodała komendę (potrzebna do `triggerId` i interakcji UiKit).
  final String? appId;

  SlashCommand copyWith({
    String? params,
    String? description,
    List<String>? permissions,
    bool? clientOnly,
  }) => SlashCommand(
    command: command,
    params: params ?? this.params,
    description: description ?? this.description,
    permissions: permissions ?? this.permissions,
    clientOnly: clientOnly ?? this.clientOnly,
    providesPreview: providesPreview,
    appId: appId,
  );

  @override
  bool operator ==(Object other) =>
      other is SlashCommand &&
      other.command == command &&
      other.params == params &&
      other.description == description &&
      _sameStrings(other.permissions, permissions) &&
      other.clientOnly == clientOnly &&
      other.providesPreview == providesPreview &&
      other.appId == appId;

  @override
  int get hashCode => Object.hash(
    command,
    params,
    description,
    Object.hashAll(permissions),
    clientOnly,
    providesPreview,
    appId,
  );

  @override
  String toString() => 'SlashCommand(/$command)';
}

/// Strona `commands.list`.
///
/// `appsLoaded` fałsz: serwer jeszcze ładuje aplikacje i lista może być niepełna; klient web
/// ponawia wtedy pobranie.
typedef SlashCommandPage = ({
  List<SlashCommand> commands,
  int total,
  bool appsLoaded,
});

/// Rodzaj pozycji podglądu komendy.
enum CommandPreviewType { image, video, audio, text, other }

/// Pozycja podglądu (`SlashCommandPreviewItem`): [value] to adres obrazu, filmu, dźwięku
/// albo tekst.
@immutable
final class CommandPreviewItem {
  const CommandPreviewItem({
    required this.id,
    required this.type,
    required this.value,
  });

  factory CommandPreviewItem.fromJson(Json json) => CommandPreviewItem(
    id: json['id']! as String,
    type: CommandPreviewType.values.firstWhere(
      (type) => type.name == json['type'],
      orElse: () => CommandPreviewType.other,
    ),
    value: json['value'] as String? ?? '',
  );

  final String id;
  final CommandPreviewType type;
  final String value;

  Json toJson() => {'id': id, 'type': type.name, 'value': value};

  @override
  bool operator ==(Object other) =>
      other is CommandPreviewItem &&
      other.id == id &&
      other.type == type &&
      other.value == value;

  @override
  int get hashCode => Object.hash(id, type, value);

  @override
  String toString() => 'CommandPreviewItem($id, ${type.name})';
}

/// Podgląd z `commands.preview`: tytuł (klucz tłumaczenia aplikacji) i pozycje.
@immutable
final class CommandPreview {
  const CommandPreview({required this.i18nTitle, required this.items});

  factory CommandPreview.fromJson(Json json) => CommandPreview(
    i18nTitle: json['i18nTitle'] as String? ?? '',
    items: List.unmodifiable([
      for (final item in (json['items'] as List<Object?>?) ?? const [])
        if (item is Json && item['id'] is String)
          CommandPreviewItem.fromJson(item),
    ]),
  );

  final String i18nTitle;
  final List<CommandPreviewItem> items;

  @override
  bool operator ==(Object other) =>
      other is CommandPreview &&
      other.i18nTitle == i18nTitle &&
      _sameItems(other.items, items);

  @override
  int get hashCode => Object.hash(i18nTitle, Object.hashAll(items));

  @override
  String toString() => 'CommandPreview($i18nTitle, ${items.length})';
}

/// Wywołanie komendy (`commands.run` i `POST commands.preview`).
@immutable
final class SlashCommandCall {
  const SlashCommandCall({
    required this.command,
    required this.roomId,
    this.params = '',
    this.threadId,
    this.triggerId,
  });

  final String command;

  /// Reszta pierwszej linii po nazwie komendy, z wiodącą spacją jak w kliencie web.
  final String params;
  final String roomId;

  /// Wątek, w którym wpisano komendę (`tmid`).
  final String? threadId;

  /// Identyfikator wywołania dla komend aplikacji: odpowiedź UiKit z tym samym `triggerId`
  /// (np. otwarcie okna) należy do tego wywołania.
  final String? triggerId;

  Json toJson() => {
    'command': command,
    'params': params,
    'roomId': roomId,
    'tmid': ?threadId,
    'triggerId': ?triggerId,
  };

  @override
  bool operator ==(Object other) =>
      other is SlashCommandCall &&
      other.command == command &&
      other.params == params &&
      other.roomId == roomId &&
      other.threadId == threadId &&
      other.triggerId == triggerId;

  @override
  int get hashCode => Object.hash(command, params, roomId, threadId, triggerId);

  @override
  String toString() => 'SlashCommandCall(/$command, $roomId, $threadId)';
}

/// Komunikaty błędów `commands.run` i `commands.preview` z serwera 9.1.2 (bez kodu błędu).
abstract final class CommandErrorMessages {
  /// Nieznana albo wyłączona komenda.
  static const notFound =
      'The command provided does not exist (or is disabled).';

  /// `tmid` wskazuje wiadomość spoza pokoju albo nieistniejącą.
  static const invalidThread = 'Invalid thread.';
}

bool _sameStrings(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameItems(List<CommandPreviewItem> a, List<CommandPreviewItem> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
