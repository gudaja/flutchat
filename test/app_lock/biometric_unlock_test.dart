import 'dart:async';
import 'dart:convert';

import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/biometric_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_ui/rc_ui.dart';

import '../kierunek/rtl_app_harness.dart';
import 'app_lock_gate_test.dart' show enterPin, finish, pin, settle;

/// Czytnik odcisków z wynikami podanymi w teście.
class FakeBiometrics implements BiometricAuth {
  bool enrolled = true;
  final outcomes = <BiometricOutcome>[];
  final reasons = <String>[];

  /// Okno systemu czeka, aż test je zamknie.
  Completer<BiometricOutcome>? pending;

  @override
  Future<bool> available() async => enrolled;

  @override
  Future<BiometricOutcome> authenticate(String reason) async {
    reasons.add(reason);
    if (pending case final p?) return p.future;
    return outcomes.isEmpty ? BiometricOutcome.cancelled : outcomes.removeAt(0);
  }
}

Future<AppLockController> lockWithBiometrics(
  WidgetTester tester,
  FakeBiometrics biometrics, {
  bool enabled = true,
  MemoryAppLockStore? store,
}) async {
  final memory = store ?? MemoryAppLockStore();
  final lock = AppLockController(
    store: memory,
    iterations: 10,
    biometrics: biometrics,
  );
  await tester.runAsync(() async {
    final setup = AppLockController(
      store: memory,
      iterations: 10,
      biometrics: biometrics,
    );
    await setup.load();
    await setup.setPin(pin);
    if (enabled) await setup.setBiometric(enabled: true);
    setup.dispose();
    await lock.load();
  });
  return lock;
}

