import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/commands/slash_commands.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/uikit/uikit_triggers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/md.dart' show closeUnclosedCodeBlock;
import 'package:rc_core/rc_core.dart';

/// Czy użytkownik ma choć jedno z uprawnień w bieżącym pokoju (`hasAtLeastOnePermission`).
typedef CommandPermissionCheck = bool Function(List<String> permissions);

enum CommandsListStatus { loading, ready, failed }

enum CommandPreviewStatus { loading, ready, failed }

/// Podgląd wyników komendy dla bieżącego tekstu pola.
@immutable
final class CommandPreviewState {
  const CommandPreviewState({
    required this.command,
    required this.params,
    this.status = CommandPreviewStatus.loading,
    this.preview,
    this.failure,
  });

  final String command;
  final String params;
  final CommandPreviewStatus status;

  /// Null przy [CommandPreviewStatus.ready]: komenda nie ma nic do pokazania.
  final CommandPreview? preview;
  final Failure? failure;

  @override
  bool operator ==(Object other) =>
      other is CommandPreviewState &&
      other.command == command &&
      other.params == params &&
      other.status == status &&
      other.preview == preview &&
      other.failure == failure;

  @override
  int get hashCode => Object.hash(command, params, status, preview, failure);

  @override
  String toString() =>
      'CommandPreviewState(/$command, "$params", $status, $preview)';
}

@immutable
final class CommandsState {
  const CommandsState({
    this.status = CommandsListStatus.loading,
    this.commands = const [],
    this.filter,
    this.suggestions = const [],
    this.preview,
    this.ephemeral = const [],
    this.running = false,
    this.enabled = true,
  });

  final CommandsListStatus status;

  /// Wszystkie komendy (wbudowane i z serwera), alfabetycznie, bez filtra uprawnień.
  final List<SlashCommand> commands;

  /// Wpisany początek nazwy komendy; null: lista podpowiedzi ukryta.
  final String? filter;

  /// Podpowiedzi dla [filter]: z uprawnieniami, alfabetycznie, najwyżej 11.
  final List<SlashCommand> suggestions;

  /// Podgląd wyników komendy z podglądem (np. GIF-y z aplikacji).
  final CommandPreviewState? preview;

  /// Wiadomości widoczne tylko dla mnie w tym pokoju: komunikaty klienta o komendach
  /// i odpowiedzi serwera (`EphemeralMessageReceived`), od najstarszej. Ekran wplata je w oś
  /// i pozwala zamknąć ([CommandsCubit.dismissEphemeral]).
  final List<Message> ephemeral;

  /// Trwa wykonywanie komendy aplikacji (wskaźnik zajętości jak `notifyBusy` w web).
  final bool running;

  /// Komendy dostępne w tym pokoju (w pokoju E2E tylko, gdy serwer pozwala na wiadomości
  /// nieszyfrowane).
  final bool enabled;

  CommandsState copyWith({
    CommandsListStatus? status,
    List<SlashCommand>? commands,
    String? Function()? filter,
    List<SlashCommand>? suggestions,
    CommandPreviewState? Function()? preview,
    List<Message>? ephemeral,
    bool? running,
    bool? enabled,
  }) => CommandsState(
    status: status ?? this.status,
    commands: commands ?? this.commands,
    filter: filter == null ? this.filter : filter(),
    suggestions: suggestions ?? this.suggestions,
    preview: preview == null ? this.preview : preview(),
    ephemeral: ephemeral ?? this.ephemeral,
    running: running ?? this.running,
    enabled: enabled ?? this.enabled,
  );

  @override
  bool operator ==(Object other) =>
      other is CommandsState &&
      other.status == status &&
      listEquals(other.commands, commands) &&
      other.filter == filter &&
      listEquals(other.suggestions, suggestions) &&
      other.preview == preview &&
      listEquals(other.ephemeral, ephemeral) &&
      other.running == running &&
      other.enabled == enabled;

  @override
  int get hashCode => Object.hash(
    status,
    Object.hashAll(commands),
    filter,
    Object.hashAll(suggestions),
    preview,
    Object.hashAll(ephemeral),
    running,
    enabled,
  );

