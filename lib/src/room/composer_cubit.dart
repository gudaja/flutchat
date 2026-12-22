import 'dart:async';

import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Szkice pól wiadomości, osobno dla każdego pokoju, w pamięci do końca działania aplikacji.
/// Aplikacja tworzy jeden obiekt na konto i podaje go każdemu [ComposerCubit].
class ComposerDrafts {
  final _drafts = <String, String>{};

  String read(String rid) => _drafts[rid] ?? '';

  void write(String rid, String text) {
    if (text.isEmpty) {
      _drafts.remove(rid);
    } else {
      _drafts[rid] = text;
    }
  }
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
  });

  final String text;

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

  bool get isTooLong => trimmed.length > maxLength;

  bool get canSubmit =>
      block == null && !saving && trimmed.isNotEmpty && !isTooLong;

  ComposerState copyWith({
    String? text,
    Message? Function()? editing,
    bool? saving,
    WriteBlock? Function()? block,
    int? maxLength,
  }) => ComposerState(
    text: text ?? this.text,
    editing: editing != null ? editing() : this.editing,
    saving: saving ?? this.saving,
    block: block != null ? block() : this.block,
    maxLength: maxLength ?? this.maxLength,
  );

  @override
  bool operator ==(Object other) =>
      other is ComposerState &&
      other.text == text &&
      other.editing == editing &&
      other.saving == saving &&
      other.block == block &&
      other.maxLength == maxLength;

  @override
  int get hashCode => Object.hash(text, editing, saving, block, maxLength);

  @override
  String toString() =>
      'ComposerState(${text.length} znaków, edycja: ${editing?.id}, '
      'zapis: $saving, blokada: $block, limit: $maxLength)';
}

/// Pole wiadomości pokoju: tekst ze szkicem, wysyłka, tryb edycji i sygnał „pisze…”.
///
/// Co wolno w pokoju i którą wiadomość można edytować, bierze z [RoomCubit] tego pokoju;
/// zapis edycji też idzie przez niego, więc jego błąd trafia do [RoomCubit.failures].
class ComposerCubit extends Cubit<ComposerState> {
  ComposerCubit({
    required RoomCubit room,
    required AccountRepository account,
    required this._realtime,
    required ComposerDrafts drafts,
  }) : _room = room,
       _account = account,
       _drafts = drafts,
       super(
         ComposerState(
           text: drafts.read(room.rid),
           block: room.state.writeBlock,
         ),
       ) {
    _subscriptions.addAll([
      room.stream.listen(_onRoom),
      account.watchSettings().listen(
        (settings) =>
            emit(state.copyWith(maxLength: settings.maxMessageLength)),
        onError: (Object _) {},
      ),
    ]);
  }

  final RoomCubit _room;
  final AccountRepository _account;
  final RcRealtime _realtime;
  final ComposerDrafts _drafts;
  final _subscriptions = <StreamSubscription<Object?>>[];

  /// Tekst nowej wiadomości odłożony na czas edycji.
  String _stashed = '';

  /// Czy wysłaliśmy „pisze…” bez końca.
  bool _typing = false;

  String get _rid => _room.rid;

  void _onRoom(RoomState room) {
    final block = room.writeBlock;
    if (block == state.block) return;
    if (block != null) _setTyping(false);
    emit(state.copyWith(block: () => block));
  }

  void _setTyping(bool typing) {
    // „Pisze…” powtarzamy przy każdej zmianie: połączenie liczy od niej czas bezczynności.
    if (!typing && !_typing) return;
    _typing = typing;
    _realtime.setTyping(_rid, typing: typing);
  }

  /// Zmiana tekstu przez użytkownika.
  void setText(String text) {
    if (text == state.text) return;
    emit(state.copyWith(text: text));
    if (state.isEditing) return;
    _drafts.write(_rid, text);
    _setTyping(state.block == null && text.trim().isNotEmpty);
  }

  /// Wysyła nową wiadomość albo zapisuje edycję.
  Future<ComposerResult> submit() async {
    if (state.saving) return ComposerResult.busy;
    if (state.block != null) return ComposerResult.blocked;
    final text = state.trimmed;
    if (text.isEmpty) return ComposerResult.empty;
    if (state.isTooLong) return ComposerResult.tooLong;
    final editing = state.editing;
    return editing == null ? _send(text) : _saveEdit(editing, text);
  }

  Future<ComposerResult> _send(String text) async {
    final typed = state.text;
    emit(state.copyWith(text: ''));
    _drafts.write(_rid, '');
    _setTyping(false);
    try {
      await _account.messages.send(_rid, text);
      return ComposerResult.sent;
    } on RcException catch (error) {
      debugPrint('Wysyłka: ${error.runtimeType}');
      // Tekst wraca do pola, jeśli użytkownik w tym czasie nie zaczął nowego.
      if (!isClosed && state.text.isEmpty && !state.isEditing) {
        emit(state.copyWith(text: typed));
        _drafts.write(_rid, typed);
      }
      return ComposerResult.failed;
    }
  }

  Future<ComposerResult> _saveEdit(Message editing, String text) async {
    if (text == editing.text) {
      _finishEditing();
      return ComposerResult.edited;
    }
    emit(state.copyWith(saving: true));
    final saved = await _room.edit(editing.id, text);
    // Użytkownik mógł w tym czasie anulować edycję albo zacząć inną.
    if (isClosed || state.editing?.id != editing.id) {
      return saved ? ComposerResult.edited : ComposerResult.failed;
    }
    if (saved) {
      _finishEditing();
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
      ),
    );
    _stashed = '';
  }

  @override
  Future<void> close() async {
    _setTyping(false);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
