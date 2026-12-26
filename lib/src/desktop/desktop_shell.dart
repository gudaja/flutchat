import 'dart:async';

import 'package:flutchat/src/desktop/autostart.dart';
import 'package:flutchat/src/desktop/desktop_ports.dart';
import 'package:flutchat/src/desktop/tray_icon_painter.dart';
import 'package:flutchat/src/desktop/window_placement.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutchat/src/notifications/unread_badge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:rc_core/rc_core.dart';

/// Statusy w menu zasobnika w kolejności oryginału.
const trayStatuses = [
  UserPresence.online,
  UserPresence.away,
  UserPresence.busy,
  UserPresence.offline,
];

/// Okno i zasobnik aplikacji na Linuksie, Windows i macOS: przywracanie położenia i rozmiaru
/// okna, ikona w zasobniku ze stanem nieprzeczytanych i menu (status, pokaż/ukryj, zakończ),
/// zamykanie do zasobnika (opcja; bez zasobnika okno zamyka się normalnie) i zwracanie uwagi.
class DesktopShell {
  DesktopShell({
    required this._window,
    required this._tray,
    required this._attention,
    required this._placements,
    required this._closeToTray,
    required this._unread,
    required this._style,
    required this._trayAvailable,
    NotificationTexts? texts,
    this._presence,
    this._statuses,
    this._onStatusSelected,
    this._onQuit,
    this._onClosedToTray,
    this._startHidden = false,
    TargetPlatform? platform,
    this._screens = logicalScreenSizes,
    this._minimumSize = Size.zero,
    this._saveDelay = const Duration(milliseconds: 500),
    this._showPoll = const Duration(milliseconds: 100),
    this._quitTimeout = const Duration(seconds: 5),
    this._renderIcon = _render,
  }) : _texts = texts ?? NotificationTexts.polish,
       _platform = platform ?? defaultTargetPlatform;

  static Future<Uint8List> _render(UnreadSummary u, TrayIconStyle s) =>
      renderTrayIcon(u, s);

  final ShellWindow _window;
  final ShellTray _tray;
  final ShellAttention _attention;
  final WindowPlacementStore _placements;
  final ValueListenable<bool> _closeToTray;
  final ValueListenable<UnreadSummary> _unread;
  TrayIconStyle _style;
  final Future<bool> Function() _trayAvailable;
  NotificationTexts _texts;
  final ValueListenable<UserPresence?>? _presence;

  /// Statusy do wyboru w menu (bez „niewidocznego”, gdy serwer go nie pozwala); null:
  /// wszystkie.
  final ValueListenable<List<UserPresence>>? _statuses;
  final TargetPlatform _platform;
  final void Function(UserPresence presence)? _onStatusSelected;
  final Future<void> Function()? _onQuit;

  /// Zamknięcie okna schowało je do zasobnika (pierwsze powiadomienie o tym).
  final VoidCallback? _onClosedToTray;

  /// Start z systemem z [startInTrayArgument]: przy działającym zasobniku okno zostaje
  /// schowane (na Linuksie runner w ogóle go nie pokazuje), bez zasobnika pokazuje się.
  final bool _startHidden;
  final List<Size> Function() _screens;
  final Size _minimumSize;
  final Duration _saveDelay;
  final Duration _showPoll;

  /// Najdłuższe czekanie na [_onQuit] i zapis okna przy wyjściu: potem koniec mimo to.
  final Duration _quitTimeout;
  final Future<Uint8List> Function(UnreadSummary, TrayIconStyle) _renderIcon;

  bool _hasTray = false;
  bool _quitting = false;
  Timer? _saveTimer;
  Timer? _showTimer;
  WindowPlacement? _pendingPlacement;
  Rect? _lastNormalBounds;
  int _iconVersion = 0;

  /// Dla jakiego stanu okna jest pierwsza pozycja menu („Ukryj” albo „Pokaż”).
  bool? _menuShowsVisible;

  /// Czy ikona w zasobniku działa (a więc czy zamykanie do niego jest możliwe).
  bool get hasTray => _hasTray;

  /// Uruchamianie razem z systemem (preferencje); null, gdy go tu nie ma.
  DesktopStartup? startup;