  @override
  String toString() =>
      'CommandsState($status, ${commands.length} komend, filtr: $filter, '
      'podpowiedzi: ${suggestions.length}, $preview, '
      'efemeryczne: ${ephemeral.length}, running: $running)';
}

/// Co ekran ma zrobić po [CommandsCubit.submit].
@immutable
sealed class CommandOutcome {
  const CommandOutcome();
}

/// To nie komenda (albo komendy wyłączone, albo serwer przyjmuje nieznane komendy jako
/// tekst): wysłać tekst jak zwykłą wiadomość.
final class CommandNotHandled extends CommandOutcome {
  const CommandNotHandled();

  @override
  bool operator ==(Object other) => other is CommandNotHandled;

  @override
  int get hashCode => (CommandNotHandled).hashCode;

  @override
  String toString() => 'CommandNotHandled()';
}

/// Komenda obsłużona (wykonana albo odrzucona z komunikatem efemerycznym): wyczyścić pole.
final class CommandHandled extends CommandOutcome {
  const CommandHandled({this.restoreText});

  /// Tekst do wstawienia z powrotem w pole, gdy komenda na pewno się nie wykonała (nieznana,
  /// bez uprawnienia, odrzucona przez serwer), żeby wpisany tekst nie przepadł. Ekran wstawia
  /// go tylko, gdy pole jest wciąż puste (użytkownik mógł w tym czasie pisać dalej). Null po
  /// wykonaniu i po błędzie sieci (wynik niepewny: ponowny Enter mógłby wykonać komendę drugi
  /// raz).
  final String? restoreText;

  @override
  bool operator ==(Object other) =>
      other is CommandHandled && other.restoreText == restoreText;

  @override
  int get hashCode => Object.hash(CommandHandled, restoreText);

  @override
  String toString() =>
      restoreText == null ? 'CommandHandled()' : 'CommandHandled($restoreText)';
}

/// Komenda klienta ([ClientCommandSend], [ClientCommandOpenRoom]): wyczyścić pole i wykonać.
/// Wiadomość wysyła się zwykłą ścieżką wysyłki (z wątkiem, jeśli pole jest w wątku).
final class CommandClientAction extends CommandOutcome {
  const CommandClientAction(this.action);

  final ClientCommandAction action;

  @override
  bool operator ==(Object other) =>
      other is CommandClientAction && other.action == action;

  @override
  int get hashCode => action.hashCode;

  @override
  String toString() => 'CommandClientAction($action)';
}

/// Komendy slash w polu pisania jednego pokoju (albo wątku): lista i podpowiedzi, podgląd,
/// wykonanie i wiadomości efemeryczne (CMP-10).
///
/// Zachowanie jak w kliencie web 9.1.2: podpowiedzi, gdy pole zaczyna się od `/` i nazwy bez
/// spacji; komenda nieznana daje komunikat „Brak komendy” (albo, przy
/// `Message_AllowUnrecognizedSlashCommand`, zwykłą wiadomość); brak uprawnienia i błąd
/// serwera też dają komunikat efemeryczny. Komendy klienta (`/shrug`, `/open`…) wracają
/// jako [CommandClientAction], pozostałe idą do `commands.run` z `tmid` wątku.
///
/// Podgląd (`commands.preview`) pobiera się po [debounce] od ostatniej zmiany tekstu;
/// odpowiedzi na wcześniejszy tekst są odrzucane. Listę komend [load] pobiera stronami
/// i ponawia, dopóki serwer nie załaduje aplikacji (`appsLoaded`).
class CommandsCubit extends Cubit<CommandsState> {
  CommandsCubit({
    required this._api,
    required this.roomId,
    required this.texts,
    this.threadId,
    CommandPermissionCheck? hasPermission,
    this.allowUnrecognized = false,
    bool enabled = true,
    Stream<RealtimeEvent>? events,
    this._triggers,
    this._clock = const SystemRoomClock(),
    this.debounce = const Duration(milliseconds: 300),
    String Function()? newId,
  }) : _hasPermission = hasPermission ?? _allowAll,
       _newId = newId ?? newRcId,
       super(
         CommandsState(commands: mergeCommands(const []), enabled: enabled),
       ) {
    _events = events?.listen((event) {
      // Pole wątku bierze tylko wiadomości z jego `tmid`, pole pokoju tylko bez wątku: oś
      // pokoju, jak w oryginale, nie pokazuje wiadomości wątków.
      if (event is EphemeralMessageReceived &&
          event.message.rid == roomId &&
          event.message.threadId == threadId &&
          !_closing) {
        _addEphemeral(event.message);
      }
    });
  }

