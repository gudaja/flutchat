import 'dart:async';

import 'package:flutchat/src/message_lists/message_links.dart';
import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/composer/composer_drafts.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

export 'package:flutchat/src/room/composer/composer_drafts.dart'
    show ComposerDrafts, draftKey;

/// Miejsce, do którego pisze [ComposerCubit]: pokój ([RoomCubit]) albo wątek
/// (`ThreadCubit`). Daje to, co pole potrzebuje: blokadę pisania, operacje dozwolone na
/// wiadomości, ostatnią własną do edycji i zapis edycji.
abstract interface class ComposerTarget {
  String get rid;

  /// Wątek, do którego idą wiadomości; null w pokoju.
  String? get threadId;

  WriteBlock? get writeBlock;

  /// Zmiany [writeBlock] (mogą się powtarzać).
  Stream<WriteBlock?> get writeBlockChanges;

  Set<MessageAction> actionsFor(Message message);

  Message? lastEditableOwnMessage();

  Future<bool> edit(String messageId, String text);
}

/// Wynik [ComposerCubit.submit].
enum ComposerResult {
  /// Wiadomość dodana do osi (wysyłka trwa w tle; jej błąd widać na wiadomości).
  sent,

  /// Edycja zapisana albo treść bez zmian (wtedy bez wywołania serwera).
  edited,

  /// Po przycięciu nie ma czego wysłać.
  empty,

  /// Treść dłuższa niż `Message_MaxAllowedSize`.
  tooLong,

  /// W pokoju nie można pisać ([ComposerState.block]).
  blocked,

  /// Trwa zapis edycji.
  busy,

  /// Nie udało się. Tekst zostaje w polu; szczegóły błędu edycji w [RoomCubit.failures].
  failed,
}

@immutable
final class ComposerState {
  const ComposerState({
    this.text = '',
    this.editing,
    this.saving = false,
    this.block,
    this.maxLength = 5000,
    this.showInChannel = false,
    this.quotes = const [],
  });

  final String text;

  /// Odpowiedź w wątku pokazana też na kanale (`tshow`). Tylko w wątku.
  final bool showInChannel;

  /// Linki do cytowanych wiadomości (`MessageLinks.permalink`), wstawiane przed treść.
  final List<String> quotes;

  /// Edytowana wiadomość albo null, gdy pole pisze nową.
  final Message? editing;

  /// Trwa zapis edycji.
  final bool saving;

  /// Powód, dla którego nie można pisać; null, gdy można.
  final WriteBlock? block;

  /// `Message_MaxAllowedSize`, w jednostkach UTF-16 (jak `String.length` i serwer).
  final int maxLength;

  bool get isEditing => editing != null;

  /// Treść, która zostanie wysłana: bez białych znaków na początku i końcu.
  String get trimmed => text.trim();

  /// Serwer liczy całą treść, razem z linkami cytatów (edycja ich nie dokleja).
  bool get isTooLong =>
      (isEditing ? trimmed : quoteText(quotes, trimmed)).length > maxLength;

  /// Jak [ComposerCubit.submit]: sam cytat wystarczy tylko dla nowej wiadomości.
  bool get canSubmit =>
      block == null &&
      !saving &&
      (trimmed.isNotEmpty || (quotes.isNotEmpty && !isEditing)) &&
      !isTooLong;

  ComposerState copyWith({
    String? text,
    Message? Function()? editing,
    bool? saving,
    WriteBlock? Function()? block,
    int? maxLength,
    bool? showInChannel,
    List<String>? quotes,
  }) => ComposerState(
    text: text ?? this.text,
    editing: editing != null ? editing() : this.editing,
    saving: saving ?? this.saving,
    block: block != null ? block() : this.block,
    maxLength: maxLength ?? this.maxLength,
    showInChannel: showInChannel ?? this.showInChannel,
    quotes: quotes ?? this.quotes,
  );

  @override
  bool operator ==(Object other) =>
      other is ComposerState &&
      other.text == text &&
      other.editing == editing &&
      other.saving == saving &&
      other.block == block &&
      other.maxLength == maxLength &&
      other.showInChannel == showInChannel &&
      listEquals(other.quotes, quotes);