final _button = find.text('Odblokuj odciskiem palca lub twarzą');

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  group('zapis i kontroler', () {
    test('opcja leży w zapisie blokady i przetrwa odczyt', () async {
      final store = MemoryAppLockStore();
      final lock = AppLockController(
        store: store,
        iterations: 10,
        biometrics: FakeBiometrics(),
      );
      await lock.load();
      await lock.setPin(pin);
      expect(lock.biometricEnabled, isFalse, reason: 'domyślnie wyłączona');
      expect(store.record!.toJson().containsKey('biometric'), isFalse);
      await lock.setBiometric(enabled: true);
      final json = jsonDecode(jsonEncode(store.record!.toJson()));
      expect(
        AppLockRecord.fromJson(json as Map<String, Object?>).biometric,
        isTrue,
      );
      // Zmiana kodu zostawia wybór.
      await lock.setPin('135790');
      expect(lock.biometricEnabled, isTrue);
      // Wyłączenie blokady usuwa wszystko.
      expect(await lock.disable(), isTrue);
      expect(lock.biometricEnabled, isFalse);
      lock.dispose();
    });

    test('bez biometrii na platformie opcji nie da się włączyć', () async {
      final lock = AppLockController(
        store: MemoryAppLockStore(),
        iterations: 10,
      );
      await lock.load();
      await lock.setPin(pin);
      await lock.setBiometric(enabled: true);
      expect(lock.biometricEnabled, isFalse);
      lock.dispose();
    });

    test('odblokowanie odciskiem nie zeruje licznika złych kodów', () async {
      final store = MemoryAppLockStore();
      final setup = AppLockController(
        store: store,
        iterations: 10,
        biometrics: FakeBiometrics(),
      );
      await setup.load();
      await setup.setPin(pin);
      setup.dispose();
      final lock = AppLockController(
        store: store,
        iterations: 10,
        biometrics: FakeBiometrics(),
      );
      await lock.load();
      expect(lock.unlockWithBiometrics(), isFalse, reason: 'opcja wyłączona');
      await lock.setBiometric(enabled: true);
      for (var i = 0; i < 3; i++) {
        await lock.unlock('000000');
      }
      expect(lock.failures, 3);
      expect(lock.unlockWithBiometrics(), isTrue);
      expect(lock.isLocked, isFalse);
      expect(lock.failures, 3);
      expect(store.record!.failures, 3);
      expect(lock.unlockWithBiometrics(), isFalse, reason: 'już otwarta');
      lock.dispose();
    });

    test('uszkodzony zapis: tylko „Nie pamiętam kodu”, nie odcisk', () async {
      final lock = AppLockController(
        store: _CorruptedStore(),
        iterations: 10,
        biometrics: FakeBiometrics(),
      );
      await lock.load();
      expect(lock.corrupted, isTrue);
      expect(lock.unlockWithBiometrics(), isFalse);
      expect(lock.isLocked, isTrue);
      lock.dispose();
    });

    test('kody local_auth: anulowanie, blokada czytnika, brak odcisków', () {
      expect(
        biometricOutcomeOf(LocalAuthExceptionCode.userCanceled),
        BiometricOutcome.cancelled,
      );
      expect(
        biometricOutcomeOf(LocalAuthExceptionCode.biometricLockout),
        BiometricOutcome.lockedOut,
      );
      expect(
        biometricOutcomeOf(LocalAuthExceptionCode.temporaryLockout),
        BiometricOutcome.lockedOut,
      );
      expect(
        biometricOutcomeOf(LocalAuthExceptionCode.noBiometricsEnrolled),
        BiometricOutcome.unavailable,
      );
    });
  });

  group('ekran blokady', () {
    testWidgets('anulowanie, błąd i blokada czytnika nie odblokowują', (
      tester,
    ) async {
      final biometrics = FakeBiometrics();
      final lock = await lockWithBiometrics(tester, biometrics);
      await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);
      await settle(tester, () => _button.evaluate().isNotEmpty);
      // Telefon: okno systemu pokazało się samo (i zostało anulowane).
      expect(biometrics.reasons, ['Odblokuj aplikację']);
      expect(find.text('Aplikacja zablokowana'), findsOneWidget);

      await enterPin(tester, '000000');
      expect(lock.failures, 1);

      final messages = {
        BiometricOutcome.lockedOut:
            'Za dużo prób odciskiem palca lub twarzą. Wpisz kod PIN.',
        BiometricOutcome.failed:
            'Nie udało się sprawdzić odcisku palca ani twarzy. Wpisz kod PIN.',
        BiometricOutcome.cancelled: null,
      };
      for (final MapEntry(key: outcome, value: message) in messages.entries) {
        biometrics.outcomes.add(outcome);
        await tester.tap(_button);
        await tester.pumpAndSettle();
        expect(lock.isLocked, isTrue, reason: outcome.name);
        expect(lock.failures, 1, reason: outcome.name);
        if (message != null) expect(find.text(message), findsOneWidget);
      }
      // Kod PIN dalej działa.
      await enterPin(tester, pin);
      expect(find.text('Aplikacja zablokowana'), findsNothing);
      await finish(tester, lock);
    });

    testWidgets('udany odcisk odblokowuje, okno samo tylko raz', (
      tester,
    ) async {
      final biometrics = FakeBiometrics();
      final lock = await lockWithBiometrics(tester, biometrics);
      await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);
      await settle(tester, () => _button.evaluate().isNotEmpty);
      expect(biometrics.reasons, hasLength(1));
      // Okno Face ID na iOS przełącza aplikację w tło: zasłona i powrót nie pokazują
      // okna systemu drugi raz.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester, () => _button.evaluate().isNotEmpty);
      expect(biometrics.reasons, hasLength(1));

      biometrics.outcomes.add(BiometricOutcome.success);
      await tester.tap(_button);
      await tester.pumpAndSettle();
      expect(find.text('Aplikacja zablokowana'), findsNothing);
      expect(lock.isLocked, isFalse);
      await finish(tester, lock);
    });

    testWidgets(
      'okno systemu przełącza aplikację w tło: wynik dalej odblokowuje',
      (tester) async {
        final biometrics = FakeBiometrics();
        final lock = await lockWithBiometrics(tester, biometrics);
        await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);
        await settle(tester, () => _button.evaluate().isNotEmpty);
        final prompt = biometrics.pending = Completer();
        await tester.tap(_button);
        await tester.pump();
        // BiometricPrompt (Android) i Face ID (iOS) zabierają aplikacji fokus.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        prompt.complete(BiometricOutcome.success);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(lock.isLocked, isFalse);
        expect(find.text('Aplikacja zablokowana'), findsNothing);
        await finish(tester, lock);
      },
    );

    testWidgets('spóźniony odcisk nie odblokowuje następnego zablokowania', (
      tester,
    ) async {
      final biometrics = FakeBiometrics();
      final lock = await lockWithBiometrics(tester, biometrics);
      await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);
      await settle(tester, () => _button.evaluate().isNotEmpty);
      final prompt = biometrics.pending = Completer();
      await tester.tap(_button);
      await tester.pump();
      await enterPin(tester, pin);
      expect(lock.isLocked, isFalse);
      // Nowe zablokowanie pokaże własne okno (anulowane); stare dopiero teraz kończy się
      // sukcesem.
      biometrics.pending = null;
      lock.lockNow();
      await tester.pump();
      prompt.complete(BiometricOutcome.success);
      await tester.pumpAndSettle();
      expect(lock.isLocked, isTrue);
      await finish(tester, lock);
    });

    testWidgets('bez zapisanego odcisku albo bez opcji: tylko kod PIN', (
      tester,
    ) async {
      final biometrics = FakeBiometrics()..enrolled = false;
      final lock = await lockWithBiometrics(tester, biometrics);
      await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: lock);
      await tester.pumpAndSettle();
      expect(find.text('Aplikacja zablokowana'), findsOneWidget);
      expect(_button, findsNothing);
      expect(biometrics.reasons, isEmpty);
      await finish(tester, lock);

      final off = FakeBiometrics();
      final plain = await lockWithBiometrics(tester, off, enabled: false);
      await pumpRtlApp(tester, direction: TextDirection.ltr, appLock: plain);
      await tester.pumpAndSettle();
      expect(_button, findsNothing);
      expect(off.reasons, isEmpty);
      await finish(tester, plain);
    });
  });

  group('preferencje', () {
    Future<void> openSection(WidgetTester tester) async {
      final header = find.text('Blokada aplikacji');
      await tester.ensureVisible(header);
      await tester.pumpAndSettle();
      await tester.tap(header);
      await tester.pumpAndSettle();
    }

    final toggle = find.text('Odblokowanie odciskiem palca lub twarzą');

    testWidgets('włączenie wymaga kodu PIN i potwierdzenia odciskiem', (
      tester,
    ) async {
      final biometrics = FakeBiometrics();
      final lock = await lockWithBiometrics(tester, biometrics, enabled: false);
      await tester.runAsync(() => lock.unlock(pin));
      await pumpRtlApp(
        tester,
        direction: TextDirection.ltr,
        initialLocation: Routes.preferences,
        appLock: lock,
      );
      await openSection(tester);
      await settle(tester, () => toggle.evaluate().isNotEmpty);
      expect(lock.biometricEnabled, isFalse);
      await tester.ensureVisible(toggle.first);
      await tester.pumpAndSettle();
      await tester.tap(toggle.first);
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(RcModal),
        matching: find.byType(TextField),
      );
      expect(field, findsOneWidget);

      await tester.enterText(field, '000000');
      await tester.tap(find.text('Włącz'));
      await settle(
        tester,
        () => find.text('Zły kod PIN.').evaluate().isNotEmpty,
      );
      expect(find.text('Zły kod PIN.'), findsOneWidget);
      expect(biometrics.reasons, isEmpty, reason: 'najpierw kod');

      await tester.enterText(field, pin);
      await tester.tap(find.text('Włącz'));
      await settle(tester, () => biometrics.reasons.isNotEmpty);
      await tester.pumpAndSettle();
      expect(lock.biometricEnabled, isFalse, reason: 'anulowane okno systemu');
      expect(find.textContaining('nie zostało potwierdzone'), findsOneWidget);

      biometrics.outcomes.add(BiometricOutcome.success);
      await tester.tap(find.text('Włącz'));
      await settle(tester, () => lock.biometricEnabled);
      expect(lock.biometricEnabled, isTrue);
      expect(find.byType(RcModal), findsNothing);
      expect(
        lock.failures,
        0,
        reason: 'zły kod w oknie nie liczy się do blokady',
      );

      // Wyłączenie bez kodu.
      await tester.tap(toggle.first);
      await settle(tester, () => !lock.biometricEnabled);
      expect(lock.biometricEnabled, isFalse);
      await finish(tester, lock);
    });

    testWidgets(
      'bez zapisanych odcisków przełącznik nieaktywny z wyjaśnieniem',
      (tester) async {
        final biometrics = FakeBiometrics()..enrolled = false;
        final lock = await lockWithBiometrics(
          tester,
          biometrics,
          enabled: false,
        );
        await tester.runAsync(() => lock.unlock(pin));
        await pumpRtlApp(
          tester,
          direction: TextDirection.ltr,
          initialLocation: Routes.preferences,
          appLock: lock,
        );
        await openSection(tester);
        await tester.pumpAndSettle();
        expect(find.textContaining('wymaga czytnika'), findsOneWidget);
        await tester.ensureVisible(toggle.first);
        await tester.tap(toggle.first);
        await tester.pumpAndSettle();
        expect(find.byType(RcModal), findsNothing);
        await finish(tester, lock);
      },
    );
  });
}

class _CorruptedStore implements AppLockStore {
  @override
  Future<bool> get available async => true;

  @override
  Future<AppLockRecord?> read() async => throw const AppLockStoreCorrupted();

  @override
  Future<void> write(AppLockRecord record) async {}

  @override
  Future<void> delete() async {}
}
