import 'dart:async';

import 'package:flutchat/src/preferences/appearance_sync.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencje serwera sterowane z testu; zapis można zablokować błędem.
class _Server implements PreferencesRepository {
  _Server([Map<String, Object?> initial = const {}])
    : _value = UserPreferences(initial);

  UserPreferences _value;
  final _changes = StreamController<UserPreferences>.broadcast();
  final writes = <Map<String, Object?>>[];
  bool offline = false;

  /// Zmiana z innego urządzenia.
  void changeElsewhere(Map<String, Object?> changes) {
    _value = _value.merge(changes);
    _changes.add(_value);
  }

  @override
  UserPreferences get preferences => _value;

  @override
  Stream<UserPreferences> watchPreferences() async* {
    yield _value;
    yield* _changes.stream;
  }

  @override
  Future<void> updatePreferences(Map<String, Object?> changes) async {
    writes.add(changes);
    if (offline) throw const RcNetworkException('brak sieci');
    _value = _value.merge(changes);
    _changes.add(_value);
  }

  @override
  OwnStatus get status => const OwnStatus();

  @override
  Stream<OwnStatus> watchStatus() => const Stream.empty();

  @override
  Future<void> setStatus(UserPresence presence, {String? text}) async {}

  @override
  Future<void> refresh() async {}
}