  @override
  int get hashCode => Object.hash(
    text,
    editing,
    saving,
    block,
    maxLength,
    showInChannel,
    Object.hashAll(quotes),
  );

  @override
  String toString() =>
      'ComposerState(${text.length} znaków, edycja: ${editing?.id}, '
      'zapis: $saving, blokada: $block, limit: $maxLength)';
}

/// Pole wiadomości pokoju albo wątku: tekst ze szkicem, wysyłka, tryb edycji, cytaty,
/// „pokaż też na kanale” (w wątku) i sygnał „pisze…” (w wątku z `threadId`).
///
/// Co wolno i którą wiadomość można edytować, bierze z [ComposerTarget] ([RoomCubit] albo
/// `ThreadCubit`); zapis edycji też idzie przez niego, więc jego błąd trafia do jego
/// strumienia błędów.
class ComposerCubit extends Cubit<ComposerState> {
  ComposerCubit({
    required ComposerTarget room,
    required AccountRepository account,
    required this._realtime,
    required ComposerDrafts drafts,
  }) : _room = room,
       _account = account,
       _drafts = drafts,
       super(
         ComposerState(
           text: drafts.read(draftKey(room.rid, room.threadId)),
           quotes: drafts.takeQuotes(draftKey(room.rid, room.threadId)),
           block: room.writeBlock,
         ),
       ) {
    // Szkic z bazy albo serwera, jeśli przyszedł po otwarciu pola, a pole jest nietknięte.
    unawaited(
      drafts.ready.then((_) {
        if (isClosed || _touched || state.isEditing || state.text.isNotEmpty) {
          return;
        }
        final text = drafts.read(_draft);
        if (text.isNotEmpty) emit(state.copyWith(text: text));
      }),
    );
    _subscriptions.addAll([
      drafts.quotesAdded.where((key) => key == _draft).listen((_) {
        for (final quote in drafts.takeQuotes(_draft)) {
          addQuote(quote);
        }
      }),
      room.writeBlockChanges.listen(_onBlock),
      account.watchSettings().listen(
        (settings) =>
            emit(state.copyWith(maxLength: settings.maxMessageLength)),
        onError: (Object _) {},
      ),
    ]);
  }

  final ComposerTarget _room;
  final AccountRepository _account;
  final RcRealtime _realtime;
  final ComposerDrafts _drafts;
  final _subscriptions = <StreamSubscription<Object?>>[];

  /// Tekst nowej wiadomości odłożony na czas edycji.
  String _stashed = '';

  /// Użytkownik zmienił już tekst pola.
  bool _touched = false;

  /// Czy wysłaliśmy „pisze…” bez końca.
  bool _typing = false;

  String get _rid => _room.rid;

  String? get _threadId => _room.threadId;

  String get _draft => draftKey(_rid, _threadId);

  void _onBlock(WriteBlock? block) {
    if (block == state.block) return;
    if (block != null) {
      _setTyping(false);
      // Edycja nie czeka na powrót prawa pisania: po nim pole jest zwykłym polem.
      if (state.isEditing && !state.saving) _finishEditing();
    }
    emit(state.copyWith(block: () => block));
  }

  void _setTyping(bool typing) {
    // „Pisze…” powtarzamy przy każdej zmianie: połączenie liczy od niej czas bezczynności.
    if (!typing && !_typing) return;
    _typing = typing;
    _realtime.setTyping(_rid, typing: typing, threadId: _threadId);
  }

  /// Zmiana tekstu przez użytkownika.
  void setText(String text) {
    if (text == state.text) return;
    _touched = true;
    emit(state.copyWith(text: text));
    if (state.isEditing) return;
    _drafts.write(_draft, text);
    _setTyping(state.block == null && text.trim().isNotEmpty);
  }

  /// Wysyła nową wiadomość albo zapisuje edycję.
  Future<ComposerResult> submit() async {
    if (state.saving) return ComposerResult.busy;
    if (state.block != null) return ComposerResult.blocked;
    final text = state.trimmed;
    final editing = state.editing;
    if (text.isEmpty && (editing != null || state.quotes.isEmpty)) {
      return ComposerResult.empty;
    }
    if (state.isTooLong) return ComposerResult.tooLong;
    return editing == null ? _send(text) : _saveEdit(editing, text);
  }

