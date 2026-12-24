import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app_lock/app_lock_gate.dart';
import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/commands/commands_cubit.dart';
import 'package:flutchat/src/commands/slash_commands.dart';
import 'package:flutchat/src/emoji/emoji_names.dart';
import 'package:flutchat/src/media/capture_recovery.dart';
import 'package:flutchat/src/media/device_camera.dart';
import 'package:flutchat/src/media/device_camera_picker.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/uploads_cubit.dart';
import 'package:flutchat/src/room/composer/attach_menu.dart';
import 'package:flutchat/src/room/composer/commands.dart';
import 'package:flutchat/src/room/composer/emoji_picker.dart';
import 'package:flutchat/src/room/composer/link_dialog.dart';
import 'package:flutchat/src/room/composer/media_picker.dart';
import 'package:flutchat/src/room/composer/quotes.dart';
import 'package:flutchat/src/room/composer/suggestions.dart';
import 'package:flutchat/src/room/composer/uploads.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/text/room_texts.dart';
import 'package:flutchat/src/room/timeline.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/thread/thread_cubit.dart';
import 'package:flutchat/src/uikit/app_action_menus.dart';
import 'package:flutchat/src/voice/record_voice_engine.dart';
import 'package:flutchat/src/voice/voice_recorder_cubit.dart';
import 'package:flutchat/src/voice/voice_recorder_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Stopka pokoju: [RcComposer] spięty z [ComposerCubit], podpowiedzi `@`, `#` i `:`, wybór
/// emoji, cytaty, pliki (wybór, wklejenie, upuszczenie) z paskiem wysyłek i wiersz „pisze…”.
/// Z [commands] także komendy slash: lista nad polem, podgląd wyników i wykonanie przed
/// wysłaniem (edycja wiadomości komend nie wykonuje). Mikrofon nagrywa wiadomość głosową
/// w miejscu pola (odrzuć, czas, zakończ i wyślij); plik idzie zwykłą kolejką wysyłek.
/// Nagrywanie kończy się razem z polem (inny pokój, wątek, konto, zamknięty ekran).
///
/// Wymaga [ComposerCubit] i [RoomCubit] tego pokoju w kontekście. Tekst trzyma kontroler
/// pola; do cubitu idzie każda zmiana tekstu, a z cubitu do pola tylko tekst inny niż w polu
/// (szkic, wysłanie, edycja), więc kursor zostaje na miejscu i nie ma pętli. Inny cubit
/// (zmiana pokoju) to nowe pole: tekst bierze z cubitu, a kursor z pamięci konta, więc ani
/// zmiana pokoju, ani przebudowa przy zmianie okna nie gubi tekstu i kursora.
class ComposerBar extends StatelessWidget {
  const ComposerBar({
    this.account,
    this.mediaPicker = const PlatformMediaPicker(),
    this.camera,
    this.controller,
    this.acceptsDrops = true,
    this.thread,
    this.commands,
    this.onOpenRoom,
    this.voiceRecorder = recordVoice,
    super.key,
  });

  /// Konto pokoju; domyślnie bieżące konto z [SessionCubit].
  final Account? account;

  /// Wybór plików i schowek (w testach atrapa).
  final MediaPicker mediaPicker;

  /// Aparat i galeria (Android, iOS); domyślnie [platformCamera].
  final DeviceCamera? camera;

  /// Fokus i upuszczanie plików z zewnątrz (np. na cały ekran pokoju).
  final ComposerBarController? controller;

  /// Czy pole samo przyjmuje upuszczone pliki. Fałsz, gdy przyjmuje je większy obszar
  /// przez [controller]: dwa cele naraz otworzyłyby dwa okna wysyłki.
  final bool acceptsDrops;

  /// Wątek, do którego pisze pole ([ComposerCubit] wątku): pliki idą do wątku, a „pisze…”
  /// i podpowiedzi autorów są z wątku.
  final ThreadCubit? thread;

  /// Komendy slash tego pola (pokoju albo wątku); null: tekst z `/` idzie jak wiadomość.
  final CommandsCubit? commands;

  /// `/open`: otwarcie pokoju po nazwie.
  final void Function(ClientCommandOpenRoom room)? onOpenRoom;

  /// Nagrywanie wiadomości głosowych z limitami serwera (w testach atrapa); nowe dla
  /// każdego pola.
  final VoiceRecorderCubit Function(VoiceLimits limits) voiceRecorder;

  @override
  Widget build(BuildContext context) {
    final composer = context.select<ComposerCubit, ComposerCubit>((c) => c);
    final room = context.select<RoomCubit, RoomCubit>((c) => c);
    final account =
        this.account ??
        context.select<SessionCubit, Account?>((c) => c.state.account)!;
    return _ComposerBarBody(
      // Rekord porównywany po polach: nowy stan tylko przy innym pokoju lub koncie.
      key: ValueKey((composer, room, account, thread)),
      composer: composer,
      room: room,
      thread: thread,
      account: account,
      mediaPicker: mediaPicker,
      camera: camera ?? platformCamera,
      controller: controller,
      acceptsDrops: acceptsDrops,
      commands: commands,
      onOpenRoom: onOpenRoom,
      voiceRecorder: voiceRecorder,
    );
  }
}

