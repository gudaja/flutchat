import 'dart:typed_data';

import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fakes.dart';

void main() {
  late MockRestApi api;
  late MockRealtime realtime;
  late FakeAccountRepository data;
  late MemoryMediaCache mediaCache;
  late Account account;

  setUp(() {
    api = MockRestApi();
    when(() => api.session).thenReturn(testSession());
    realtime = MockRealtime();
    when(() => realtime.statusChanges).thenAnswer((_) => const Stream.empty());
    // Uprawnienia słuchają też zdarzeń (`permissions-changed`, `roles-change`).
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    data = FakeAccountRepository(rooms: FakeRoomRepository());
    mediaCache = MemoryMediaCache();
    account = testAccount(
      api: api,
      realtime: realtime,
      data: data,
      mediaCache: mediaCache,
      log: data.calls,
    );
  });

  test('uprawnienia, pliki, emoji, obecność i szkice: jedne na konto', () {
    expect(account.permissions, same(account.permissions));
    expect(account.media, same(account.media));
    expect(account.emoji, same(account.emoji));
    expect(account.presence, same(account.presence));
    expect(account.drafts, same(account.drafts));
  });

  test('uprawnienia powstają dopiero przy pierwszym użyciu', () async {
    await account.close();

    verifyNever(() => realtime.statusChanges);
    expect(data.calls, ['stop']);
  });

  test('zamknięcie konta zamyka emoji i uprawnienia przed danymi', () async {
    final permissions = account.permissions;
    final emoji = account.emoji;
    final uploads = account.media.uploads;

    await account.close();

    expect(permissions.isClosed, isTrue);
    expect(emoji.isClosed, isTrue);
    expect(
      () => uploads.add('r1', BytesMediaSource('a.txt', Uint8List(1))),
      throwsStateError,
    );
    expect(data.calls, ['stop']);
  });

  test('po zamknięciu konto nie tworzy nowych obiektów', () async {
    final media = account.media;
    await account.close();

    expect(() => account.permissions, throwsStateError);
    expect(() => account.emoji, throwsStateError);
    // Utworzone wcześniej zostają dostępne (np. dla ekranu, który właśnie znika).
    expect(account.media, same(media));
  });

  test('wylogowanie czyści dane i pamięć otwartych plików', () async {
    await mediaCache.write('k', CachedMedia(Uint8List.fromList([1, 2, 3])));
    account.media;

    await account.wipe();

    expect(await mediaCache.read('k'), isNull);
    expect(data.calls, ['wipe']);
  });

  test(
    'wylogowanie czyści pamięć plików, których konto nie otworzyło',
    () async {
      await account.wipe();

      expect(data.calls, ['wipe', 'wipe media']);
    },
  );
}
