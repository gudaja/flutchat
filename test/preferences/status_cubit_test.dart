import 'package:flutchat/l10n/generated/app_localizations_pl.g.dart';
import 'package:flutchat/src/preferences/memory_preferences.dart';
import 'package:flutchat/src/preferences/status_cubit.dart';
import 'package:flutchat/src/preferences/status_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/fakes.dart';
import 'status_harness.dart';

void main() {
  final now = DateTime(2026, 12, 23, 14);
  late MemoryPreferences preferences;

  setUpAll(() => initializeDateFormatting('pl'));
  setUp(() => preferences = MemoryPreferences(testSession().me));

  test('czas wygaśnięcia według wyboru', () {
    expect(StatusDuration.forever.expiresAt(now), isNull);
    expect(
      StatusDuration.minutes30.expiresAt(now),
      DateTime(2026, 12, 23, 14, 30),
    );
    expect(StatusDuration.hour1.expiresAt(now), DateTime(2026, 12, 23, 15));
    final at = DateTime(2026, 12, 24, 9);
    expect(StatusDuration.custom.expiresAt(now, at: at), at);
  });

  test('„do …”: sama godzina dziś, z datą innego dnia', () {
    final l10n = AppLocalizationsPl();
    expect(
      statusUntilLabel(l10n, DateTime(2026, 12, 23, 14, 30), now: now),
      'do 14:30',
    );
    expect(
      statusUntilLabel(l10n, DateTime(2026, 12, 24, 9, 5), now: now),
      'do 24.12 09:05',
    );
  });

  test(
    'własny status idzie na serwer z wygaśnięciem i opisem bez spacji',
    () async {
      final api = FakeStatusApi();
      final cubit = StatusCubit(preferences: preferences, api: api);
      addTearDown(cubit.close);
      final until = now.add(const Duration(hours: 1));

      expect(
        await cubit.setOwn(
          UserPresence.busy,
          text: '  Na spotkaniu ',
          expiresAt: until,
        ),
        isTrue,
      );

      expect(api.calls, [(UserPresence.busy, 'Na spotkaniu', until)]);
      expect(
        cubit.state.status,
        const OwnStatus(presence: UserPresence.busy, text: 'Na spotkaniu'),
      );
      expect(cubit.state.expiresAt, until);
    },
  );

  test('gotowy status czyści opis i wygaśnięcie', () async {
    final api = FakeStatusApi(expiresAt: now);
    final cubit = StatusCubit(preferences: preferences, api: api);
    addTearDown(cubit.close);

    await cubit.setPresence(UserPresence.away);

    expect(api.calls, [(UserPresence.away, '', null)]);
    expect(cubit.state.expiresAt, isNull);
  });

  test('status administratora: jego nazwa jest opisem', () async {
    const meeting = CustomUserStatus(
      id: 's1',
      name: 'Spotkanie',
      presence: UserPresence.busy,
    );
    final api = FakeStatusApi(custom: [meeting], expiresAt: now);
    final cubit = StatusCubit(preferences: preferences, api: api);
    addTearDown(cubit.close);

    await cubit.load();
    expect(cubit.state.custom, [meeting]);
    expect(cubit.state.expiresAt, now);

    await cubit.setCustom(meeting);
    expect(api.calls.single, (UserPresence.busy, 'Spotkanie', null));
  });

  test('błąd zapisu: wynik false, błąd w stanie, status bez zmian', () async {
    final api = FakeStatusApi()..error = const RcNetworkException('brak sieci');
    final cubit = StatusCubit(preferences: preferences, api: api);
    addTearDown(cubit.close);
    final before = cubit.state.status;

    expect(await cubit.setPresence(UserPresence.busy), isFalse);

    expect(cubit.state.failure, isNotNull);
    expect(cubit.state.status, before);
  });

  test('bez API statusów: zapis przez preferencje konta', () async {
    final cubit = StatusCubit(preferences: preferences);
    addTearDown(cubit.close);

    await cubit.setOwn(UserPresence.away, text: 'Obiad');
    await Future<void>.delayed(Duration.zero);

    expect(
      preferences.status,
      const OwnStatus(presence: UserPresence.away, text: 'Obiad'),
    );
    expect(cubit.state.status, preferences.status);
  });
}