/// Nagrywanie mikrofonem urządzenia.
VoiceRecorderCubit recordVoice(VoiceLimits limits) =>
    VoiceRecorderCubit(RecordVoiceEngine(), limits: limits);

/// Pole wiadomości sterowane z ekranu pokoju: fokus i pliki upuszczone poza polem.
class ComposerBarController {
  _ComposerBarBodyState? _state;

  /// Fokus w polu wiadomości (np. po „Edytuj” albo „Cytuj”).
  void focus() => _state?._focusNode.requestFocus();

  /// Czy można teraz dołączyć pliki: pole jest na ekranie i w pokoju wolno pisać.
  bool get canAttach => _state?._canAttach ?? false;

  /// Upuszczone pliki idą do okna wysyłki jak przy upuszczeniu na pole.
  Future<void> drop(DropDoneDetails details) async => _state?._drop(details);
}

/// Kursory pól wiadomości konta według [draftKey], razem z tekstem, w którym stały; klucz
/// to szkice konta, więc pamięć znika razem z kontem.
final _cursors = Expando<Map<String, TextEditingValue>>(
  'kursory pola wiadomości',
);

class _ComposerBarBody extends StatefulWidget {
  const _ComposerBarBody({
    required this.composer,
    required this.room,
    required this.account,
    required this.mediaPicker,
    required this.camera,
    required this.controller,
    required this.acceptsDrops,
    required this.thread,
    required this.commands,
    required this.onOpenRoom,
    required this.voiceRecorder,
    super.key,
  });

  final ComposerCubit composer;
  final RoomCubit room;
  final ThreadCubit? thread;
  final Account account;
  final MediaPicker mediaPicker;
  final DeviceCamera camera;
  final ComposerBarController? controller;
  final bool acceptsDrops;
  final CommandsCubit? commands;
  final void Function(ClientCommandOpenRoom room)? onOpenRoom;
  final VoiceRecorderCubit Function(VoiceLimits limits) voiceRecorder;

  @override
  State<_ComposerBarBody> createState() => _ComposerBarBodyState();
}

class _ComposerBarBodyState extends State<_ComposerBarBody> {
  ComposerCubit get _composer => widget.composer;
  RoomCubit get _room => widget.room;
  Account get _account => widget.account;

  late final TextEditingController _controller =
      TextEditingController.fromValue(_restoredValue())
        ..addListener(_onTextChanged);
  late final _focusNode = FocusNode(
    debugLabel: 'ComposerBar',
    onKeyEvent: _onKey,
  );
  late final _suggestions = SuggestionsCubit(
    spotlight: _account.api.spotlight,
    recentAuthors: _recentAuthors,
    myRooms: () => _account.data.rooms.watchRooms().first,
    emoji: () => _account.emoji.state,
    emojiNames: () => EmojiNames.instance.searchTables(context.l10n.localeName),
    emojiNamesChanged: EmojiNames.instance,
    canMention: (group) => _room.state.rules.has(
      group == GroupMentionSuggestion.all.name ? 'mention-all' : 'mention-here',
    ),
    // Nazwa z chwili otwarcia pokoju, już po ewentualnej zmianie nazwy (NAP-15).
    me: _account.me.value.username,
  );
  late UploadsCubit _uploads = _newUploads(_isDirect);
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  late final StreamSubscription<ServerSettings> _settingsSubscription;

  /// Przyciski aplikacji w polu (UIK-04) zmieniają się z aplikacjami serwera.
  StreamSubscription<Object?>? _appActions;
  ServerSettings _settings = const ServerSettings({});
  bool _dragging = false;

  /// Nagrywanie wiadomości głosowej; powstaje przy pierwszym użyciu mikrofonu.
  VoiceRecorderCubit? _voice;
  StreamSubscription<VoiceRecorderState>? _voiceChanges;
  VoiceRecorderState _voiceState = const VoiceRecorderState();

  /// Gotowe nagranie idzie od razu do wysyłki (po „zakończ”); nagranie zatrzymane samo
  /// (limit, tło, przerwa) czeka na decyzję.
  bool _sendVoice = false;
  late final AppLifecycleListener _lifecycle;
  final _voiceFocus = FocusNode(debugLabel: 'zakończ nagrywanie');

  /// Zaznaczona podpowiedź komendy i pozycja podglądu; Esc chowa listę do zmiany tekstu.
  int _commandIndex = 0;
  int _previewIndex = 0;
  bool _commandsDismissed = false;

  CommandsCubit? get _commands => widget.commands;

  CommandTexts get _texts => CommandTexts(context.l10n.localeName);

  bool get _commandListOpen =>
      !_commandsDismissed &&
      _focusNode.hasFocus &&
      (_commands?.state.suggestions.isNotEmpty ?? false);

  bool get _previewOpen =>
      !_commandsDismissed &&
      _focusNode.hasFocus &&
      !_commandListOpen &&
      _commands?.state.preview != null;

  bool get _popupOpen =>
      _commandListOpen || _previewOpen || _suggestions.state.isOpen;

  void _syncPopup() {
    if (!mounted) return;
    if (_popupOpen) {
      _portal.show();
    } else {
      _portal.hide();
    }
  }

  Map<String, TextEditingValue> get _cursorMap =>
      _cursors[_account.drafts] ??= {};

