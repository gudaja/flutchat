import 'dart:async';
import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Ogłasza obszary na żywo (`Semantics(liveRegion: true)`) tam, gdzie silnik Fluttera ich nie
/// ogłasza (A11Y-01).
///
/// Silnik Linux (ATK/AT-SPI) w 3.50 obsługuje `SemanticsService.sendAnnouncement`, ale
/// flagi obszaru na żywo nie przekazuje czytnikowi: komunikat błędu, liczba wyników czy
/// postęp pojawiają się w drzewie bez ogłoszenia. Ten widżet słucha aktualizacji drzewa
/// semantyki i ogłasza nowy albo zmieniony tekst obszaru na żywo, najwyżej raz na
/// [minInterval] (zmiany w tym czasie łączą się w jedno ogłoszenie z ostatnią treścią
/// każdego obszaru). Obszary widoczne w chwili włączenia czytnika nie są ogłaszane, a obszar
/// z polem tekstowym, nagłówkiem albo listą (flaga rozlana na cały ekran przez brak
/// `container: true`) jest pomijany, żeby czytnik nie czytał wszystkiego.
///
/// Na pozostałych platformach (web: `aria-live`, Android, iOS, macOS, Windows) silnik ogłasza
/// je sam, więc domyślnie widżet nic nie robi.
class RcLiveRegionAnnouncer extends StatefulWidget {
  const RcLiveRegionAnnouncer({
    required this.child,
    this.enabled,
    this.minInterval = const Duration(seconds: 1),
    super.key,
  });

  final Widget child;

  /// Null: tylko na Linuksie poza przeglądarką.
  final bool? enabled;

  /// Najkrótszy odstęp między ogłoszeniami.
  final Duration minInterval;

  /// Czy silnik platformy sam nie ogłasza obszarów na żywo.
  static bool get platformNeedsIt =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  @override
  State<RcLiveRegionAnnouncer> createState() => _RcLiveRegionAnnouncerState();
}

class _RcLiveRegionAnnouncerState extends State<RcLiveRegionAnnouncer> {
  /// Obserwowane drzewa semantyki: właściciel → widok i ostatnie teksty obszarów.
  final _owners = <SemanticsOwner, _Watch>{};

  /// Ogłoszenia czekające na koniec odstępu: id węzła → tekst (kolejność zmian).
  final _pending = <int, String>{};
  _Watch? _pendingWatch;

  /// Odstęp po ostatnim ogłoszeniu; zmiany w tym czasie czekają na jego koniec.
  Timer? _cooldown;

  bool get _enabled => widget.enabled ?? RcLiveRegionAnnouncer.platformNeedsIt;

  @override
  void initState() {
    super.initState();
    SemanticsBinding.instance.addSemanticsEnabledListener(_schedule);
    _schedule();
  }

  @override
  void didUpdateWidget(RcLiveRegionAnnouncer old) {
    super.didUpdateWidget(old);
    _schedule();
  }

  /// Właściciel drzewa powstaje w klatce po włączeniu semantyki.
  void _schedule() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _attach());
  }

  void _attach() {
    if (!mounted) return;
    final live = <SemanticsOwner>{};
    if (_enabled && SemanticsBinding.instance.semanticsEnabled) {
      for (final view in RendererBinding.instance.renderViews) {
        final owner = view.owner?.semanticsOwner;
        if (owner == null) continue;
        live.add(owner);
        if (_owners.containsKey(owner)) continue;
        final watch = _Watch(view.flutterView);
        _owners[owner] = watch;
        // Stan początkowy bez ogłoszeń.
        watch.texts = _liveTexts(owner);
        owner.addListener(watch.listener = () => _onUpdate(owner, watch));
      }
    }
    for (final owner in _owners.keys.toList()) {
      if (live.contains(owner)) continue;
      _detach(owner);
    }
  }

  void _detach(SemanticsOwner owner) {
    final watch = _owners.remove(owner);
    final listener = watch?.listener;
    if (listener == null) return;
    // Wolno też po zwolnieniu właściciela (wyłączenie semantyki).
    owner.removeListener(listener);
  }

  void _onUpdate(SemanticsOwner owner, _Watch watch) {
    final texts = _liveTexts(owner);
    final before = watch.texts;
    watch.texts = texts;
    for (final MapEntry(key: id, value: text) in texts.entries) {
      if (text.isEmpty || before[id] == text) continue;
      _pending
        ..remove(id)
        ..[id] = text;
      _pendingWatch = watch;
    }
    if (_pending.isNotEmpty && !(_cooldown?.isActive ?? false)) _flush();
  }

  void _flush() {
    final watch = _pendingWatch;
    if (!mounted || watch == null || _pending.isEmpty) return;
    final message = _pending.values.join('. ');
    _pending.clear();
    _cooldown = Timer(widget.minInterval, _flush);
    unawaited(
      SemanticsService.sendAnnouncement(
        watch.view,
        message,
        watch.direction ?? TextDirection.ltr,
      ),
    );
  }

  /// Teksty widocznych obszarów na żywo: id węzła → etykieta i wartość z potomkami.
  Map<int, String> _liveTexts(SemanticsOwner owner) {
    final out = <int, String>{};
    final watch = _owners[owner];
    void visit(SemanticsNode node) {
      final data = node.getSemanticsData();
      if (data.flagsCollection.isHidden) return;
      if (data.flagsCollection.isLiveRegion) {
        if (_spilled(node)) {
          // Flaga z `Semantics(liveRegion: true)` bez `container` trafiła na węzeł
          // całego ekranu: ogłaszanie go czytałoby wszystko przy każdej zmianie.
          node.visitChildren((child) {
            visit(child);
            return true;
          });
          return;
        }
        out[node.id] = _text(node);
        watch?.direction ??= data.textDirection;
        return;
      }
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    if (owner.rootSemanticsNode case final root?) visit(root);
    return out;
  }

  /// Czy obszar na żywo obejmuje pole tekstowe, nagłówek albo przewijaną listę.
  static bool _spilled(SemanticsNode live) {
    var found = false;
    void visit(SemanticsNode node) {
      final flags = node.getSemanticsData().flagsCollection;
      if (flags.isTextField || flags.isHeader || flags.hasImplicitScrolling) {
        found = true;
        return;
      }
      node.visitChildren((child) {
        visit(child);
        return !found;
      });
    }

    visit(live);
    return found;
  }

  static String _text(SemanticsNode node) {
    final data = node.getSemanticsData();
    final parts = [data.label, data.value];
    if (!node.mergeAllDescendantsIntoThisNode) {
      node.visitChildren((child) {
        if (!child.isMergedIntoParent &&
            !child.getSemanticsData().flagsCollection.isHidden) {
          parts.add(_text(child));
        }
        return true;
      });
    }
    return parts.map((p) => p.trim()).where((p) => p.isNotEmpty).join(' ');
  }

  @override
  void dispose() {
    SemanticsBinding.instance.removeSemanticsEnabledListener(_schedule);
    _cooldown?.cancel();
    for (final owner in _owners.keys.toList()) {
      _detach(owner);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Watch {
  _Watch(this.view);

  final FlutterView view;
  VoidCallback? listener;
  TextDirection? direction;
  Map<int, String> texts = const {};
}