void main() {
  late SettingsStore store;
  late SettingsCubit settings;

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<AppearanceSync> start(
    _Server server, {
    Stream<void>? reconnects,
    String accountKey = 'konto',
    bool Function()? pushLocalChanges,
  }) async {
    final sync = AppearanceSync(
      preferences: server,
      settings: settings,
      store: store,
      accountKey: accountKey,
      reconnects: reconnects,
      pushLocalChanges: pushLocalChanges,
    );
    addTearDown(sync.close);
    for (var i = 0; i < 5; i++) {
      await settle();
    }
    return sync;
  }

  Future<void> restart() async {
    await settings.close();
    final prefs = await SharedPreferences.getInstance();
    store = SettingsStore(prefs);
    settings = SettingsCubit(store);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = SettingsStore(await SharedPreferences.getInstance());
    settings = SettingsCubit(store);
  });

  tearDown(() => settings.close());

  test('wartości serwera: motyw, wariant czarny i skala', () {
    expect(themeToServer(AppThemeMode.black), 'dark');
    expect(themeFromServer('dark', AppThemeMode.black), AppThemeMode.black);
    expect(themeFromServer('dark', AppThemeMode.light), AppThemeMode.dark);
    expect(
      themeFromServer('high-contrast', AppThemeMode.light),
      AppThemeMode.highContrast,
    );
    expect(
      themeFromServer('cokolwiek', AppThemeMode.dark),
      AppThemeMode.system,
    );
    expect(fontScaleFromServer('112.5%'), 1.125);
    expect(fontScaleFromServer('20px'), 1.25);
    expect(fontScaleFromServer('xx'), 1);
    expect(fontScaleFromServer('900%'), 2);
    expect(fontScaleToServer(1.125), '112.5%');
    expect(fontScaleToServer(1), '100%');
  });

  test('pierwsze logowanie: wartość serwera trafia na urządzenie', () async {
    final server = _Server({
      PreferenceKeys.themeAppearence: 'dark',
      fontSizePreference: '125%',
    });
    await start(server);

    expect(settings.state.themeMode, AppThemeMode.dark);
    expect(settings.state.fontScale, 1.25);
    expect(server.writes, isEmpty);
  });

  test('serwer bez wartości dostaje wybór z urządzenia', () async {
    await settings.setThemeMode(AppThemeMode.light);
    final server = _Server();
    await start(server);

    expect(server.writes, [
      {PreferenceKeys.themeAppearence: 'light'},
    ]);
    expect(settings.state.themeMode, AppThemeMode.light);
  });

  test('kilka kont: motyw jednego konta nie trafia na serwer drugiego '
      '(KS-06)', () async {
    final first = _Server({PreferenceKeys.themeAppearence: 'dark'});
    final second = _Server({PreferenceKeys.themeAppearence: 'light'});
    final a = await start(
      first,
      accountKey: 'a',
      pushLocalChanges: () => false,
    );
    expect(settings.state.themeMode, AppThemeMode.dark);
    await a.close();

    // Przełączenie na drugie konto: jego serwer wygrywa z urządzeniem.
    final b = await start(
      second,
      accountKey: 'b',
      pushLocalChanges: () => false,
    );
    expect(settings.state.themeMode, AppThemeMode.light);
    await b.close();

    // I z powrotem: pierwsze konto ma znowu swój motyw, a nikt nic nie zapisał.
    await start(first, accountKey: 'a', pushLocalChanges: () => false);
    expect(settings.state.themeMode, AppThemeMode.dark);
    expect(first.writes, isEmpty);
    expect(second.writes, isEmpty);
  });

  test('po wylogowaniu drugiego konta motyw z jego serwera nie nadpisuje '
      'wyboru pierwszego (f37)', () async {
    final first = _Server();
    final second = _Server();
    var multiple = false;
    bool push() => !multiple;

    // Jedno konto: wybór użytkownika idzie na jego serwer.
    final a = await start(first, accountKey: 'a', pushLocalChanges: push);
    await a.setThemeMode(AppThemeMode.highContrast);
    await a.setFontScale(1.5);
    await settle();
    await a.close();

    // Drugie konto bez zapisanego wyglądu: urządzenie idzie za jego serwerem.
    multiple = true;
    final b = await start(second, accountKey: 'b', pushLocalChanges: push);
    expect(settings.state.themeMode, AppThemeMode.system);
    await b.close();

    // Wylogowanie drugiego konta: znowu jedno konto, a jego serwer się nie zmienił.
    multiple = false;
    await start(first, accountKey: 'a', pushLocalChanges: push);

    expect(settings.state.themeMode, AppThemeMode.highContrast);
    expect(settings.state.fontScale, 1.5);
    expect(first.preferences.themeAppearance, 'high-contrast');
    expect(first.preferences[fontSizePreference], '150%');
    expect(first.writes, hasLength(2));
    expect(second.writes, isEmpty);
  });

  test('kilka kont: wybór użytkownika i tak idzie na serwer', () async {
    final server = _Server({PreferenceKeys.themeAppearence: 'dark'});
    final sync = await start(server, pushLocalChanges: () => false);

    await sync.setThemeMode(AppThemeMode.light);
    await settle();

    expect(server.preferences.themeAppearance, 'light');
  });

  test('wybór na urządzeniu idzie na serwer; czarny jako ciemny', () async {
    final server = _Server({PreferenceKeys.themeAppearence: 'auto'});
    final sync = await start(server);

    await sync.setThemeMode(AppThemeMode.black);
    await sync.setFontScale(1.5);
    await settle();

    expect(settings.state.themeMode, AppThemeMode.black);
    expect(server.preferences.themeAppearance, 'dark');
    expect(server.preferences[fontSizePreference], '150%');
  });

  test('zmiana na innym urządzeniu przychodzi na żywo', () async {
    final server = _Server({PreferenceKeys.themeAppearence: 'light'});
    await start(server);

    server.changeElsewhere({PreferenceKeys.themeAppearence: 'high-contrast'});
    await settle();
    await settle();

    expect(settings.state.themeMode, AppThemeMode.highContrast);
  });

  group('konflikt serwer–urządzenie', () {
    test('zmiana bez sieci czeka i idzie po połączeniu', () async {
      final server = _Server({PreferenceKeys.themeAppearence: 'light'})
        ..offline = true;
      final reconnects = StreamController<void>();
      final sync = await start(server, reconnects: reconnects.stream);

      await sync.setThemeMode(AppThemeMode.dark);
      await settle();
      expect(settings.state.themeMode, AppThemeMode.dark);
      expect(server.preferences.themeAppearance, 'light');
      // Bez połączenia nie ponawia przy każdej wartości z serwera.
      expect(server.writes, hasLength(1));

      server.offline = false;
      reconnects.add(null);
      await settle();
      await settle();

      expect(server.preferences.themeAppearance, 'dark');
      expect(settings.state.themeMode, AppThemeMode.dark);
      await reconnects.close();
    });

    test('zmiana w toku po ponownym starcie, serwer bez zmian: wygrywa '
        'urządzenie', () async {
      final server = _Server({PreferenceKeys.themeAppearence: 'light'})
        ..offline = true;
      final sync = await start(server);
      await sync.setThemeMode(AppThemeMode.dark);
      await sync.close();

      await restart();
      server.offline = false;
      await start(server);

      expect(server.preferences.themeAppearance, 'dark');
      expect(settings.state.themeMode, AppThemeMode.dark);
    });

    test(
      'serwer zmieniony w tym czasie gdzie indziej: wygrywa serwer',
      () async {
        final server = _Server({PreferenceKeys.themeAppearence: 'light'})
          ..offline = true;
        final sync = await start(server);
        await sync.setThemeMode(AppThemeMode.dark);
        await sync.close();

        server
          ..offline = false
          ..changeElsewhere({PreferenceKeys.themeAppearence: 'high-contrast'});
        await restart();
        await start(server);

        expect(settings.state.themeMode, AppThemeMode.highContrast);
        expect(server.preferences.themeAppearance, 'high-contrast');
        // Zmiana z urządzenia przepadła: nie trafia już na serwer.
        expect(server.writes.last, {PreferenceKeys.themeAppearence: 'dark'});
        expect(server.writes, hasLength(1));
      },
    );
  });
}