  String get _draftKey => draftKey(_room.rid, widget.thread?.threadId);

  bool get _isDirect => _room.state.entry?.type == RoomType.direct;

  UploadsCubit _newUploads(bool direct) => UploadsCubit(
    _account.media.uploads,
    _room.rid,
    threadId: widget.thread?.threadId,
    direct: direct,
  );

  TextEditingValue _restoredValue() {
    final text = _composer.state.text;
    final saved = _cursorMap[_draftKey];
    // Szkic zmieniony poza polem (np. na innym urządzeniu): kursor na końcu.
    return TextEditingValue(
      text: text,
      selection: saved != null && saved.text == text
          ? saved.selection
          : TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  void initState() {
    super.initState();
    _settingsSubscription = _account.data.watchSettings().listen(
      (settings) => setState(() => _settings = settings),
      onError: (Object _) {},
    );
    _focusNode.addListener(_onFocus);
    widget.controller?._state = this;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) => _voice?.onAppLifecycle(state),
    );
    // Pokój, w którym nie można już pisać (archiwum, wyciszenie…), przerywa nagrywanie.
    _blockChanges = _composer.stream
        .where((state) => state.block != null)
        .listen((_) {
          if (_recording) _cancelVoice();
        });
    _appActions = _account.appActions?.stream.listen((_) => setState(() {}));
    // Zdjęcie odzyskane po zamknięciu aplikacji przez system w czasie pracy aparatu.
    _recovered = RecoveredCaptureInbox(
      recovery: CaptureRecovery.shared,
      target: _captureTarget,
      onFiles: (files) => unawaited(_offerFiles(files)),
    );
  }

  late final RecoveredCaptureInbox _recovered;

  /// To pole jako miejsce, do którego wraca zdjęcie z aparatu.
  CaptureTarget get _captureTarget => CaptureTarget(
    accountKey: _account.session.accountKey,
    rid: _room.rid,
    threadId: widget.thread?.threadId,
  );

  late final StreamSubscription<ComposerState> _blockChanges;