  /// „Pokaż też na kanale” dla odpowiedzi w wątku; w pokoju bez znaczenia.
  void setShowInChannel(bool value) {
    if (_threadId == null || value == state.showInChannel) return;
    emit(state.copyWith(showInChannel: value));
  }

  /// Dodaje cytat (link z `MessageLinks.permalink`); powtórzony link pomija.
  void addQuote(String permalink) {
    if (state.isEditing || state.quotes.contains(permalink)) return;
    emit(state.copyWith(quotes: [...state.quotes, permalink]));
  }

  void removeQuote(String permalink) =>
      emit(state.copyWith(quotes: [...state.quotes]..remove(permalink)));

  Future<ComposerResult> _send(String text) async {
    final typed = state.text;
    final quotes = state.quotes;
    // „Pokaż też na kanale” dotyczy jednej odpowiedzi, jak w Rocket.Chat przy domyślnej
    // preferencji `alsoSendThreadToChannel`.
    final showInChannel = _threadId != null && state.showInChannel;
    emit(state.copyWith(text: '', quotes: const [], showInChannel: false));
    _drafts.write(_draft, '');
    _setTyping(false);
    try {
      await _account.messages.send(
        _rid,
        quoteText(quotes, text),
        threadId: _threadId,
        showInChannel: showInChannel,
      );
      return ComposerResult.sent;
    } on RcException catch (error) {
      debugPrint('Wysyłka: ${error.runtimeType}');
      // Tekst wraca do pola, jeśli użytkownik w tym czasie nie zaczął nowego.
      if (!isClosed && state.text.isEmpty && !state.isEditing) {
        emit(
          state.copyWith(
            text: typed,
            quotes: quotes,
            showInChannel: showInChannel,
          ),
        );
        _drafts.write(_draft, typed);
      }
      return ComposerResult.failed;
    }
  }

  Future<ComposerResult> _saveEdit(Message editing, String text) async {
    if (text == editing.text) {
      _finishEditing();
      return ComposerResult.edited;
    }
    final submitted = state.text;
    emit(state.copyWith(saving: true));
    final saved = await _room.edit(editing.id, text);
    // Użytkownik mógł w tym czasie anulować edycję albo zacząć inną.
    if (isClosed || state.editing?.id != editing.id) {
      return saved ? ComposerResult.edited : ComposerResult.failed;
    }
    if (saved) {
      // Litery wpisane zaraz po Enter należą już do nowej wiadomości.
      final typed = state.text.startsWith(submitted)
          ? state.text.substring(submitted.length)
          : '';
      _finishEditing();
      if (typed.isNotEmpty) setText(state.text + typed);
      return ComposerResult.edited;
    }
    emit(state.copyWith(saving: false));
    return ComposerResult.failed;
  }

  /// Wchodzi w edycję [message]. Fałsz, gdy jej edytować nie wolno albo trwa zapis innej.
  bool startEditing(Message message) {
    if (state.saving ||
        !_room.actionsFor(message).contains(MessageAction.edit)) {
      return false;
    }
    if (!state.isEditing) _stashed = state.text;
    _setTyping(false);
    emit(state.copyWith(text: message.text, editing: () => message));
    return true;
  }

  /// Strzałka w górę: w pustym polu edytuje ostatnią własną wiadomość, którą wolno edytować.
  /// Fałsz, gdy pole nie jest puste albo takiej wiadomości nie ma.
  bool editLast() {
    if (state.isEditing || state.text.isNotEmpty) return false;
    final message = _room.lastEditableOwnMessage();
    return message != null && startEditing(message);
  }

  /// Wychodzi z edycji bez zapisu; wraca tekst nowej wiadomości sprzed edycji.
  void cancelEditing() {
    if (state.isEditing) _finishEditing();
  }

  void _finishEditing() {
    emit(
      ComposerState(
        text: _stashed,
        block: state.block,
        maxLength: state.maxLength,
        showInChannel: state.showInChannel,
        quotes: state.quotes,
      ),
    );
    _stashed = '';
  }

  @override
  Future<void> close() async {
    _setTyping(false);
    _drafts.flush(_draft);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