  /// Przywraca położenie okna i tworzy ikonę w zasobniku. Wołać raz, przed pokazaniem okna
  /// albo zaraz po starcie.
  Future<void> start() async {
    if (_minimumSize != Size.zero) _window.minimumSize = _minimumSize;
    _restorePlacement();
    _window.addListener(_onWindowEvent);
    if (await _trayAvailable() && _tray.create(onClick: toggleWindow)) {
      _hasTray = true;
      _unread.addListener(_updateTray);
      _presence?.addListener(_updateMenu);
      _statuses?.addListener(_updateMenu);
      _updateMenu();
      await _updateTray();
    }
    if (_startHidden) {
      // Bez zasobnika schowane okno nie miałoby jak wrócić.
      if (_hasTray) {
        // Bez zapisu położenia: okno jeszcze go nie dostało.
        _window.hide();
        _updateMenu();
      } else {
        showWindow();
      }
    }
  }

  void _restorePlacement() {
    final saved = _placements.read();
    if (saved == null) return;
    final placement = saved.fit(_screens(), minimumSize: _minimumSize);
    _applyPlacement(placement);
    if (_window.isVisible) return;
    // Okno jeszcze niepokazane (Linux: GTK pokazuje je po pierwszej klatce i ustawia wtedy
    // własne położenie). Ponawiamy po pokazaniu; do tego czasu nie zapisujemy położenia.
    _pendingPlacement = placement;
    // Okno startuje schowane: położenie dostanie przy pierwszym pokazaniu ([showWindow]).
    if (!_startHidden) _applyWhenShown();
  }

  /// Czeka, aż system pokaże okno, i stawia je wtedy w zapamiętanym miejscu.
  void _applyWhenShown() {
    _showTimer?.cancel();
    var polls = 0;
    _showTimer = Timer.periodic(_showPoll, (timer) {
      if (!_window.isVisible && ++polls < 100) return;
      timer.cancel();
      final pending = _pendingPlacement;
      _pendingPlacement = null;
      if (pending != null && _window.isVisible) _applyPlacement(pending);
    });
  }

  void _applyPlacement(WindowPlacement placement) {
    _window.bounds = placement.bounds;
    if (!placement.keepsPosition) _window.center();
    _lastNormalBounds = _window.bounds;
    if (placement.maximized) _window.maximize();
  }

  void _onWindowEvent(ShellWindowEvent event) {
    // Menu powstaje, zanim system pokaże okno przy starcie, więc miałoby „Pokaż”.
    if (_window.isVisible != _menuShowsVisible) _updateMenu();
    // Okno po starcie w zasobniku mógł pokazać runner (druga kopia aplikacji w Windows), nie
    // [showWindow]; bez tego położenie czekałoby dalej i cofnęło późniejszą zmianę rozmiaru.
    if (_window.isVisible && !(_showTimer?.isActive ?? false)) _applyPending();
    switch (event) {
      case ShellWindowChanged():
        if (_pendingPlacement != null) return;
        _saveTimer?.cancel();
        _saveTimer = Timer(_saveDelay, savePlacement);
      case ShellWindowFocused():
        unawaited(_attention.stopAttention());
      case ShellWindowCloseRequested(:final cancel):
        if (_quitting) return;
        // Zamknięcie zawsze anulujemy i kończymy sami: zapis położenia i zamknięcie kont
        // muszą skończyć się przed końcem procesu, a zasobnik mógł w tym czasie zniknąć.
        cancel();
        unawaited(_onCloseRequested());
    }
  }

  Future<void> _onCloseRequested() async {
    if (_hasTray && _closeToTray.value && await _trayStillAvailable()) {
      hideWindow();
      _onClosedToTray?.call();
    } else {
      await quit();
    }
  }

  /// Panel mógł stracić zasobnik po starcie (wyłączone rozszerzenie, inny panel); schowane
  /// okno nie miałoby wtedy jak wrócić.
  Future<bool> _trayStillAvailable() async {
    try {
      return await _trayAvailable();
    } on Object {
      return false;
    }
  }

  /// Zapisuje bieżące położenie (rozmiar sprzed maksymalizacji zostaje zapamiętany).
  void savePlacement() => unawaited(_save());

