import 'dart:async';

import 'package:flutchat/src/profile/auto_away.dart';
import 'package:flutchat/src/profile/flutter_activity_source.dart';
import 'package:flutchat/src/room/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';

import '../room/fakes.dart' show FakeClock;

class _Realtime extends Mock implements RcRealtime {
  final calls = <bool>[];

  @override
  void setActive({required bool active}) => calls.add(active);
}

class _Source implements ActivitySource {
  final controller = StreamController<ActivitySignal>.broadcast(sync: true);

  @override
  Stream<ActivitySignal> get signals => controller.stream;

  void add(ActivitySignal signal) => controller.add(signal);
}

/// Zegar ścienny, który można cofnąć, podczas gdy liczniki biegną dalej (jak po zmianie
/// czasu w systemie: liczniki Darta liczą czas monotoniczny).
class _JumpClock implements RoomClock {
  _JumpClock(this.inner);

  final FakeClock inner;
  Duration offset = Duration.zero;

  @override
  DateTime now() => inner.now().add(offset);

  @override
  Timer timer(Duration duration, void Function() callback) =>
      inner.timer(duration, callback);
}

UserPreferences _prefs({bool enabled = true, int seconds = 300}) =>
    UserPreferences({
      PreferenceKeys.enableAutoAway: enabled,
      PreferenceKeys.idleTimeLimit: seconds,
    });

