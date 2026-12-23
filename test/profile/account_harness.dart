import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/l10n/generated/app_localizations.g.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/profile/account_nav.dart';
import 'package:flutchat/src/profile/own_account_cubit.dart';
import 'package:flutchat/src/profile/profile_cubit.dart';
import 'package:flutchat/src/profile/profile_page.dart';
import 'package:flutchat/src/profile/security_page.dart';
import 'package:flutchat/src/profile/two_factor_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/profile_fakes.dart';

/// Atrapa operacji na własnym koncie z zapisem wywołań (bez haseł: tylko ich długość).
class FakeOwnAccountApi implements RcOwnAccountApi {
  final calls = <String>[];

  /// Składniki przekazane do usunięcia, do sprawdzenia w teście.
  final deleteCredentials = <String>[];

  /// Kolejne odpowiedzi na usunięcie: wyjątek albo null (sukces).
  final deleteResults = <RcException?>[];
  RcException? error;
  List<AvatarSuggestion> suggestions = const [];

  @override
  Future<void> sendVerificationEmail(String email) async {
    calls.add('verify:$email');
    if (error case final RcException e) throw e;
  }

  @override
  Future<void> logoutOtherClients() async {
    calls.add('logoutOthers');
    if (error case final RcException e) throw e;
  }

  @override
  Future<void> deleteOwnAccount(
    String passwordOrUsername, {
    bool confirmRelinquish = false,
  }) async {
    calls.add('delete:$confirmRelinquish');
    deleteCredentials.add(passwordOrUsername);
    final result = deleteResults.isEmpty ? null : deleteResults.removeAt(0);
    if (result != null) throw result;
  }

  @override
  Future<List<AvatarSuggestion>> avatarSuggestions() async => suggestions;
}

/// Wybór pliku bez okna systemowego.
class FakePicker implements MediaPicker {
  FakePicker([this.files = const []]);

  List<MediaSource> files;

  @override
  Future<List<MediaSource>> pick({
    MediaPickKind kind = MediaPickKind.any,
    bool multiple = true,
  }) async => files;

  @override
  Future<List<MediaSource>> paste() async => const [];
}

/// Obraz PNG 1×1.
final pngPixel = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, //
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0, //
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00, //
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82, //
]);

/// Cubity stron konta na atrapach.
class AccountDeps {
  AccountDeps({
    UserProfile profile = testProfile,
    this.settings = testProfileSettings,
  }) : rest = FakeProfileRest(profile);

  final FakeProfileRest rest;
  final own = FakeOwnAccountApi();
  final events = StreamController<RealtimeEvent>.broadcast();
  final settingsStream = StreamController<ServerSettings>.broadcast();
  ServerSettings settings;
  final guard = AccountLeaveGuard();
  final deletions = <String>[];

  late final ProfileCubit profile = ProfileCubit(
    rest: rest,
    events: events.stream,
    settings: _settings(),
    usernameDebounce: Duration.zero,
  );
  late final TwoFactorCubit twoFactor = TwoFactorCubit(
    rest: rest,
    events: events.stream,
    settings: _settings(),
  );
  late final OwnAccountCubit ownAccount = OwnAccountCubit(
    api: own,
    runDeletion: (delete) async {
      await delete();
      deletions.add('wylogowanie');
      return true;
    },
  );

  Stream<ServerSettings> _settings() async* {
    yield settings;
    yield* settingsStream.stream;
  }

  /// Zamyka cubity po teście (bez czekania: strefa testu widżetów).
  void dispose() {
    unawaited(profile.close());
    unawaited(twoFactor.close());
    unawaited(ownAccount.close());
    unawaited(events.close());
    unawaited(settingsStream.close());
  }
}

/// Strona profilu nad cubitami z [deps].
Widget profileScreen(
  AccountDeps deps, {
  bool allowDelete = true,
  MediaPicker? picker,
  Object? erasureType,
}) => MultiBlocProvider(
  providers: [
    BlocProvider.value(value: deps.profile),
    BlocProvider.value(value: deps.ownAccount),
  ],
  child: ProfileView(
    ownAccount: true,
    allowDeleteAccount: allowDelete,
    messageErasureType: erasureType,
    leaveGuard: deps.guard,
    picker: picker ?? FakePicker(),
  ),
);

/// Strona bezpieczeństwa nad cubitami z [deps].
Widget securityScreen(AccountDeps deps) => MultiBlocProvider(
  providers: [
    BlocProvider.value(value: deps.profile),
    BlocProvider.value(value: deps.twoFactor),
  ],
  child: SecurityView(leaveGuard: deps.guard),
);

/// Aplikacja testowa z polskimi tekstami i motywem.
Widget accountApp(Widget screen, {RcThemeBundle? theme, double scale = 1}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(theme ?? RcThemes.light()),
      themeAnimationDuration: Duration.zero,
      locale: const Locale('pl'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(body: screen),
    );

/// Okno o podanej szerokości (i wysokości), przywracane po teście.
void setWindow(WidgetTester tester, double width, [double height = 900]) {
  tester.view
    ..physicalSize = Size(width, height)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Przewija do [finder] i go klika.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}