  Future<void> _save() async {
    _saveTimer?.cancel();
    // Zapamiętane położenie czeka na pokazanie okna: nie nadpisujemy go domyślnym.
    if (_pendingPlacement != null) return;
    // Zostaje położenie zapisane przed zminimalizowaniem.
    if (_window.isMinimized) return;
    final maximized = _window.isMaximized;
    final bounds = _window.bounds;
    if (!maximized && bounds != null) _lastNormalBounds = bounds;
    final normal = _lastNormalBounds ?? bounds;
    if (normal == null) return;
    await _placements.write(WindowPlacement(normal, maximized: maximized));
  }

  void showWindow() {
    _window.show();
    if (_window.isVisible) {
      _applyPending();
    } else if (_pendingPlacement != null) {
      // GTK pokazuje okno asynchronicznie.
      _applyWhenShown();
    }
    _updateMenu();
  }

  void _applyPending() {
    final pending = _pendingPlacement;
    if (pending == null) return;
    _pendingPlacement = null;
    _showTimer?.cancel();
    _applyPlacement(pending);
  }

  void hideWindow() {
    savePlacement();
    _window.hide();
    _updateMenu();
  }

  /// Kliknięcie ikony: pokazuje schowane albo nieaktywne okno, chowa okno na wierzchu.
  void toggleWindow() {
    if (_window.isVisible && _window.isFocused) {
      hideWindow();
    } else {
      showWindow();
    }
  }

  /// Zwraca uwagę na okno (wzmianka, rozmowa bezpośrednia), gdy nie jest aktywne.
  Future<void> drawAttention() async {
    if (_window.isVisible && _window.isFocused) return;
    await _attention.requestAttention();
  }

  /// Zmiana języka albo motywu.
  void update({NotificationTexts? texts, TrayIconStyle? style}) {
    if (texts != null) _texts = texts;
    if (style != null) _style = style;
    if (!_hasTray) return;
    _updateMenu();
    unawaited(_updateTray());
  }

  /// Kończy aplikację: zapisuje okno, zamyka konta ([_onQuit]), usuwa ikonę i zamyka okno
  /// mimo zamykania do zasobnika. Okno zamyka się zawsze, także gdy zapis albo [_onQuit]
  /// rzuci albo nie skończy się w [_quitTimeout].
  Future<void> quit() async {
    if (_quitting) return;
    _quitting = true;
    try {
      await Future.wait([_save(), if (_onQuit != null) _onQuit()])
          .timeout(_quitTimeout);
    } on Object catch (error) {
      debugPrint('Zakończenie: ${error.runtimeType}');
    } finally {
      dispose();
      _window.destroy();
    }
  }

  Future<void> _updateTray() async {
    if (!_hasTray) return;
    final unread = _unread.value;
    final version = ++_iconVersion;
    final png = await _renderIcon(unread, _style);
    // Starsze rysowanie, które skończyło się później, nie nadpisuje nowszego.
    if (version != _iconVersion || !_hasTray) return;
    _tray
      ..icon = png
      ..tooltip = unread.isEmpty
          ? _texts.appName
          : '${_texts.appName}: ${_texts.trayUnread(unread.label)}';
    // Jak klient Electron: liczba obok ikony w pasku menu macOS (tylko liczba, bez kropki).
    if (_platform == TargetPlatform.macOS) {
      _tray.title = unread.count > 0 ? unread.label : '';
    }
  }

  void _updateMenu() {
    if (!_hasTray) return;
    final presence = _presence?.value;
    final onStatus = _onStatusSelected;
    final visible = _menuShowsVisible = _window.isVisible;
    _tray.menu = [
      TrayMenuAction(
        visible ? _texts.trayHide : _texts.trayShow,
        () => _window.isVisible ? hideWindow() : showWindow(),
      ),
      if (onStatus != null) ...[
        const TrayMenuSeparator(),
        TrayMenuSubmenu(_texts.trayStatus, [
          for (final value in _statuses?.value ?? trayStatuses)
            TrayMenuAction(
              _texts.status(value),
              () => onStatus(value),
              checked: value == presence,
            ),
        ]),
      ],
      const TrayMenuSeparator(),
      TrayMenuAction(_texts.trayQuit, () => unawaited(quit())),
    ];
  }

  void dispose() {
    _saveTimer?.cancel();
    _showTimer?.cancel();
    _window.removeListener(_onWindowEvent);
    if (_hasTray) {
      _unread.removeListener(_updateTray);
      _presence?.removeListener(_updateMenu);
      _statuses?.removeListener(_updateMenu);
      _tray.dispose();
      _hasTray = false;
    }
  }
}