void main() {
  late FakeClock clock;
  late _Realtime realtime;
  late _Source source;
  late StreamController<UserPreferences> prefs;

  setUp(() {
    clock = FakeClock();
    realtime = _Realtime();
    source = _Source();
    prefs = StreamController<UserPreferences>.broadcast(sync: true);
  });

  AutoAwayController start({
    UserPreferences? preferences,
    bool awayInBackground = false,
  }) {
    final controller = AutoAwayController(
      realtime: realtime,
      source: source,
      preferences: preferences ?? _prefs(),
      preferenceChanges: prefs.stream,
      clock: clock,
      awayInBackground: awayInBackground,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  test('nieobecny po limicie, wraca przy aktywności', () {
    final controller = start();
    expect(realtime.calls, [true]);
    clock.advance(const Duration(seconds: 299));
    expect(controller.away, isFalse);
    clock.advance(const Duration(seconds: 1));
    expect(controller.away, isTrue);
    expect(realtime.calls, [true, false]);
    // Nieobecny: żaden licznik nie czeka.
    expect(clock.pendingTimers, 0);
    clock.advance(const Duration(hours: 1));
    expect(realtime.calls, [true, false]);

    source.add(ActivitySignal.input);
    expect(controller.away, isFalse);
    expect(realtime.calls, [true, false, true]);
    expect(clock.pendingTimers, 1);
  });

  test(
    'aktywność nie tworzy liczników; jeden licznik przestawia się na resztę',
    () {
      final controller = start();
      clock.advance(const Duration(seconds: 200));
      for (var i = 0; i < 1000; i++) {
        source.add(ActivitySignal.input);
      }
      expect(clock.pendingTimers, 1);
      // Licznik odpala po 300 s od startu, widzi aktywność sprzed 100 s i czeka resztę.
      clock.advance(const Duration(seconds: 100));
      expect(controller.away, isFalse);
      expect(clock.pendingTimers, 1);
      clock.advance(const Duration(seconds: 199));
      expect(controller.away, isFalse);
      clock.advance(const Duration(seconds: 1));
      expect(controller.away, isTrue);
    },
  );

  test(
    'wyłączone w ustawieniach: bez licznika; wyłączenie przywraca obecność',
    () {
      final controller = start(preferences: _prefs(enabled: false));
      expect(clock.pendingTimers, 0);
      clock.advance(const Duration(hours: 1));
      expect(controller.away, isFalse);

      // Włączenie po godzinie bezczynności: nieobecny od razu.
      prefs.add(_prefs(seconds: 60));
      clock.advance(Duration.zero);
      expect(controller.away, isTrue);

      source.add(ActivitySignal.input);
      clock.advance(const Duration(seconds: 59));
      expect(controller.away, isFalse);
      clock.advance(const Duration(seconds: 1));
      expect(controller.away, isTrue);

      prefs.add(_prefs(enabled: false, seconds: 60));
      expect(controller.away, isFalse);
      expect(realtime.calls.last, isTrue);
      expect(clock.pendingTimers, 0);
    },
  );

  test('cofnięcie zegara nie opóźnia nieobecności o całe cofnięcie', () {
    final jump = _JumpClock(clock);
    final controller = AutoAwayController(
      realtime: realtime,
      source: source,
      preferences: _prefs(),
      preferenceChanges: prefs.stream,
      clock: jump,
    );
    addTearDown(controller.dispose);
    clock.advance(const Duration(seconds: 100));
    jump.offset = const Duration(hours: -1);
    clock.advance(const Duration(seconds: 200));
    expect(controller.away, isFalse);
    // Najpóźniej limit po zauważeniu cofnięcia, nie godzinę później.
    clock.advance(const Duration(seconds: 300));
    expect(controller.away, isTrue);
    expect(realtime.calls, [true, false]);

    // Cofnięcie przy zmianie ustawień też liczy się od teraz.
    source.add(ActivitySignal.input);
    jump.offset = const Duration(hours: -3);
    prefs.add(_prefs(seconds: 120));
    clock.advance(const Duration(seconds: 120));
    expect(controller.away, isTrue);
    expect(realtime.calls, [true, false, true, false]);
  });

  test('krótszy limit działa od razu, zbyt krótki jest podnoszony', () {
    final controller = start();
    clock.advance(const Duration(seconds: 100));
    prefs.add(_prefs(seconds: 1));
    clock.advance(const Duration(seconds: 1));
    // 100 s bez aktywności > 10 s minimum: licznik odpala od razu.
    expect(controller.away, isTrue);
    source.add(ActivitySignal.input);
    clock.advance(const Duration(seconds: 9));
    expect(controller.away, isFalse);
    clock.advance(const Duration(seconds: 1));
    expect(controller.away, isTrue);
  });

  test('komputer: tło nic nie zmienia, powrót to aktywność', () {
    final controller = start();
    source.add(ActivitySignal.background);
    expect(controller.away, isFalse);
    clock.advance(const Duration(seconds: 300));
    expect(controller.away, isTrue);
    source.add(ActivitySignal.foreground);
    expect(controller.away, isFalse);
  });

  test('telefon: tło od razu nieobecny, bez licznika', () {
    final controller = start(awayInBackground: true);
    source.add(ActivitySignal.background);
    expect(controller.away, isTrue);
    expect(realtime.calls, [true, false]);
    expect(clock.pendingTimers, 0);
    source.add(ActivitySignal.foreground);
    expect(controller.away, isFalse);
    expect(realtime.calls, [true, false, true]);
    expect(clock.pendingTimers, 1);
  });

  test('po zamknięciu sygnały są ignorowane', () async {
    final controller = start();
    await controller.dispose();
    expect(clock.pendingTimers, 0);
    source.add(ActivitySignal.background);
    clock.advance(const Duration(hours: 1));
    expect(realtime.calls, [true]);
  });

  group('FlutterActivitySource', () {
    testWidgets('klawisz, wskaźnik i cykl życia', (tester) async {
      await tester.pumpWidget(const SizedBox());
      final activity = FlutterActivitySource();
      final signals = <ActivitySignal>[];
      activity.signals.listen(signals.add);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(signals, [ActivitySignal.input, ActivitySignal.input]);

      signals.clear();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(const Offset(10, 10));
      expect(signals, [ActivitySignal.input]);
      await mouse.removePointer();

      signals.clear();
      activity.didChangeAppLifecycleState(AppLifecycleState.inactive);
      activity.didChangeAppLifecycleState(AppLifecycleState.hidden);
      activity.didChangeAppLifecycleState(AppLifecycleState.inactive);
      activity.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(signals, [ActivitySignal.background, ActivitySignal.foreground]);

      // Po zamknięciu trasy są odpięte (dodanie do zamkniętego strumienia rzuciłoby).
      activity.dispose();
      signals.clear();
      await tester.tapAt(const Offset(5, 5));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      expect(signals, isEmpty);
    });
  });
}
