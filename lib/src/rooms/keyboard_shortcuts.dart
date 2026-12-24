import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Czy skróty mają postać z Maca (⌘ zamiast Ctrl; w oknie skrótów Shift+Esc zamiast Ctrl+Esc).
bool get appleShortcuts => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.iOS => true,
  _ => false,
};

/// Czy pokazywać podpowiedzi skrótów klawiszowych („Szukaj pokoju (Ctrl+K)”, „Skróty
/// klawiszowe” w menu konta): na komputerze (także w przeglądarce) zawsze, na telefonie
/// i tablecie dopiero po klawiszu z klawiatury fizycznej. Klawiatura ekranowa wpisuje tekst
/// bez zdarzeń klawiszy, a jako klawisze wysyła najwyżej Enter, Backspace i strzałki, więc
/// liczą się litery, cyfry, Tab, Esc, klawisze funkcyjne i z Ctrl, Alt albo ⌘.
final class KeyboardHints extends ChangeNotifier
    implements ValueListenable<bool> {
  KeyboardHints({this._platform, HardwareKeyboard? keyboard})
    : _keyboard = keyboard ?? HardwareKeyboard.instance;

  /// Jedno dla aplikacji: raz zauważona klawiatura zostaje do końca działania.
  static final instance = KeyboardHints();

  final TargetPlatform? _platform;
  final HardwareKeyboard _keyboard;
  bool _seen = false;

  @override
  bool get value => _seen || _desktop(_platform ?? defaultTargetPlatform);

  static bool _desktop(TargetPlatform platform) => switch (platform) {
    TargetPlatform.linux ||
    TargetPlatform.windows ||
    TargetPlatform.macOS => true,
    _ => false,
  };

  static final _special = {
    LogicalKeyboardKey.tab,
    LogicalKeyboardKey.escape,
    for (var i = 0; i < 12; i++)
      LogicalKeyboardKey(LogicalKeyboardKey.f1.keyId + i),
  };

  bool _onKey(KeyEvent event) {
    if (_seen || event is! KeyDownEvent) return false;
    final character = event.character;
    final physical =
        _special.contains(event.logicalKey) ||
        _keyboard.isControlPressed ||
        _keyboard.isAltPressed ||
        _keyboard.isMetaPressed ||
        (character != null &&
            character.length == 1 &&
            RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(character));
    if (physical) {
      _seen = true;
      notifyListeners();
    }
    return false;
  }

  /// Klawisze słucha, dopóki ktoś słucha podpowiedzi.
  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _keyboard
      ..removeHandler(_onKey)
      ..addHandler(_onKey);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _keyboard.removeHandler(_onKey);
  }

  /// Testy: jak przed pierwszym klawiszem.
  @visibleForTesting
  void debugReset() => _seen = false;

  @override
  void dispose() {
    _keyboard.removeHandler(_onKey);
    super.dispose();
  }
}

/// Okno skrótów klawiszowych (`KeyboardShortcutsModal` oryginału).
Future<void> showKeyboardShortcuts(BuildContext context) => showRcModal<void>(
  context: context,
  builder: (_) => const KeyboardShortcutsDialog(),
);

/// Treść okna skrótów: opis i klawisze, kilka kombinacji rozdziela „lub”.
class KeyboardShortcutsDialog extends StatelessWidget {
  const KeyboardShortcutsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final apple = appleShortcuts;
    final ctrl = apple ? '⌘' : 'Ctrl';
    final readAll = apple ? 'Shift + Esc' : 'Ctrl + Esc';
    final shortcuts = [
      (l10n.shortcutsShow, ['Shift + ?']),
      (l10n.shortcutsSearch, ['$ctrl + P', '$ctrl + K']),
      (l10n.shortcutsSearchMessages, ['$ctrl + Shift + F']),
      (l10n.shortcutsPreviousRoom, ['Alt + ↑']),
      (l10n.shortcutsNextRoom, ['Alt + ↓']),
      (l10n.shortcutsRoomMenu, ['Shift + F10', 'Menu']),
      (l10n.shortcutsReadAll, [readAll]),
      (l10n.shortcutsEditLast, ['↑']),
      (l10n.shortcutsNewLine, ['Shift + Enter']),
    ];
    final m = RcMetrics.of(context);
    final type = RcTypography.of(context);
    final c = RcColors.of(context);
    return RcModal(
      title: l10n.shortcutsTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          autofocus: true,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (description, keys) in shortcuts)
            Padding(
              padding: EdgeInsets.only(bottom: m.spacing(12)),
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: m.spacing(4),
                  children: [
                    Text(description, style: type.p2b),
                    Text.rich(
                      TextSpan(
                        children: [
                          for (final (i, combo) in keys.indexed) ...[
                            if (i > 0)
                              TextSpan(
                                text: ' ${l10n.shortcutsOr} ',
                                style: type.p2.copyWith(color: c.fontHint),
                              ),
                            // Klawisze zawsze od lewej („Shift + ?”).
                            TextSpan(
                              text: rcLtrIsolate(
                                combo,
                                Directionality.of(context),
                              ),
                            ),
                          ],
                        ],
                      ),
                      style: type.p2,
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: m.spacing(8)),
                      child: const ExcludeSemantics(child: RcDivider()),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ctrl+Esc albo Shift+Esc jak `useEscapeKeyStroke` oryginału: po potwierdzeniu
/// oznacza jako przeczytane wszystkie pokoje z nieprzeczytanymi, razem z wątkami.
Future<void> confirmReadAll(
  BuildContext context, {
  required RoomRepository rooms,
  required List<RoomEntry> entries,
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final confirmed = await confirmAction(
    context,
    title: l10n.roomMenuReadAllTitle,
    body: l10n.roomMenuReadAllBody,
    confirm: l10n.roomMenuReadAllConfirm,
  );
  if (!confirmed) return;
  try {
    await Future.wait([
      for (final entry in entries)
        if (entry.subscription.alert || entry.subscription.unread > 0)
          rooms.markRead(entry.rid, includeThreads: true),
    ]);
  } on RcException catch (error) {
    messenger?.showSnackBar(
      SnackBar(content: Text(failureMessage(l10n, Failure.fromRc(error)))),
    );
  }
}
