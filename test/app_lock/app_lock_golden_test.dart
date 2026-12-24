@Tags(['golden'])
library;

import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/app_lock/forgot_pin.dart';
import 'package:flutchat/src/app_lock/lock_policy.dart';
import 'package:flutchat/src/app_lock/lock_screen.dart';
import 'package:flutchat/src/app_lock/pin_hash.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/golden_frames.dart';

final _now = DateTime(2026, 12, 24, 12);

/// Zapis bez prawdziwego skrótu: goldeny nie sprawdzają kodu.
AppLockRecord _record({int failures = 0}) => AppLockRecord(
  pin: PinHash(salt: Uint8List(16), hash: Uint8List(32), iterations: 1),
  failures: failures,
  lastFailure: failures > 0 ? _now : null,
);

Future<AppLockController> _lock(AppLockRecord? record) async {
  final lock = AppLockController(
    store: MemoryAppLockStore(record),
    clock: () => _now,
  );
  await lock.load();
  return lock;
}

final _forgot = ForgotPinActions(
  summary: () async => const ForgetSummary(accounts: 2),
  logOutAll: () async {},
);

void main() {
  setUpAll(loadGoldenFonts);

  for (final (:id, :direction) in goldenVariants) {
    for (final profile in RcInputProfile.values) {
      testWidgets('blokada: ekran, przerwa i wymagany kod: $id, ${profile.name}'
          '${rtlSuffix(direction)}', (tester) async {
        final locked = await _lock(_record());
        final waiting = await _lock(_record(failures: freeAttempts + 1));
        final setup = await _lock(null)
          ..setServerRules({
            'konto': const ServerLockRule(force: true, afterSeconds: 60),
          });
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          direction: direction,
          screens: [
            LockScreen(controller: locked, onForgot: _forgot),
            LockScreen(controller: waiting, onForgot: _forgot),
            LockSetupScreen(controller: setup),
          ],
          file: goldenPath('blokada', id, profile, direction: direction),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        for (final lock in [locked, waiting, setup]) {
          lock.dispose();
        }
      });
    }
  }

  testWidgets('blokada: okno zapomnianego kodu', (tester) async {
    final locked = await _lock(_record());
    const summary = ForgetSummary(
      accounts: 2,
      unsentMessages: 3,
      uploads: 1,
      unsavedE2ePassword: true,
    );
    await expectGoldenFrames(
      tester,
      theme: RcThemes.light(),
      screens: [
        LockScreen(
          controller: locked,
          onForgot: ForgotPinActions(
            summary: () async => summary,
            logOutAll: () async {},
          ),
        ),
      ],
      prepare: () async {
        await tester.tap(find.text('Nie pamiętam kodu PIN'));
        await tester.pumpAndSettle();
      },
      file: 'goldens/blokada/zapomniany_kod.png',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    locked.dispose();
  });
}