  /// Do komunikatu po zamknięciu pola w trakcie nagrywania (w `dispose` kontekstu już nie ma).
  ScaffoldMessengerState? _messenger;
  String _voiceDiscardedText = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
    _voiceDiscardedText = context.l10n.voiceDiscarded;
  }

  @override
  void didUpdateWidget(_ComposerBarBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detach(oldWidget.controller);
      widget.controller?._state = this;
    }
  }

  void _detach(ComposerBarController? controller) {
    if (controller?._state == this) controller!._state = null;
  }

  @override
  void dispose() {
    _recovered.dispose();
    _lifecycle.dispose();
    unawaited(_blockChanges.cancel());
    unawaited(_voiceChanges?.cancel());
    // Zamknięcie przerywa nagrywanie i usuwa plik tymczasowy. Bez komunikatu nagranie
    // znikałoby po cichu (np. przy przełączeniu konta albo zmianie pokoju).
    if (_recording) {
      final messenger = _messenger;
      final text = _voiceDiscardedText;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (messenger != null && messenger.mounted) {
          messenger.showSnackBar(SnackBar(content: Text(text)));
        }
      });
    }
    unawaited(_voice?.close());
    _voiceFocus.dispose();
    _detach(widget.controller);
    unawaited(_settingsSubscription.cancel());
    unawaited(_appActions?.cancel());
    unawaited(_suggestions.close());
    unawaited(_uploads.close());
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final value = _controller.value;
    if (value.selection.isValid) _cursorMap[_draftKey] = value;
    if (value.text != _composer.state.text) {
      _composer.setText(value.text);
      _commandsDismissed = false;
    }
    if (_focusNode.hasFocus) _suggestions.update(value);
    final selection = value.selection;
    final end = selection.isValid && selection.isCollapsed
        ? selection.baseOffset.clamp(0, value.text.length)
        : value.text.length;
    final before = _composer.state.isEditing
        ? ''
        : value.text.substring(0, end);
    final commands = _commands;
    if (commands != null && before != _commandText) {
      _commandText = before;
      _commandIndex = 0;
      _previewIndex = 0;
      commands.textChanged(before);
    }
  }

  /// Tekst przekazany ostatnio komendom (do kursora).
  String _commandText = '';

  void _onFocus() {
    if (_focusNode.hasFocus) {
      _suggestions.update(_controller.value);
    } else {
      _suggestions.update(TextEditingValue.empty);
    }
    _syncPopup();
  }

  void _showText(String text) {
    if (text == _controller.text) return;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Autorzy widocznych wiadomości, od najnowszej, każdy raz.
  List<UserRef> _recentAuthors() {
    final seen = <String>{};
    return [
      for (final item in widget.thread?.state.items ?? _room.state.items)
        if (item case MessageItem(:final message)
            when seen.add(message.author.id))
          message.author,
    ];
  }

  Future<Message?> _findMessage(String id) async {
    for (final item in _room.state.items) {
      if (item case MessageItem(:final message) when message.id == id) {
        return message;
      }
    }
    return _account.operations.findMessage(id);
  }

  /// Strzałki, Enter, Tab i Esc należą do otwartej listy podpowiedzi (przed polem, więc
  /// Enter nie wysyła). W przeglądarce wklejenie robi sama przeglądarka, więc obraz ze
  /// schowka sprawdzamy obok.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final value = _controller.value;
    if (value.composing.isValid && !value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final enter =
        event is KeyDownEvent &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter);
    if (_commandListOpen) {
      final count = _commands!.state.suggestions.length;
      if (key == LogicalKeyboardKey.arrowDown ||
          key == LogicalKeyboardKey.arrowUp) {
        final step = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
        setState(() => _commandIndex = (_commandIndex + step) % count);
        return KeyEventResult.handled;
      }
      if (enter || (event is KeyDownEvent && key == LogicalKeyboardKey.tab)) {
        _acceptCommand(_commandIndex.clamp(0, count - 1));
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent && key == LogicalKeyboardKey.escape) {
        setState(() => _commandsDismissed = true);
        _syncPopup();
        return KeyEventResult.handled;
      }
    }
    final previewItems = _previewOpen
        ? commandPreviewItems(_commands!.state.preview)
        : const <CommandPreviewItem>[];
    if (previewItems.isNotEmpty) {
      // Pozycje stoją w wierszu; od prawej do lewej następna leży na lewo.
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final step = switch (key) {
        LogicalKeyboardKey.arrowDown => 1,
        LogicalKeyboardKey.arrowUp => -1,
        LogicalKeyboardKey.arrowRight => rtl ? -1 : 1,
        LogicalKeyboardKey.arrowLeft => rtl ? 1 : -1,
        _ => 0,
      };
      // Strzałki w bok przesuwają kursor w polu, dopóki żadna pozycja nie jest wybrana.
      if (step != 0 &&
          (key == LogicalKeyboardKey.arrowDown ||
              key == LogicalKeyboardKey.arrowUp ||
              _previewIndex > 0)) {
        setState(
          () => _previewIndex = (_previewIndex + step) % previewItems.length,
        );
        return KeyEventResult.handled;
      }
      if (enter) {
        unawaited(
          _selectPreview(
            previewItems[_previewIndex.clamp(0, previewItems.length - 1)],
          ),
        );
        return KeyEventResult.handled;
      }
    }
    if (_previewOpen &&
        event is KeyDownEvent &&
        key == LogicalKeyboardKey.escape) {
      setState(() => _commandsDismissed = true);
      _syncPopup();
      return KeyEventResult.handled;
    }
    if (_suggestions.state.isOpen) {
      if (key == LogicalKeyboardKey.arrowDown) {
        _suggestions.move(1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        _suggestions.move(-1);
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent &&
          (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter ||
              key == LogicalKeyboardKey.tab)) {
        _acceptSuggestion();
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent && key == LogicalKeyboardKey.escape) {
        _suggestions.dismiss();
        return KeyEventResult.handled;
      }
    }
    final keys = HardwareKeyboard.instance;
    if (kIsWeb &&
        event is KeyDownEvent &&
        key == LogicalKeyboardKey.keyV &&
        (keys.isControlPressed || keys.isMetaPressed)) {
      unawaited(_paste(text: false));
    }
    return KeyEventResult.ignored;
  }

  void _acceptCommand(int index) {
    final commands = _commands;
    if (commands == null) return;
    final command = commands.state.suggestions[index];
    final text = commands.complete(command);
    _setValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
  }

  /// Pole czyści się dopiero po komendzie (drugi Enter w trakcie nie może jej powtórzyć);
  /// tekst wpisany w tym czasie zostaje.
  void _clearIfUnchanged(String sent) {
    if (_composer.state.text == sent) _composer.setText('');
  }

  Future<void> _selectPreview(CommandPreviewItem item) async {
    final commands = _commands;
    if (commands == null) return;
    final sent = _composer.state.text;
    final outcome = await commands.selectPreviewItem(item);
    if (outcome is CommandHandled && mounted) _clearIfUnchanged(sent);
  }

  void _acceptSuggestion([int? index]) {
    final state = _suggestions.state;
    final item = index == null ? state.current : state.items[index];
    final next = _suggestions.apply(_controller.value, index: index);
    if (next == null) return;
    if (item is EmojiSuggestion) _account.emoji.markUsed(item.glyph.code);
    _setValue(next);
  }

  void _setValue(TextEditingValue value) {
    if (!RcComposer.edit(_focusNode, value)) _controller.value = value;
    _focusNode.requestFocus();
  }

  /// Wstawia [text] w miejscu kursora; ze spacją przed, gdy przylega do słowa.
  void _insert(String text) {
    final value = _controller.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final before = value.text.substring(0, selection.start);
    final spaced = before.isEmpty || RegExp(r'\s$').hasMatch(before)
        ? text
        : ' $text';
    _setValue(
      value.replaced(selection, spaced).copyWith(composing: TextRange.empty),
    );
  }

  Future<void> _pickEmoji(BuildContext button) async {
    final box = button.findRenderObject()! as RenderBox;
    final code = await showEmojiPicker(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      account: _account,
    );
    if (code != null && mounted) _insert('$code ');
  }

  /// Spinacz: na telefonie najpierw menu aparatu, filmu, galerii i plików.
  Future<void> _pickFiles(BuildContext button) async {
    final source = await chooseAttachSource(button, widget.camera);
    if (source == null || !mounted) return;
    final l10n = context.l10n;
    final List<MediaSource> files;
    if (source == AttachSource.files) {
      try {
        files = await widget.mediaPicker.pick();
      } on Exception {
        if (mounted) _showError(l10n.composerPickFailed);
        return;
      }
    } else {
      files = await captureForUpload(
        l10n,
        widget.camera,
        switch (source) {
          AttachSource.photo => CaptureKind.photo,
          AttachSource.video => CaptureKind.video,
          _ => CaptureKind.gallery,
        },
        onError: (message) {
          if (mounted) _showError(message);
        },
        recovery: CaptureRecovery.shared,
        target: _captureTarget,
      );
    }
    await _offerFiles(files);
  }

  /// Ostatnie wklejenie: schowek czyta się asynchronicznie, a Enter tuż po Ctrl+V ma wysłać
  /// tekst razem z wklejonym.
  Future<void>? _pasting;

  /// Wklejenie: pliki albo obraz ze schowka idą do okna wysyłki, a bez nich wkleja się tekst
  /// (gdy [text]; w przeglądarce tekst wkleja ona sama).
  Future<void> _paste({required bool text}) async {
    final read = _readPaste(text: text);
    _pasting = read;
    final files = await read;
    if (files.isNotEmpty) await _offerFiles(files);
  }

  Future<List<MediaSource>> _readPaste({required bool text}) async {
    List<MediaSource> files;
    try {
      files = await widget.mediaPicker.paste();
    } on Exception {
      files = const [];
    }
    if (files.isEmpty && text) {
      // Jak wklejenie pola, ale z odczytem, na który czeka wysłanie.
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final pasted = data?.text;
      if (pasted != null && mounted) {
        final value = _controller.value;
        final selection = value.selection.isValid
            ? value.selection
            : TextSelection.collapsed(offset: value.text.length);
        _setValue(
          value
              .copyWith(
                selection: TextSelection.collapsed(offset: selection.end),
              )
              .replaced(selection, pasted),
        );
      }
    }
    return files;
  }

  /// Pliki da się dołączyć tylko tam, gdzie da się pisać.
  bool get _canAttach => _composer.state.block == null;

  Future<void> _drop(DropDoneDetails details) async {
    setState(() => _dragging = false);
    if (!_canAttach) return;
    final List<MediaSource> files;
    try {
      files = await droppedMediaSources(details.files);
    } on Exception {
      if (mounted) _showError(context.l10n.composerPickFailed);
      return;
    }
    await _offerFiles(files);
  }

  void _showError(String text) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  /// Okno potwierdzenia, potem każdy plik z własnym opisem do kolejki wysyłek pokoju.
  Future<void> _offerFiles(List<MediaSource> files) async {
    if (files.isEmpty) return;
    if (!mounted) return unawaited(discardUnsent(files, const []));
    final direct = _isDirect;
    final chosen = await showUploadDialog(
      context,
      files: files,
      rules: FileUploadRules.fromSettings(_settings),
      direct: direct,
    );
    // Zdjęcia z aparatu, których nie wysłano, nie zostają w katalogu tymczasowym.
    final sent = <MediaSource>[
      if (mounted)
        for (final choice in chosen ?? const <UploadChoice>[]) choice.source,
    ];
    unawaited(discardUnsent(files, sent));
    if (chosen == null || chosen.isEmpty || !mounted) return;
    if (_uploads.direct != direct) {
      unawaited(_uploads.close());
      setState(() => _uploads = _newUploads(direct));
    }
    for (final choice in chosen) {
      _uploads.add([
        choice.source,
      ], description: choice.description.isEmpty ? null : choice.description);
    }
    _focusNode.requestFocus();
  }

  /// Typ nagrania: tak nagrywa `RecordVoiceEngine` (przeglądarka webm, reszta m4a).
  static final _voiceMimeType = kIsWeb
      ? VoiceFormat.webm.mimeType
      : VoiceFormat.m4a.mimeType;

  /// Dlaczego serwer nie przyjmie nagrania (jak tytuł przycisku w oryginale); null, gdy
  /// przyjmie.
  String? _voiceBlocked(AppLocalizations l10n) {
    final rules = FileUploadRules.fromSettings(_settings);
    if (!rules.enabled || (_isDirect && !rules.enabledInDirect)) {
      return l10n.voiceUploadDisabled;
    }
    if (!voiceRecordingAllowed(_settings, direct: _isDirect)) {
      return l10n.voiceRecordingDisabled;
    }
    if (!rules.isTypeAllowed(_voiceMimeType)) return l10n.voiceTypeNotAllowed;
    return null;
  }

  bool get _recording => _voiceState.step != VoiceStep.idle;

  Future<void> _startVoice() async {
    final voice = _voice ??= _newVoice();
    _sendVoice = false;
    await voice.start();
  }

  VoiceRecorderCubit _newVoice() {
    final voice = widget.voiceRecorder(VoiceLimits.of(_settings));
    _voiceChanges = voice.stream.listen(_onVoice);
    return voice;
  }

  void _onVoice(VoiceRecorderState state) {
    if (!mounted) return;
    final previous = _voiceState;
    _voiceState = state;
    // Poziom i takty przychodzą kilkanaście razy na sekundę, a pole pokazuje tylko krok
    // i pełne sekundy: bez tego całe pole przebudowuje się w każdym takcie.
    if (state.step != previous.step ||
        state.elapsed.inSeconds != previous.elapsed.inSeconds) {
      setState(() {});
    }
    // Mikrofon znika z paska, więc fokus idzie na „zakończ”, a nie gdziekolwiek.
    if (state.step == VoiceStep.recording &&
        previous.step != VoiceStep.recording) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _voiceFocus.requestFocus();
      });
    }
    final problem = state.problem;
    if (problem != null && problem != previous.problem) {
      _showError(_voiceProblemText(context.l10n, problem));
    }
    if (state.step == VoiceStep.recorded && _sendVoice) _sendRecording();
  }

  String _voiceProblemText(AppLocalizations l10n, VoiceProblem problem) =>
      switch (problem) {
        VoiceProblem.permissionDenied => l10n.voicePermissionDenied,
        VoiceProblem.permissionPermanentlyDenied =>
          l10n.voicePermissionPermanentlyDenied,
        VoiceProblem.unavailable =>
          !kIsWeb && defaultTargetPlatform == TargetPlatform.linux
              ? l10n.voiceUnavailableLinux
              : l10n.voiceUnavailable,
        VoiceProblem.tooShort => l10n.voiceTooShort,
        VoiceProblem.tooLarge => l10n.voiceTooLarge,
        VoiceProblem.interrupted => l10n.voiceInterrupted,
        VoiceProblem.limitReached => l10n.voiceLimitReached,
      };

  /// „Zakończ”: koniec nagrywania i wysyłka, a gotowe nagranie od razu do wysyłki.
  Future<void> _finishVoice() async {
    final voice = _voice;
    if (voice == null) return;
    if (voice.state.step == VoiceStep.recorded) {
      _sendRecording();
      return;
    }
    _sendVoice = true;
    await voice.stop();
  }

  void _cancelVoice() {
    final voice = _voice;
    _sendVoice = false;
    if (voice == null) return;
    if (voice.state.step == VoiceStep.recorded) {
      voice.discard();
    } else {
      unawaited(voice.cancel());
    }
    _focusNode.requestFocus();
  }

  /// Nagranie do kolejki wysyłek pola (w pokoju szyfrowanym szyfruje je kolejka).
  void _sendRecording() {
    _sendVoice = false;
    final recording = _voice?.take();
    if (recording == null) return;
    final direct = _isDirect;
    if (_uploads.direct != direct) {
      unawaited(_uploads.close());
      _uploads = _newUploads(direct);
    }
    setState(() => _uploads.add([recording.source]));
    _focusNode.requestFocus();
  }

  static String _clock(Duration elapsed) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(elapsed.inMinutes)}:${two(elapsed.inSeconds % 60)}';
  }

  /// „Link”: okno z tekstem i adresem, wynik w miejscu zaznaczenia.
  Future<void> _addLink() async {
    final value = _controller.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final link = await showAddLinkDialog(
      context,
      selectedText: selection.textInside(value.text),
    );
    if (!mounted) return;
    if (link == null) {
      _focusNode.requestFocus();
      return;
    }
    final text = _controller.text;
    final start = selection.start.clamp(0, text.length);
    final end = selection.end.clamp(start, text.length);
    _setValue(
      TextEditingValue(
        text: text.replaceRange(start, end, link),
        selection: TextSelection.collapsed(offset: start + link.length),
      ),
    );
  }

  /// Pomoc składni KaTeX, jak przycisk KaTeX oryginału.
  static final _katexHelp = Uri.parse(
    'https://khan.github.io/KaTeX/function-support.html',
  );

  Future<void> _submit() async {
    final pasting = _pasting;
    if (pasting != null) await pasting;
    // Enter przychodzi też wtedy, gdy przycisk był nieaktywny (tekst mógł dojść po budowie).
    if (!mounted || !_composer.state.canSubmit) return;
    final editing = _composer.state.isEditing;
    final commands = _commands;
    if (!editing && commands != null && _composer.state.block == null) {
      final sent = _composer.state.text;
      final outcome = await commands.submit(sent);
      if (!mounted) return;
      switch (outcome) {
        case CommandNotHandled():
          break;
        case CommandHandled(:final restoreText):
          // Komenda się nie wykonała: wpisany tekst zostaje albo wraca do pustego pola.
          if (restoreText == null) {
            _clearIfUnchanged(sent);
          } else if (_composer.state.text.isEmpty) {
            _composer.setText(restoreText);
          }
          return;
        case CommandClientAction(action: ClientCommandSend(:final text)):
          _composer.setText(text);
        case CommandClientAction(action: final ClientCommandOpenRoom room):
          _clearIfUnchanged(sent);
          widget.onOpenRoom?.call(room);
          return;
      }
    }
    final result = await _composer.submit();
    // Błąd edycji pokazuje ekran pokoju z RoomCubit.failures.
    if (result == ComposerResult.failed && !editing && mounted) {
      _showError(context.l10n.composerSendFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final paddingH = m.composerPaddingH;
    return DropTarget(
      enable: widget.acceptsDrops && !AppLockScope.covers(context),
      onDragEntered: (_) {
        if (_canAttach) setState(() => _dragging = true);
      },
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: _drop,
      child: Actions(
        actions: {PasteTextIntent: _PasteFilesAction(this)},
        child: Padding(
          padding: EdgeInsets.fromLTRB(paddingH, m.spacing(2), paddingH, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UploadsBar(
                uploads: _uploads,
                maxFileSize: FileUploadRules.fromSettings(_settings)
                    .maxFileSize,
              ),
              MultiBlocListener(
                listeners: [
                  BlocListener<SuggestionsCubit, SuggestionsState>(
                    bloc: _suggestions,
                    listenWhen: (previous, current) =>
                        previous.isOpen != current.isOpen,
                    listener: (context, state) => _syncPopup(),
                  ),
                  if (_commands case final commands?)
                    BlocListener<CommandsCubit, CommandsState>(
                      bloc: commands,
                      listenWhen: (previous, current) =>
                          previous.suggestions != current.suggestions ||
                          previous.preview != current.preview,
                      listener: (context, state) {
                        // Nowe wyniki podglądu: wybór od początku.
                        _previewIndex = 0;
                        _syncPopup();
                      },
                    ),
                ],
                child: OverlayPortal(
                  controller: _portal,
                  overlayChildBuilder: _suggestionsOverlay,
                  child: CompositedTransformTarget(
                    link: _link,
                    child: Stack(
                      children: [
                        _composerField(context),
                        if (_dragging)
                          const Positioned.fill(child: ComposerDropHint()),
                      ],
                    ),
                  ),
                ),
              ),
              if (widget.thread case final thread?)
                BlocSelector<ThreadCubit, ThreadState, List<String>>(
                  bloc: thread,
                  selector: (state) => state.typing,
                  builder: (context, names) => RcTypingIndicator(
                    text: typingText(
                      l10n,
                      names,
                      direction: Directionality.of(context),
                    ),
                  ),
                )
              else
                BlocSelector<RoomCubit, RoomState, List<String>>(
                  bloc: _room,
                  selector: (state) => state.typing,
                  builder: (context, names) => switch (_commands) {
                    final commands? =>
                      BlocSelector<CommandsCubit, CommandsState, bool>(
                        bloc: commands,
                        selector: (state) => state.running,
                        builder: (context, running) => RcTypingIndicator(
                          text: running
                              ? l10n.commandRunning
                              : typingText(
                                  l10n,
                                  names,
                                  direction: Directionality.of(context),
                                ),
                        ),
                      ),
                    null => RcTypingIndicator(
                      text: typingText(
                        l10n,
                        names,
                        direction: Directionality.of(context),
                      ),
                    ),
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _composerField(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<ComposerCubit, ComposerState>(
      bloc: _composer,
      listenWhen: (previous, current) => previous.text != current.text,
      // Stan bieżący, nie dostarczony: przy kilku zmianach naraz starszy stan cofnąłby
      // pole i cubit odbijałby je w nieskończoność.
      listener: (context, _) => _showText(_composer.state.text),
      builder: (context, state) {
        final recording = _recording;
        final voiceBlocked = _voiceBlocked(l10n);
        final voice = _voiceState;
        return RcComposer(
          controller: _controller,
          focusNode: _focusNode,
          labels: _labels(l10n),
          placeholder: _placeholder(context),
          onSend: recording ? null : _submit,
          canSend: state.canSubmit,
          editing: state.isEditing,
          onCancelEditing: _composer.cancelEditing,
          onEditLast: _composer.editLast,
          blockedReason: switch (state.block) {
            final block? => writeBlockText(l10n, block),
            null => null,
          },
          maxLength: state.maxLength,
          quote: state.quotes.isEmpty
              ? null
              : ComposerQuotes(
                  quotes: state.quotes,
                  findMessage: _findMessage,
                  onRemove: _composer.removeQuote,
                  useRealName: _room.state.useRealName,
                ),
          onLink: () => unawaited(_addLink()),
          onKatex: _settings.flag('Katex_Enabled', orElse: true)
              ? () => unawaited(
                  launchUrl(_katexHelp, mode: LaunchMode.externalApplication),
                )
              : null,
          toolbarEnabled: !recording,
          recorder: recording
              ? RcVoiceRecorder(
                  time: _clock(voice.elapsed),
                  label: l10n.voiceRecorder,
                  cancelLabel: l10n.voiceCancel,
                  finishLabel: l10n.voiceFinish,
                  busy:
                      voice.step == VoiceStep.requestingPermission ||
                      voice.step == VoiceStep.finishing,
                  onCancel: _cancelVoice,
                  onFinish: () => unawaited(_finishVoice()),
                  finishFocusNode: _voiceFocus,
                )
              : null,
          leadingActions: [
            Builder(
              builder: (button) => RcIconButton(
                icon: RcIcons.emoji,
                semanticLabel: l10n.composerEmoji,
                onPressed: recording ? null : () => _pickEmoji(button),
              ),
            ),
          ],
          trailingActions: [
            RcIconButton(
              icon: RcIcons.mic,
              semanticLabel: voiceBlocked ?? l10n.voiceRecord,
              onPressed:
                  voiceBlocked == null &&
                      _canAttach &&
                      !state.isEditing &&
                      !recording
                  ? () => unawaited(_startVoice())
                  : null,
            ),
            Builder(
              builder: (button) => RcIconButton(
                icon: RcIcons.clip,
                semanticLabel: l10n.composerAttach,
                onPressed: _canAttach && !recording
                    ? () => unawaited(_pickFiles(button))
                    : null,
              ),
            ),
            if (!recording)
              ...composerAppActions(
                context,
                _account,
                _room.state.rules,
                rid: _room.rid,
                threadId: widget.thread?.threadId,
                text: () => _controller.text,
              ),
          ],
        );
      },
    );
  }

  /// Podpowiedzi tuż nad polem, na jego szerokość, nad osią rozmowy (bez przesuwania jej).
  Widget _suggestionsOverlay(BuildContext context) {
    final m = RcMetrics.of(context);
    // Szerokość pola znana jest dopiero po jego ułożeniu, czyli przy układaniu tej warstwy.
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: AlignmentDirectional.topStart,
        child: CompositedTransformFollower(
          link: _link,
          // Warstwa ma szerokość pola, więc lewy róg to też prawy.
          // rc-kierunek-ok: CompositedTransformFollower przyjmuje tylko Alignment
          followerAnchor: Alignment.bottomLeft,
          offset: Offset(0, -m.spacing(4)),
          child: SizedBox(
            width: _link.leaderSize?.width ?? constraints.maxWidth,
            child: TextFieldTapRegion(
              // Warstwa leży nad ekranem, poza jego Material: styl tekstu daje własny.
              child: Material(
                type: MaterialType.transparency,
                child: BlocBuilder<SuggestionsCubit, SuggestionsState>(
                  bloc: _suggestions,
                  builder: (context, state) => switch (_commands) {
                    final commands? =>
                      BlocBuilder<CommandsCubit, CommandsState>(
                        bloc: commands,
                        builder: (context, _) => _popup(state),
                      ),
                    null => _popup(state),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Lista komend, podgląd komendy albo podpowiedzi `@`, `#` i `:`.
  Widget _popup(SuggestionsState suggestions) {
    final commands = _commands;
    if (commands != null && _commandListOpen) {
      return ComposerSuggestionsList(
        state: commandSuggestionsState(
          commands.state,
          _texts,
          selected: _commandIndex,
        ),
        account: _account,
        onSelected: _acceptCommand,
      );
    }
    final preview = commands?.state.preview;
    if (preview != null && _previewOpen) {
      return CommandPreviewPopup(
        preview: preview,
        account: _account,
        texts: _texts,
        selected: _previewIndex,
        onSelected: (item) => unawaited(_selectPreview(item)),
      );
    }
    return suggestions.isOpen
        ? ComposerSuggestionsList(
            state: suggestions,
            account: _account,
            onSelected: _acceptSuggestion,
          )
        : const SizedBox.shrink();
  }

  /// „Wiadomość do #kanał”, w rozmowie bezpośredniej „@osoba”, jak oryginał.
  String _placeholder(BuildContext context) {
    final (entry, useRealName) = context.select<RoomCubit, (RoomEntry?, bool)>(
      (cubit) => (cubit.state.entry, cubit.state.useRealName),
    );
    final title = entry?.title(useRealName: useRealName) ?? '';
    final prefix = entry?.type == RoomType.direct ? '@' : '#';
    return context.l10n.composerPlaceholder('$prefix$title');
  }
}

/// Ctrl+V (Cmd+V): najpierw pliki i obrazy ze schowka, bez nich tekst (zamiast akcji pola,
/// na którą wysłanie nie mogłoby poczekać).
class _PasteFilesAction extends Action<PasteTextIntent> {
  _PasteFilesAction(this._state);

  final _ComposerBarBodyState _state;

  @override
  bool isEnabled(PasteTextIntent intent) =>
      callingAction?.isEnabled(intent) ?? true;

  @override
  Object? invoke(PasteTextIntent intent) {
    unawaited(_state._paste(text: true));
    return null;
  }
}

/// Zachęta nad polem albo ekranem pokoju, gdy nad oknem są przeciągane pliki.
class ComposerDropHint extends StatelessWidget {
  const ComposerDropHint({super.key});

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.surfaceTint,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(color: c.strokeHighlight, width: m.borderMedium),
      ),
      child: Text(
        context.l10n.composerDropFiles,
        style: t.p2b.copyWith(color: c.fontInfo),
      ),
    );
  }
}

RcComposerLabels _labels(AppLocalizations l10n) => RcComposerLabels(
  send: l10n.composerSend,
  cancelEditing: l10n.cancel,
  editing: l10n.composerEditing,
  editingHint: l10n.composerEditingHint,
  toolbar: l10n.composerToolbar,
  moreFormatting: l10n.composerMoreFormatting,
  bold: l10n.composerBold,
  italic: l10n.composerItalic,
  strike: l10n.composerStrike,
  inlineCode: l10n.composerInlineCode,
  codeBlock: l10n.composerCodeBlock,
  bulletedList: l10n.composerBulletedList,
  numberedList: l10n.composerNumberedList,
  link: l10n.composerLink,
  counter: (length, max) => l10n.composerCounter(length, max),
);