  static bool _allowAll(List<String> _) => true;

  final RcCommandsApi _api;
  final String roomId;

  /// Wątek, w którym jest pole pisania (`tmid` dla `commands.run`).
  final String? threadId;

  /// Teksty komunikatów w języku interfejsu (ekran zmienia je razem z językiem).
  CommandTexts texts;
  final CommandPermissionCheck _hasPermission;

  /// Ustawienie serwera `Message_AllowUnrecognizedSlashCommand` (ekran zmienia je razem
  /// z ustawieniami).
  bool allowUnrecognized;
  final UiKitTriggers? _triggers;
  final RoomClock _clock;
  final String Function() _newId;

  /// Opóźnienie pobrania podglądu po ostatniej zmianie tekstu.
  final Duration debounce;

  StreamSubscription<RealtimeEvent>? _events;
  Timer? _previewTimer;
  Timer? _retryTimer;
  var _previewGeneration = 0;
  var _loadGeneration = 0;
  var _retries = 0;
  String _text = '';
  bool _closing = false;

  /// Komendy (nazwa i parametry) wysłane do serwera, na które czekamy.
  final _inFlight = <String>{};

  /// Najwięcej podpowiedzi (jak lista web).
  static const maxSuggestions = 11;

  /// Pobiera listę komend z serwera (wszystkie strony). Do tego czasu działają komendy
  /// wbudowane.
  Future<void> load() async {
    final generation = ++_loadGeneration;
    _retryTimer?.cancel();
    if (state.status != CommandsListStatus.ready) {
      emit(state.copyWith(status: CommandsListStatus.loading));
    }
    try {
      final all = <SlashCommand>[];
      var appsLoaded = true;
      while (true) {
        final page = await _api.commands(offset: all.length);
        if (_closing || generation != _loadGeneration) return;
        appsLoaded = page.appsLoaded;
        if (!appsLoaded) break;
        all.addAll(page.commands);
        if (page.commands.isEmpty || all.length >= page.total) break;
      }
      if (!appsLoaded) {
        _scheduleRetry();
        return;
      }
      _retries = 0;
      _publish(commands: mergeCommands(all), status: CommandsListStatus.ready);
    } on RcException {
      if (_closing || generation != _loadGeneration) return;
      emit(state.copyWith(status: CommandsListStatus.failed));
      _scheduleRetry();
    }
  }

  /// Ponowienie z rosnącym odstępem (do 30 s), jak `retryDelay` klienta web.
  void _scheduleRetry() {
    final delay = Duration(
      milliseconds: math.min(1000 * math.pow(2, _retries).toInt(), 30000),
    );
    _retries++;
    _retryTimer = _clock.timer(delay, () => unawaited(load()));
  }

  /// Nowy tekst pola do kursora: podpowiedzi od razu, podgląd po [debounce].
  void textChanged(String textBeforeCursor) {
    if (_text == textBeforeCursor) return;
    _text = textBeforeCursor;
    _publish();
    _updatePreview();
  }

  /// Tekst pola po wybraniu podpowiedzi (nazwa i spacja, jak `suffix: ' '` w web).
  String complete(SlashCommand command) => '/${command.command} ';

