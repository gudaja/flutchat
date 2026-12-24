import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/media/location/location_strip.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/profile/profile_cubit.dart';
import 'package:flutchat/src/profile/second_factor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/profile_fakes.dart';
import '../room/fakes.dart' show FakeClock;

void main() {
  late FakeProfileRest rest;
  late StreamController<RealtimeEvent> events;
  late StreamController<ServerSettings> settings;
  late FakeClock clock;

  setUp(() {
    rest = FakeProfileRest();
    events = StreamController<RealtimeEvent>.broadcast(sync: true);
    settings = StreamController<ServerSettings>.broadcast(sync: true);
    clock = FakeClock();
  });

  Future<ProfileCubit> ready({
    ServerSettings serverSettings = testProfileSettings,
  }) async {
    final cubit = ProfileCubit(
      rest: rest,
      events: events.stream,
      settings: settings.stream,
      clock: clock,
    );
    addTearDown(cubit.close);
    settings.add(serverSettings);
    await pumpEventQueue();
    return cubit;
  }

  group('wczytanie', () {
    test('pola formularza z profilu, zasady z ustawień', () async {
      final cubit = await ready();
      final state = cubit.state;
      expect(state.status, ProfileStatus.ready);
      expect(state.name, 'Anna Nowak');
      expect(state.username, 'anna');
      expect(state.email, 'anna@example.com');
      expect(state.bio, 'Opis');
      expect(state.nickname, '');
      expect(state.isDirty, isFalse);
      expect(state.canSave, isFalse);
      expect(state.policy.rules, const [
        PasswordRule(PasswordRuleKind.minLength, 8),
        PasswordRule(PasswordRuleKind.number),
      ]);
      expect(state.rules.username, isTrue);
    });

    test('błąd, potem ponowienie', () async {
      rest.profileError = const RcNetworkException('brak sieci');
      final cubit = await ready();
      expect(cubit.state.status, ProfileStatus.failed);
      expect(cubit.state.failure, const Failure(FailureKind.network));
      rest.profileError = null;
      await cubit.retry();
      expect(cubit.state.status, ProfileStatus.ready);
      expect(cubit.state.failure, isNull);
    });

    test('ustawienia zabraniają zmian: pola nie trafiają do zmiany', () async {
      final cubit = await ready(
        serverSettings: const ServerSettings({
          'Accounts_AllowUsernameChange': false,
          'Accounts_AllowEmailChange': false,
        }),
      );
      cubit
        ..setUsername('inna')
        ..setEmail('inny@example.com');
      expect(cubit.state.change.isEmpty, isTrue);
      cubit.setName('Nowe');
      expect(cubit.state.change, const ProfileChange(name: 'Nowe'));
    });
  });

  group('nazwa użytkownika', () {
    test('wzorzec lokalnie, bez pytania serwera', () async {
      final cubit = await ready();
      cubit.setUsername('zła nazwa');
      expect(cubit.state.usernameCheck, UsernameCheck.invalid);
      cubit.setUsername('');
      expect(cubit.state.usernameCheck, UsernameCheck.empty);
      clock.advance(const Duration(seconds: 1));
      expect(rest.usernameChecks, isEmpty);
      expect(cubit.state.canSave, isFalse);
    });

    test('opóźnienie wpisywania: jedno pytanie o ostatnią nazwę', () async {
      final cubit = await ready();
      cubit
        ..setUsername('a')
        ..setUsername('an')
        ..setUsername('ann');
      expect(cubit.state.usernameCheck, UsernameCheck.checking);
      clock.advance(const Duration(milliseconds: 499));
      expect(rest.usernameChecks, isEmpty);
      clock.advance(const Duration(milliseconds: 1));
      await pumpEventQueue();
      expect(rest.usernameChecks, ['ann']);
      expect(cubit.state.usernameCheck, UsernameCheck.available);
      expect(cubit.state.canSave, isTrue);
    });

    test('zajęta, zablokowana, błąd serwera', () async {
      rest.usernames
        ..['bob'] = false
        ..['all'] = const RcApiException(
          'blocked',
          code: ProfileErrorCodes.blockedUsername,
        )
        ..['x1'] = const RcNetworkException('brak sieci');
      final cubit = await ready();
      Future<UsernameCheck> check(String name) async {
        cubit.setUsername(name);
        clock.advance(const Duration(seconds: 1));
        await pumpEventQueue();
        return cubit.state.usernameCheck;
      }

      expect(await check('bob'), UsernameCheck.taken);
      expect(cubit.state.canSave, isFalse);
      expect(await check('all'), UsernameCheck.blocked);
      expect(await check('x1'), UsernameCheck.failed);
      expect(cubit.state.canSave, isTrue, reason: 'serwer sprawdzi sam');
      cubit.setUsername('anna');
      expect(cubit.state.usernameCheck, UsernameCheck.unchanged);
    });

    test('spóźniona odpowiedź nie nadpisuje nowszej', () async {
      final slow = rest.usernameGates['wolna'] = Completer<void>();
      rest.usernames['zajeta'] = false;
      final cubit = await ready();
      cubit.setUsername('wolna');
      clock.advance(const Duration(seconds: 1));
      await pumpEventQueue();
      cubit.setUsername('zajeta');
      clock.advance(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(cubit.state.usernameCheck, UsernameCheck.taken);
      slow.complete();
      await pumpEventQueue();
      expect(cubit.state.usernameCheck, UsernameCheck.taken);
    });
  });

  group('walidacja formularza', () {
    test('hasło: niespełnione zasady i powtórzenie', () async {
      final cubit = await ready();
      cubit.setNewPassword('abc');
      expect(cubit.state.unmetPasswordRules, const [
        PasswordRule(PasswordRuleKind.minLength, 8),
        PasswordRule(PasswordRuleKind.number),
      ]);
      expect(cubit.state.canSave, isFalse);
      cubit.setNewPassword('abcdefg1');
      expect(cubit.state.unmetPasswordRules, isEmpty);
      expect(cubit.state.passwordsMatch, isFalse);
      expect(cubit.state.canSave, isFalse);
      cubit.setConfirmPassword('abcdefg1');
      expect(cubit.state.canSave, isTrue);
      expect(cubit.state.needsSecondFactor, isTrue);
    });

    test('e-mail, opis i pseudonim', () async {
      final cubit = await ready();
      cubit.setEmail('zły');
      expect(cubit.state.emailValid, isFalse);
      expect(cubit.state.canSave, isFalse);
      cubit.setEmail('');
      expect(cubit.state.emailMissing, isTrue);
      expect(cubit.state.canSave, isFalse);
      cubit
        ..setEmail('anna@example.com')
        ..setBio('x' * (maxBioLength + 1));
      expect(cubit.state.bioTooLong, isTrue);
      expect(cubit.state.canSave, isFalse);
      cubit
        ..setBio('krótko')
        ..setNickname('n' * (maxNicknameLength + 1));
      expect(cubit.state.nicknameTooLong, isTrue);
      expect(cubit.state.canSave, isFalse);
      cubit.setNickname(' Ksywa ');
      expect(cubit.state.canSave, isTrue);
      expect(
        cubit.state.change,
        const ProfileChange(bio: 'krótko', nickname: 'Ksywa'),
      );
    });

    test('pusty opis usuwa go, odrzucenie zmian przywraca profil', () async {
      final cubit = await ready();
      cubit.setBio('  ');
      expect(cubit.state.change, const ProfileChange(bio: ''));
      cubit.discard();
      expect(cubit.state.bio, 'Opis');
      expect(cubit.state.isDirty, isFalse);
    });
  });

  group('zapis', () {
    test('tylko zmienione pola, potem formularz równy profilowi', () async {
      final cubit = await ready();
      cubit
        ..setName('  Anna Kowalska ')
        ..setNickname('ania');
      expect(await cubit.save(), ProfileSaveResult.saved);
      expect(
        rest.updates.single.value,
        const ProfileChange(name: 'Anna Kowalska', nickname: 'ania'),
      );
      expect(rest.updates.single.twoFactor, isNull);
      expect(cubit.state.name, 'Anna Kowalska');
      expect(cubit.state.profile?.nickname, 'ania');
      expect(cubit.state.isDirty, isFalse);
      expect(await cubit.save(), ProfileSaveResult.invalid);
    });

    test('e-mail: prośba o hasło, złe hasło, dobre hasło', () async {
      const password = 'moje-haslo';
      rest.onUpdate = (change, code) {
        if (code == null) throw twoFactorRequired(TwoFactorMethod.password);
        if (code != TwoFactorCode.password(password)) {
          throw twoFactorRequired(TwoFactorMethod.password, invalid: true);
        }
        return applyChange(rest.current, change);
      };
      final cubit = await ready();
      cubit.setEmail('nowy@example.com');
      expect(cubit.state.needsSecondFactor, isTrue);
      expect(await cubit.save(), ProfileSaveResult.secondFactorRequired);
      expect(
        cubit.state.secondFactor,
        const SecondFactorPrompt(method: TwoFactorMethod.password),
      );
      expect(
        await cubit.confirmSecondFactor('zle'),
        ProfileSaveResult.secondFactorRequired,
      );
      expect(cubit.state.secondFactor?.invalidCode, isTrue);
      expect(
        await cubit.confirmSecondFactor(password),
        ProfileSaveResult.saved,
      );
      expect(rest.updates.last.twoFactor?.method, TwoFactorMethod.password);
      expect(rest.updates.last.twoFactor?.code, sha256Hex(password));
      expect(cubit.state.secondFactor, isNull);
      expect(cubit.state.profile?.email, 'nowy@example.com');
      expect(cubit.state.isDirty, isFalse);
      expect(cubit.state.toString(), isNot(contains(password)));
    });

    test('hasło z kodem TOTP; po zapisie pola haseł puste', () async {
      rest.onUpdate = (change, code) {
        if (code == null) throw twoFactorRequired(TwoFactorMethod.totp);
        return applyChange(rest.current, change);
      };
      final cubit = await ready();
      cubit
        ..setNewPassword('nowehaslo1')
        ..setConfirmPassword('nowehaslo1');
      expect(await cubit.save(), ProfileSaveResult.secondFactorRequired);
      expect(cubit.state.secondFactor?.method, TwoFactorMethod.totp);
      expect(
        await cubit.confirmSecondFactor(' 123 456 '),
        ProfileSaveResult.saved,
      );
      expect(rest.updates.last.twoFactor, const TwoFactorCode.totp('123456'));
      expect(rest.updates.last.value.newPassword, 'nowehaslo1');
      expect(cubit.state.newPassword, isEmpty);
      expect(cubit.state.confirmPassword, isEmpty);
    });

    test('kod e-mail: ponowne wysłanie to zapis bez kodu', () async {
      rest.onUpdate = (change, code) {
        if (code == null) throw twoFactorRequired(TwoFactorMethod.email);
        return applyChange(rest.current, change);
      };
      final cubit = await ready();
      cubit.setEmail('n@example.com');
      await cubit.save();
      expect(
        await cubit.resendEmailCode(),
        ProfileSaveResult.secondFactorRequired,
      );
      expect(rest.updates.map((u) => u.twoFactor), [null, null]);
      expect(
        await cubit.confirmSecondFactor('999999'),
        ProfileSaveResult.saved,
      );
      expect(rest.updates.last.twoFactor, const TwoFactorCode.email('999999'));
    });

    test('anulowanie potwierdzenia i pusty kod', () async {
      rest.onUpdate = (_, _) =>
          throw twoFactorRequired(TwoFactorMethod.password);
      final cubit = await ready();
      cubit.setEmail('n@example.com');
      await cubit.save();
      expect(await cubit.confirmSecondFactor('  '), ProfileSaveResult.invalid);
      cubit.cancelSecondFactor();
      expect(cubit.state.secondFactor, isNull);
      expect(await cubit.confirmSecondFactor('x'), ProfileSaveResult.invalid);
      expect(cubit.state.email, 'n@example.com', reason: 'formularz zostaje');
    });

    test('błąd serwera zostaje w stanie, formularz też', () async {
      rest.onUpdate = (_, _) => throw const RcApiException(
        'identity',
        code: ProfileErrorCodes.identity,
      );
      final cubit = await ready();
      cubit.setName('X');
      expect(await cubit.save(), ProfileSaveResult.failed);
      expect(
        cubit.state.failure,
        const Failure(FailureKind.server, code: ProfileErrorCodes.identity),
      );
      expect(cubit.state.name, 'X');
      expect(cubit.state.saving, isFalse);
    });

    test('częściowy zapis: po błędzie profil wczytany od nowa', () async {
      // Serwer zapisuje pola po kolei: opis już jest, adres zajęty.
      rest.onUpdate = (change, _) {
        rest.current = applyChange(
          rest.current,
          ProfileChange(bio: change.bio),
        );
        throw const RcApiException(
          'unavailable',
          code: ProfileErrorCodes.emailUnavailable,
        );
      };
      final cubit = await ready();
      cubit
        ..setBio('nowy opis')
        ..setEmail('zajety@example.com');
      expect(await cubit.save(), ProfileSaveResult.failed);
      await pumpEventQueue();
      expect(cubit.state.profile?.bio, 'nowy opis');
      expect(cubit.state.change.bio, isNull, reason: 'opis już zapisany');
      expect(cubit.state.change.email, 'zajety@example.com');
      expect(
        cubit.state.failure,
        const Failure(
          FailureKind.server,
          code: ProfileErrorCodes.emailUnavailable,
        ),
      );
    });

    test(
      'błąd po potwierdzeniu kończy zapis: bez okna i starego hasła',
      () async {
        rest.onUpdate = (change, code) {
          if (code == null) throw twoFactorRequired(TwoFactorMethod.password);
          throw const RcApiException(
            'same',
            code: ProfileErrorCodes.samePassword,
          );
        };
        final cubit = await ready();
        cubit
          ..setNewPassword('PierwszeHaslo1!')
          ..setConfirmPassword('PierwszeHaslo1!');
        expect(await cubit.save(), ProfileSaveResult.secondFactorRequired);
        expect(
          await cubit.confirmSecondFactor('haslo'),
          ProfileSaveResult.failed,
        );
        expect(cubit.state.secondFactor, isNull);
        expect(
          cubit.state.failure,
          const Failure(
            FailureKind.server,
            code: ProfileErrorCodes.samePassword,
          ),
        );
        // Ponowne potwierdzenie nie wysyła starej zmiany; zapis zaczyna się od nowa.
        cubit
          ..setNewPassword('DrugieHaslo2!')
          ..setConfirmPassword('DrugieHaslo2!');
        expect(
          await cubit.confirmSecondFactor('haslo'),
          ProfileSaveResult.invalid,
        );
        expect(rest.updates, hasLength(2));
        expect(await cubit.save(), ProfileSaveResult.secondFactorRequired);
        expect(rest.updates.last.value.newPassword, 'DrugieHaslo2!');
      },
    );

    test('drugi zapis w trakcie pierwszego jest pomijany', () async {
      final gate = Completer<void>();
      rest.onUpdate = (change, _) async {
        await gate.future;
        return applyChange(rest.current, change);
      };
      final cubit = await ready();
      cubit.setName('X');
      final first = cubit.save();
      expect(cubit.state.saving, isTrue);
      expect(await cubit.save(), ProfileSaveResult.ignored);
      gate.complete();
      expect(await first, ProfileSaveResult.saved);
      expect(rest.updates, hasLength(1));
    });
  });

  group('na żywo', () {
    test(
      'zmiana z innego urządzenia: nieruszane pola idą za profilem',
      () async {
        final cubit = await ready();
        cubit.setBio('Mój nowy opis');
        rest.current = applyChange(
          rest.current,
          const ProfileChange(name: 'Zmienione', bio: 'Opis z telefonu'),
        );
        events.add(const OwnUserChanged({'name': 'Zmienione'}));
        await pumpEventQueue();
        expect(rest.profileCalls, 2);
        expect(cubit.state.name, 'Zmienione');
        expect(cubit.state.bio, 'Mój nowy opis');
        expect(cubit.state.profile?.bio, 'Opis z telefonu');
      },
    );

    test('preferencje i status nie odświeżają profilu', () async {
      await ready();
      events
        ..add(const OwnUserChanged({'settings.preferences.sendOnEnter': 'x'}))
        ..add(const OwnUserChanged({'status': 'away'}));
      await pumpEventQueue();
      expect(rest.profileCalls, 1);
    });

    test('updateAvatar z moją nazwą podbija wersję, cudzy nie', () async {
      final cubit = await ready();
      events.add(const AvatarChanged(username: 'bob', etag: 'e0'));
      expect(cubit.state.avatarRevision, 0);
      events.add(const AvatarChanged(username: 'anna', etag: 'e1'));
      expect(cubit.state.avatarRevision, 1);
      expect(cubit.state.profile?.avatarETag, 'e1');
      // Przywrócenie domyślnego: zdarzenie bez etagu.
      events.add(const AvatarChanged(username: 'anna'));
      expect(cubit.state.avatarRevision, 2);
      expect(cubit.state.profile?.avatarETag, isNull);
    });
  });

  group('awatar', () {
    test('plik, adres, domyślny: każdy sukces podbija wersję', () async {
      final cubit = await ready();
      expect(
        await cubit.setAvatarFromFile(
          fileName: 'ja.png',
          length: 3,
          read: () => Stream.value([1, 2, 3]),
        ),
        isTrue,
      );
      expect(
        await cubit.setAvatarFromUrl(' https://example.com/a.png '),
        isTrue,
      );
      expect(await cubit.resetAvatar(), isTrue);
      expect(rest.avatarCalls, [
        'file:ja.png:3',
        'url:https://example.com/a.png',
        'reset',
      ]);
      expect(cubit.state.avatarRevision, 3);
    });

    test('zły adres bez żądania, błąd serwera w stanie', () async {
      final cubit = await ready();
      expect(await cubit.setAvatarFromUrl('ftp://x/a.png'), isFalse);
      expect(await cubit.setAvatarFromUrl('nie adres'), isFalse);
      expect(rest.avatarCalls, isEmpty);
      expect(
        cubit.state.avatarFailure?.code,
        ProfileErrorCodes.invalidAvatarUrl,
      );

      rest.avatarError = const RcApiException(
        'bad',
        code: ProfileErrorCodes.invalidAvatarUrl,
      );
      expect(await cubit.setAvatarFromUrl('http://127.0.0.1/a.png'), isFalse);
      expect(cubit.state.avatarBusy, isFalse);
      expect(cubit.state.avatarRevision, 0);
    });

    test('serwer zabrania zmiany awatara: bez żądania', () async {
      final cubit = await ready(
        serverSettings: const ServerSettings({
          'Accounts_AllowUserAvatarChange': false,
        }),
      );
      expect(await cubit.resetAvatar(), isFalse);
      expect(rest.avatarCalls, isEmpty);
    });

    test(
      'zdjęcie na awatar traci położenie, zanim trafi do podglądu',
      () async {
        final cubit = await ready();
        final photo = File('test/fixtures/location/gps.jpg').readAsBytesSync();
        expect(
          stripLocationInMemory(photo).status,
          LocationStripStatus.cleaned,
          reason: 'wzorzec ma położenie',
        );
        expect(
          await cubit.chooseAvatarFile(BytesMediaSource('a.jpg', photo)),
          isNull,
        );
        final draft = cubit.state.avatarDraft! as AvatarFileDraft;
        expect(draft.bytes, hasLength(photo.length));
        expect(
          stripLocationInMemory(draft.bytes).status,
          LocationStripStatus.unchanged,
        );
      },
    );

    test(
      'wybór to podgląd: zapis dopiero z profilem, potem bez szkicu',
      () async {
        final cubit = await ready();
        final png = Uint8List.fromList([1, 2, 3]);
        expect(
          await cubit.chooseAvatarFile(BytesMediaSource('a.png', png)),
          isNull,
        );
        expect(cubit.state.avatarDraft, isA<AvatarFileDraft>());
        expect(cubit.state.isDirty, isTrue);
        expect(rest.avatarCalls, isEmpty);
        cubit.setBio('Nowy opis');
        expect(await cubit.save(), ProfileSaveResult.saved);
        expect(
          rest.updates.single.value,
          const ProfileChange(bio: 'Nowy opis'),
        );
        expect(rest.avatarCalls, ['file:a.png:3']);
        expect(cubit.state.avatarDraft, isNull);
        expect(cubit.state.avatarRevision, 1);
        expect(cubit.state.isDirty, isFalse);
      },
    );

    test('sam awatar: adres, propozycja, domyślny; porzucenie', () async {
      final cubit = await ready();
      expect(cubit.chooseAvatarUrl('ftp://x.pl/a.png'), isFalse);
      expect(
        cubit.state.avatarFailure?.code,
        ProfileErrorCodes.invalidAvatarUrl,
      );
      expect(cubit.chooseAvatarUrl(' https://x.pl/a.png '), isTrue);
      expect(cubit.state.avatarFailure, isNull);
      cubit.clearAvatarDraft();
      expect(cubit.state.isDirty, isFalse);
      cubit.chooseAvatarReset();
      expect(await cubit.save(), ProfileSaveResult.saved);
      expect(cubit.chooseAvatarUrl('https://x.pl/b.png'), isTrue);
      expect(await cubit.save(), ProfileSaveResult.saved);
      expect(rest.avatarCalls, ['reset', 'url:https://x.pl/b.png']);
      expect(rest.updates, isEmpty);
    });

    test('plik za duży albo nie obraz: odrzucony bez szkicu', () async {
      final cubit = await ready(
        serverSettings: const ServerSettings({'FileUpload_MaxFileSize': 2}),
      );
      final bytes = Uint8List.fromList([1, 2, 3]);
      expect(
        await cubit.chooseAvatarFile(BytesMediaSource('a.png', bytes)),
        UploadRejection.tooLarge,
      );
      settings.add(const ServerSettings({}));
      expect(
        await cubit.chooseAvatarFile(BytesMediaSource('a.svg', bytes)),
        UploadRejection.typeNotAllowed,
      );
      expect(
        await cubit.chooseAvatarFile(BytesMediaSource('a.pdf', bytes)),
        UploadRejection.typeNotAllowed,
      );
      expect(cubit.state.avatarDraft, isNull);
    });

    test('awatar po drugim składniku, błąd awatara zostawia szkic', () async {
      final cubit = await ready();
      var asked = false;
      rest.onUpdate = (change, code) {
        if (code == null) {
          asked = true;
          throw twoFactorRequired(TwoFactorMethod.password);
        }
        return applyChange(rest.current, change);
      };
      cubit
        ..setEmail('nowy@example.com')
        ..chooseAvatarReset();
      expect(await cubit.save(), ProfileSaveResult.secondFactorRequired);
      expect(asked, isTrue);
      expect(rest.avatarCalls, isEmpty);
      rest.avatarError = const RcNetworkException('brak sieci');
      expect(
        await cubit.confirmSecondFactor('haslo'),
        ProfileSaveResult.failed,
      );
      expect(rest.avatarCalls, ['reset']);
      expect(cubit.state.avatarDraft, isA<AvatarResetDraft>());
      expect(cubit.state.avatarFailure, const Failure(FailureKind.network));
    });
  });

  group('pola własne', () {
    const fields = ServerSettings({
      'Accounts_CustomFields':
          '{"dzial":{"type":"select","options":["IT","HR"],"defaultValue":"IT"},'
          '"pokoj":{"type":"text","required":true,"maxLength":4}}',
    });

    test('bez zmian nic nie idzie; zmiana wysyła komplet pól', () async {
      rest.current = applyChange(testProfile, const ProfileChange());
      final cubit = await ready(serverSettings: fields);
      final [dzial, pokoj] = cubit.state.customFieldDefinitions;
      expect(cubit.state.customField(dzial), 'IT');
      expect(cubit.state.customField(pokoj), '');
      expect(cubit.state.isDirty, isFalse);
      expect(cubit.state.customFieldErrors, isEmpty);
      cubit.setCustomField('dzial', 'HR');
      expect(cubit.state.customFieldErrors, {
        'pokoj': CustomFieldError.required,
      });
      expect(cubit.state.canSave, isFalse);
      cubit.setCustomField('pokoj', '12345');
      expect(cubit.state.customFieldErrors, {
        'pokoj': CustomFieldError.tooLong,
      });
      cubit.setCustomField('pokoj', '101');
      expect(cubit.state.canSave, isTrue);
      expect(
        cubit.state.change,
        const ProfileChange(customFields: {'dzial': 'HR', 'pokoj': '101'}),
      );
    });

    test('odmowa serwera przy polu: które pole i dlaczego (NAP-04)', () async {
      rest.onUpdate = (change, code) => throw const RcApiException(
        'x',
        code: AccountAccessErrorCodes.customField,
        serverReason: 'Min length of field pokoj 3',
      );
      final cubit = await ready(serverSettings: fields);
      cubit.setCustomField('pokoj', '7');

      expect(await cubit.save(), ProfileSaveResult.failed);
      final rejection = cubit.state.customFieldRejection!;
      expect(rejection.field.name, 'pokoj');
      expect(rejection.error, CustomFieldError.tooShort);
      expect(rejection.limit, 3);

      // Inne pole nie gasi odmowy; poprawka tego pola tak.
      cubit.setCustomField('dzial', 'HR');
      expect(cubit.state.customFieldRejection, isNotNull);
      cubit.setCustomField('pokoj', '101');
      expect(cubit.state.customFieldRejection, isNull);
    });

    test('po zapisie pola idą za profilem', () async {
      rest.onUpdate = (change, code) => UserProfile(
        id: 'u1',
        username: 'anna',
        name: 'Anna Nowak',
        emails: testProfile.emails,
        bio: 'Opis',
        hasPassword: true,
        customFields: change.customFields ?? const {},
      );
      final cubit = await ready(serverSettings: fields);
      cubit
        ..setCustomField('dzial', 'HR')
        ..setCustomField('pokoj', '7');
      expect(await cubit.save(), ProfileSaveResult.saved);
      expect(cubit.state.customFields, isEmpty);
      expect(cubit.state.profile?.customFields, {'dzial': 'HR', 'pokoj': '7'});
      expect(cubit.state.isDirty, isFalse);
      cubit.setCustomField('pokoj', '8');
      cubit.discard();
      expect(
        cubit.state.customField(cubit.state.customFieldDefinitions[1]),
        '7',
      );
    });
  });
}