  void _updatePreview() {
    final input = state.enabled ? previewInput(_text) : null;
    final command = input == null ? null : _find(input.command);
    final current = state.preview;
    if (input == null ||
        command == null ||
        !command.providesPreview ||
        !_allowed(command)) {
      _previewTimer?.cancel();
      _previewGeneration++;
      if (current != null) emit(state.copyWith(preview: () => null));
      return;
    }
    if (current != null &&
        current.command == input.command &&
        current.params == input.params) {
      return;
    }
    _previewTimer?.cancel();
    final generation = ++_previewGeneration;
    emit(
      state.copyWith(
        preview: () => CommandPreviewState(
          command: input.command,
          params: input.params,
          preview: current?.command == input.command ? current?.preview : null,
        ),
      ),
    );
    _previewTimer = _clock.timer(
      debounce,
      () => unawaited(_fetchPreview(generation, input)),
    );
  }

  Future<void> _fetchPreview(int generation, SlashCommandInput input) async {
    try {
      final preview = await _api.commandPreview(
        input.command,
        input.params,
        roomId,
      );
      if (_closing || generation != _previewGeneration) return;
      emit(
        state.copyWith(
          preview: () => CommandPreviewState(
            command: input.command,
            params: input.params,
            status: CommandPreviewStatus.ready,
            preview: preview,
          ),
        ),
      );
    } on RcException catch (error) {
      if (_closing || generation != _previewGeneration) return;
      emit(
        state.copyWith(
          preview: () => CommandPreviewState(
            command: input.command,
            params: input.params,
            status: CommandPreviewStatus.failed,
            failure: Failure.fromRc(error),
          ),
        ),
      );
    }
  }

  /// Wysyłany tekst: komenda albo zwykła wiadomość ([CommandNotHandled]). Nie wywoływać przy
  /// edycji istniejącej wiadomości (edycja nie wykonuje komend).
  Future<CommandOutcome> submit(String text) async {
    if (!state.enabled || _closing) return const CommandNotHandled();
    final input = parseSlashCommand(closeUnclosedCodeBlock(text.trim()));
    if (input == null) return const CommandNotHandled();
    // Zanim lista komend przyjdzie (albo gdy się nie udała), klient zna tylko wbudowane:
    // nieznaną nazwę rozstrzyga wtedy serwer, żeby komenda aplikacji nie poszła do pokoju jako
    // tekst ani nie dostała fałszywego „Brak komendy”.
    final known = _find(input.command);
    final listReady = state.status == CommandsListStatus.ready;
    if (known == null && listReady && allowUnrecognized) {
      return const CommandNotHandled();
    }
    _clearInput();
    if (known == null && listReady) {
      _notice(CommandTextKeys.noSuchCommand, input.command);
      return CommandHandled(restoreText: text);
    }
    final command = known ?? SlashCommand(command: input.command);
    if (!_allowed(command)) {
      _notice(CommandTextKeys.noPermission, command.command);
      return CommandHandled(restoreText: text);
    }
    if (command.clientOnly) {
      final action = clientCommandAction(command.command, input.params);
      return action == null
          ? const CommandHandled()
          : CommandClientAction(action);
    }
    // Pole pisania czyści się dopiero po zakończeniu submit: ponowne wysłanie tej samej
    // komendy w tym czasie (drugi Enter) nie może wykonać jej drugi raz.
    final key = '${command.command} ${input.params}';
    if (!_inFlight.add(key)) return const CommandHandled();
    final call = SlashCommandCall(
      command: command.command,
      params: input.params,
      roomId: roomId,
      threadId: threadId,
      triggerId: _triggers?.create(command.appId),
    );
    final app = command.appId != null;
    if (app) emit(state.copyWith(running: true));
    try {
      await _api.runCommand(call);
    } on RcException catch (error) {
      if (_closing) return const CommandHandled();
      if (command.command == 'join' &&
          error is RcApiException &&
          error.code == 'error-user-already-in-room') {
        if (app) emit(state.copyWith(running: false));
        return CommandClientAction(clientCommandAction('open', input.params)!);
      }
      if (known == null &&
          error is RcApiException &&
          error.message.contains(CommandErrorMessages.notFound)) {
        if (allowUnrecognized) return const CommandNotHandled();
        _notice(CommandTextKeys.noSuchCommand, input.command);
        return CommandHandled(restoreText: text);
      }
      // Przy błędzie sieci serwer mógł komendę wykonać (odpowiedź nie dotarła), a komendy nie
      // są idempotentne: użytkownik musi wiedzieć, że wynik jest niepewny.
      if (error is RcNetworkException) {
        _notice(CommandTextKeys.commandUncertain, command.command);
        return const CommandHandled();
      }
      _notice(CommandTextKeys.commandFailed, command.command);
      return CommandHandled(restoreText: text);
    } finally {
      _inFlight.remove(key);
      if (app && !_closing) emit(state.copyWith(running: false));
    }
    return const CommandHandled();
  }

  /// Wybór pozycji podglądu: wykonuje ją aplikacja (`POST commands.preview`). Zwraca
  /// [CommandHandled] (pole do wyczyszczenia) albo [CommandNotHandled], gdy podglądu już nie
  /// ma.
  Future<CommandOutcome> selectPreviewItem(CommandPreviewItem item) async {
    final preview = state.preview;
    if (preview == null || _closing) return const CommandNotHandled();
    final command = _find(preview.command);
    final call = SlashCommandCall(
      command: preview.command,
      params: preview.params,
      roomId: roomId,
      threadId: threadId,
      triggerId: _triggers?.create(command?.appId),
    );
    _clearInput();
    try {
      await _api.runCommandPreview(call, item);
    } on RcException catch (error) {
      if (!_closing) {
        _notice(
          error is RcNetworkException
              ? CommandTextKeys.commandUncertain
              : CommandTextKeys.commandFailed,
          preview.command,
        );
      }
    }
    return const CommandHandled();
  }

  /// Zamyka wiadomość efemeryczną.
  void dismissEphemeral(String id) {
    final rest = [
      for (final message in state.ephemeral)
        if (message.id != id) message,
    ];
    if (rest.length != state.ephemeral.length) {
      emit(state.copyWith(ephemeral: rest));
    }
  }

  /// Zmiana dostępności (np. pokój zaczął być szyfrowany).
  void setEnabled({required bool enabled}) {
    if (enabled == state.enabled) return;
    emit(state.copyWith(enabled: enabled));
    _publish();
    _updatePreview();
  }

  SlashCommand? _find(String name) {
    for (final command in state.commands) {
      if (command.command == name) return command;
    }
    return null;
  }

  bool _allowed(SlashCommand command) =>
      command.permissions.isEmpty || _hasPermission(command.permissions);

  void _clearInput() {
    _text = '';
    _previewTimer?.cancel();
    _previewGeneration++;
    _publish();
    if (state.preview != null) emit(state.copyWith(preview: () => null));
  }

  /// Komunikat klienta jako wiadomość efemeryczna od `rocket.cat` (`warnUnrecognizedSlashCommand`
  /// w web). Nazwa komendy trafia do tekstu w `…`, więc markdown jej nie interpretuje.
  void _notice(String key, String command) {
    final now = _clock.now().toUtc();
    _addEphemeral(
      Message(
        id: _newId(),
        rid: roomId,
        text: texts.translate(key, {'command': command.replaceAll('`', '')}),
        ts: now,
        updatedAt: now,
        author: const UserRef(
          id: 'rocket.cat',
          username: 'rocket.cat',
          name: 'Rocket.Cat',
        ),
        threadId: threadId,
      ),
    );
  }

  void _addEphemeral(Message message) {
    if (state.ephemeral.any((m) => m.id == message.id)) return;
    emit(state.copyWith(ephemeral: [...state.ephemeral, message]));
  }

  void _publish({List<SlashCommand>? commands, CommandsListStatus? status}) {
    final all = commands ?? state.commands;
    final filter = state.enabled ? commandFilter(_text) : null;
    final suggestions = filter == null
        ? const <SlashCommand>[]
        : List<SlashCommand>.unmodifiable(
            all
                .where((c) => c.command.contains(filter) && _allowed(c))
                .take(maxSuggestions),
          );
    emit(
      state.copyWith(
        commands: all,
        status: status,
        filter: () => filter,
        suggestions: suggestions,
      ),
    );
  }

  @override
  Future<void> close() async {
    _closing = true;
    _previewTimer?.cancel();
    _retryTimer?.cancel();
    await _events?.cancel();
    return super.close();
  }
}
