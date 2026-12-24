/// Przeniesienie historii (ARC-04, ARC-10) na żywym, jednorazowym serwerze z E2EE: dwa
/// „urządzenia” jednego konta (`openAccount` na osobnych plikach bazy i katalogach kopii),
/// plik archiwum zapisany jak na komputerze (`writeArchiveFile`, warstwa pod oknem zapisu).
///
/// Urządzenie A: archiwum z kopiami wszystkich plików bez limitu, pokój z małym plikiem
/// i plikiem 310 MiB, pokój szyfrowany z plikiem (wysłanym przez drugiego członka) i pokój,
/// z którego serwer usunął wiadomości po terminie (własna polityka pokoju). Eksport z kopiami,
/// potem nowe wiadomości i nowy pokój na serwerze. Urządzenie B (nowe logowanie, pusta baza):
/// przywrócenie przed podaniem hasła E2E, potem hasło: klucz pliku wraca z zachowanego
/// szyfrogramu i plik otwiera się z kopii bez sieci. Po włączeniu archiwum automat pobiera
/// resztę historii, a wiadomości usunięte przez serwer zostają. Pamięć procesu (RSS) jest
/// próbkowana w trakcie eksportu i przywracania.
///
/// Test włącza na czas próby `RetentionPolicy_Enabled` z zadaniem co minutę bez objęcia
/// rodzajów pokoi (serwer czyści tylko pokoje z własną polityką, czyli pokój testu) i podnosi
/// `FileUpload_MaxFileSize`; na końcu przywraca ustawienia i usuwa konta i pokoje.
///
/// `RC_TRANSFER_URL=… RC_TRANSFER_PASSWORD=… flutter test -t live
/// test/local_search/archive_transfer_live_test.dart`, opcjonalnie `RC_TRANSFER_ADMIN`
/// (domyślnie `rcadmin`).
@Tags(['live'])
@Timeout(Duration(minutes: 9))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/local_search/archive_transfer.dart';
import 'package:flutchat/src/local_search/archive_write_io.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_rest/rc_rest.dart';

final _env = Platform.environment;
final _url = _env['RC_TRANSFER_URL'];
final _password = _env['RC_TRANSFER_PASSWORD'];
final _admin = _env['RC_TRANSFER_ADMIN'] ?? 'rcadmin';

const _bigSize = 310 * 1024 * 1024;
const _unlimited = KeptFilesSettings(
  mode: KeptFilesMode.all,
  maxBytes: null,
  maxFileBytes: null,
);

void _log(String text) =>
    // ignore: avoid_print
    print('przeniesienie na żywo: $text');

Future<void> _eventually(
  String what,
  Future<String?> Function() check, {
  Duration timeout = const Duration(minutes: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (true) {
    final left = await check();
    if (left == null) return;
    if (DateTime.now().isAfter(deadline)) {
      fail('$what: $left po ${timeout.inSeconds} s');
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
}

/// Wywołania administratora (ustawienia z potwierdzeniem hasłem jak w kliencie web).
final class _Admin {
  _Admin(this.session, this.password);

  final Session session;
  final String password;

  Future<Json> call(
    String method,
    String endpoint, {
    Json? body,
    bool confirm = false,
  }) async {
    final http = HttpClient();
    try {
      final request = await http.openUrl(
        method,
        session.baseUrl.replace(
          pathSegments: [
            ...session.baseUrl.pathSegments.where((s) => s.isNotEmpty),
            'api',
            'v1',
            ...endpoint.split('/'),
          ],
        ),
      );
      request.headers
        ..set('X-User-Id', session.userId)
        ..set('X-Auth-Token', session.authToken);
      if (confirm) {
        request.headers
          ..set('x-2fa-method', 'password')
          ..set('x-2fa-code', sha256Hex(password));
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      if (response.statusCode >= 300) {
        throw StateError('$endpoint: HTTP ${response.statusCode}');
      }
      return text.isEmpty ? const {} : jsonDecode(text) as Json;
    } finally {
      http.close(force: true);
    }
  }

  Future<Object?> setting(String id) async =>
      (await call('GET', 'settings/$id'))['value'];

  Future<void> setSetting(String id, Object? value) =>
      call('POST', 'settings/$id', body: {'value': value}, confirm: true);
}

/// Liczy pobrania z serwera: kopia ma zastąpić sieć.
final class _CountingMedia implements RcMediaClient {
  _CountingMedia(this.inner);

  final RcMediaClient inner;
  final opened = <Uri>[];

  @override
  bool isTrusted(Uri url) => inner.isTrusted(url);

  @override
  Future<MediaResponse> open(Uri url, {RcCancelToken? cancel}) {
    opened.add(url);
    return inner.open(url, cancel: cancel);
  }
}

/// Najwyższy RSS procesu ponad wartość z chwili utworzenia.
final class _Rss {
  _Rss() : base = ProcessInfo.currentRss {
    peak = base;
    _timer = Timer.periodic(const Duration(milliseconds: 20), (_) {
      peak = max(peak, ProcessInfo.currentRss);
    });
  }

  final int base;
  late int peak;
  late final Timer _timer;

  int stop() {
    _timer.cancel();
    peak = max(peak, ProcessInfo.currentRss);
    return peak - base;
  }
}

String _mb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';

/// Urządzenie: konto aplikacji na własnym pliku bazy i pliki w osobnym katalogu.
final class _Device {
  _Device._(this.account, this.media, this.network, this._dio);

  static Future<_Device> open(
    Session session,
    RcServerApi serverApi,
    Directory dir,
  ) async {
    await dir.create(recursive: true);
    final account = await openAccount(
      session,
      serverApi: serverApi,
      onTokenRejected: () => fail('Token odrzucony'),
      executor: NativeDatabase(File('${dir.path}/konto.sqlite')),
      e2eKeys: MemoryE2eKeyStore(),
    );
    final dio = DioMediaClient(
      session,
      ServerMediaUrls.fromSettings(
        session.baseUrl,
        (account.data as SyncedAccount).settings,
      ),
    );
    final network = _CountingMedia(dio);
    final media = AccountMedia(
      session: session,
      api: account.api,
      settings: () => (account.data as SyncedAccount).settings,
      client: network,
      cacheRoot: '${dir.path}/media',
      clearImages: () {},
      archive: (account.data as SyncedAccount).archive,
      changes: (account.data as SyncedAccount).search.watchChanges(),
    );
    await account.data.start();
    return _Device._(account, media, network, dio);
  }

  final Account account;
  final AccountMedia media;
  final _CountingMedia network;
  final DioMediaClient _dio;

  SyncedAccount get data => account.data as SyncedAccount;
  MessageArchive get archive => data.archive;
  KeptFiles get kept => media.kept!;

  ArchiveTransfer transfer() => ArchiveTransfer(
    archive: archive,
    server: account.session.baseUrl,
    userId: account.session.userId,
    kept: kept,
    keeper: media.keeper,
  );

  /// Wiadomości pokoju w bazie: id → czy zarchiwizowana (usunięta na serwerze).
  Future<Map<String, bool>> stored(String rid) async {
    final rows = await data.database
        .customSelect(
          'SELECT id, archived_at FROM messages WHERE rid = ?',
          variables: [Variable.withString(rid)],
        )
        .get();
    return {
      for (final row in rows)
        row.read<String>('id'): row.readNullable<int>('archived_at') != null,
    };
  }

  Future<Message?> message(String rid, String id) async {
    final timeline = await account.data.messages.watchTimeline(rid).first;
    return timeline.where((m) => m.id == id).firstOrNull;
  }

  Future<void> close() async {
    await media.close();
    _dio.close(force: true);
    await account.close();
  }
}

/// Plik [size] bajtów z niepowtarzalnymi blokami (serwer nie ma czego skrócić).
Future<File> _bigFile(Directory dir, int size) async {
  final file = File('${dir.path}/duzy.bin');
  final random = Random(31);
  final block = Uint8List.fromList(
    List.generate(1024 * 1024, (_) => random.nextInt(256)),
  );
  final sink = file.openWrite();
  for (var i = 0; i * block.length < size; i++) {
    block.buffer.asByteData().setUint32(0, i);
    sink.add(Uint8List.fromList(block));
  }
  await sink.close();
  return file;
}

/// FNV-1a (64 bity) strumienia pliku.
Future<int> _fingerprint(String path) async {
  var hash = 0xcbf29ce484222325;
  await for (final chunk in File(path).openRead()) {
    for (final byte in chunk) {
      hash = (hash ^ byte) * 0x100000001b3;
    }
  }
  return hash;
}

void main() {
  final skip = _url == null || _password == null
      ? 'Brak RC_TRANSFER_URL albo RC_TRANSFER_PASSWORD'
      : null;

  test(
    'eksport z kopiami (plik 310 MiB, pokój szyfrowany, usunięte po terminie) '
    'i przywrócenie na drugim urządzeniu, potem automat pobiera resztę',
    skip: skip,
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final watch = Stopwatch()..start();
      void step(String text) => _log('${watch.elapsed}: $text');
      final dir = await Directory.systemTemp.createTemp('f31-przeniesienie-');
      final serverApi = DioServerApi();
      final base = (await serverApi.discover(_url!)).baseUrl;
      final admin = _Admin(
        await serverApi.login(base, user: _admin, password: _password!),
        _password!,
      );
      final random = Random.secure();
      String token(int n) =>
          List.generate(n, (_) => random.nextInt(36).toRadixString(36)).join();
      final run = token(6);
      final saved = <String, Object?>{};
      final userIds = <String>[];
      final passwords = <String, String>{};
      final rooms = <String, String>{};
      final devices = <_Device>[];
      Account? bob;
      DioRestApi? ownerRest;

      Future<Session> user(String username) async {
        final password = passwords[username] = 'Pw-${token(16)}';
        final created = await admin.call(
          'POST',
          'users.create',
          body: {
            'username': username,
            'name': 'Przeniesienie $run',
            'email': '$username@example.com',
            'password': password,
            'verified': true,
          },
        );
        userIds.add((created['user']! as Json)['_id']! as String);
        return serverApi.login(base, user: username, password: password);
      }

      try {
        for (final (id, value) in [
          ('FileUpload_MaxFileSize', 400 * 1024 * 1024),
          ('RetentionPolicy_Enabled', true),
          ('RetentionPolicy_Advanced_Precision', true),
          ('RetentionPolicy_Advanced_Precision_Cron', '* * * * *'),
        ]) {
          final before = await admin.setting(id);
          saved[id] = before;
          if (before != value) await admin.setSetting(id, value);
        }

        final ownerName = 'f31-prz-$run';
        final bobName = 'f31-prz-$run-b';
        final owner = await user(ownerName);
        final rest = ownerRest = DioRestApi(owner);
        final bobSession = await user(bobName);
        final big = await _bigFile(dir, _bigSize);
        final bigPrint = await _fingerprint(big.path);

        // Urządzenie A i drugi członek pokoju szyfrowanego.
        final a = await _Device.open(
          owner,
          serverApi,
          Directory('${dir.path}/a'),
        );
        devices.add(a);
        final bobAccount = bob = await openAccount(
          bobSession,
          serverApi: serverApi,
          onTokenRejected: () => fail('Token odrzucony'),
          executor: NativeDatabase.memory(),
          e2eKeys: MemoryE2eKeyStore(),
        );
        await bobAccount.data.start();
        late final String e2ePassword;
        for (final account in [a.account, bobAccount]) {
          final e2ee = account.e2ee!;
          await _eventually(
            '${account.session.me.username}: klucze E2EE',
            () async => e2ee.state.state == E2eState.savePassword
                ? null
                : '${e2ee.state.state}',
          );
          if (account == a.account) e2ePassword = e2ee.state.passwordToSave!;
          await e2ee.confirmPasswordSaved();
        }
        await a.archive.setEnabled(enabled: true);
        await a.archive.setFileSettings(_unlimited);
        step('konta i klucze E2EE');

        Future<String> room(String label, {bool encrypted = false}) async {
          final created = await rest.createRoom(
            CreateRoomRequest(
              name: 'f31-prz-$run-$label',
              private: encrypted,
              encrypted: encrypted,
              members: [bobName],
            ),
          );
          rooms[created.id] = encrypted ? 'groups.delete' : 'channels.delete';
          return created.id;
        }

        // Pod limitem żądań serwera ponawia po przerwie.
        Future<Message> send(String rid, String text) async {
          for (var attempt = 1; ; attempt++) {
            try {
              return await rest.sendMessage(
                id: newRcId(),
                rid: rid,
                text: text,
              );
            } on RcRateLimitedException catch (error) {
              if (attempt == 20) rethrow;
              await Future<void>.delayed(
                error.retryAfter ?? const Duration(seconds: 3),
              );
            }
          }
        }

        final files = await room('pliki');
        final secret = await room('szyfr', encrypted: true);
        final pruned = await room('termin');

        await send(files, 'pliki: pierwsza');
        final note = Uint8List.fromList(utf8.encode('notatka $run'));
        final noteUpload = await rest.uploadMedia(
          files,
          fileName: 'notatka.txt',
          length: note.length,
          read: () => Stream.value(note),
          mimeType: 'text/plain',
        );
        await rest.confirmMedia(files, noteUpload.id, text: 'mały');
        final bigUpload = await rest.uploadMedia(
          files,
          fileName: 'duzy.bin',
          length: _bigSize,
          read: big.openRead,
          mimeType: 'application/octet-stream',
        );
        await rest.confirmMedia(files, bigUpload.id, text: 'duży');
        step('pliki na serwerze');

        for (final account in [a.account, bobAccount]) {
          await account.e2ee!
              .watchRoom(secret)
              .firstWhere((s) => s == E2eRoomState.ready)
              .timeout(const Duration(minutes: 1));
        }
        final plain = Uint8List.fromList(
          utf8.encode('TAJNA-TRESC-$run ${'x' * 4000}'),
        );
        final task = bobAccount.media.uploads.add(
          secret,
          BytesMediaSource('tajne-$run.txt', plain, mimeType: 'text/plain'),
          text: 'TAJNY-OPIS-$run',
        );
        late Message secretMessage;
        await _eventually('wysyłka pliku szyfrowanego', () async {
          final now = bobAccount.media.uploads.tasks.firstWhere(
            (t) => t.id == task.id,
          );
          if (now.phase == UploadPhase.failed) fail('wysyłka: ${now.error}');
          if (now.phase != UploadPhase.done) return '${now.phase}';
          secretMessage = now.message!;
          return null;
        });
        expect(secretMessage.e2e, E2eMessageState.encrypted);

        final old = [
          for (final text in ['stara 1', 'stara 2', 'stara 3'])
            await send(pruned, text),
        ];
        for (final rid in [files, secret, pruned]) {
          await a.account.data.messages.openRoom(rid);
        }
        await _eventually('pokój do czyszczenia na A', () async {
          final local = await a.stored(pruned);
          final missing = old.where((m) => !local.containsKey(m.id));
          return missing.isEmpty ? null : 'brak ${missing.length}';
        });
        await admin.call(
          'POST',
          'rooms.saveRoomSettings',
          body: {
            'rid': pruned,
            'retentionEnabled': true,
            'retentionOverrideGlobal': true,
            'retentionMaxAge': 0.001,
          },
        );

        await a.kept.load();
        await _eventually('kopie plików na A', () async {
          final sizes = [for (final f in a.kept.entries) f.size]..sort();
          return sizes.length == 3 && sizes.last == _bigSize ? null : '$sizes';
        }, timeout: const Duration(minutes: 3));
        step('kopie na A');

        // Serwer usuwa po limicie (86 s) przy najbliższym zadaniu (co minutę).
        await _eventually('czyszczenie na serwerze', () async {
          final page = await rest.history(pruned, count: 100);
          final ids = {for (final m in page.messages) m.id};
          final left = old.where((m) => ids.contains(m.id)).length;
          return left == 0 ? null : 'na serwerze $left';
        }, timeout: const Duration(minutes: 4));
        await _eventually('archiwum A', () async {
          final local = await a.stored(pruned);
          final archived = old.where((m) => local[m.id] ?? false).length;
          return archived == old.length ? null : 'oznaczone $archived';
        });
        step('usunięte po terminie zostały na A');

        final archiveFile = File('${dir.path}/historia.flutchat');
        final exportRss = _Rss();
        final exportWatch = Stopwatch()..start();
        await writeArchiveFile(
          archiveFile.uri,
          a.transfer().export('haslo-$run', files: true),
        );
        final exportGrowth = exportRss.stop();
        step(
          'eksport ${_mb(archiveFile.lengthSync())} w ${exportWatch.elapsed}, '
          'RSS +${_mb(exportGrowth)} (od ${_mb(exportRss.base)})',
        );
        expect(archiveFile.lengthSync(), greaterThan(_bigSize));
        expect(exportGrowth, lessThan(_bigSize ~/ 3));
        await a.close();
        devices.remove(a);

        // Na serwerze po eksporcie: tego w pliku nie ma, pobierze automat.
        final after = [
          for (final text in ['po eksporcie 1', 'po eksporcie 2'])
            await send(files, text),
        ];
        final fresh = await room('nowy');
        final inFresh = await send(fresh, 'w nowym pokoju');

        // Urządzenie B: nowe logowanie, pusta baza, archiwum wyłączone.
        final second = await serverApi.login(
          base,
          user: ownerName,
          password: passwords[ownerName]!,
        );
        final b = await _Device.open(
          second,
          serverApi,
          Directory('${dir.path}/b'),
        );
        devices.add(b);
        await b.archive.setFileSettings(_unlimited);
        await _eventually(
          'B: prośba o hasło E2E',
          () async => b.account.e2ee!.state.state == E2eState.enterPassword
              ? null
              : '${b.account.e2ee!.state.state}',
        );

        final restoreRss = _Rss();
        final restoreWatch = Stopwatch()..start();
        final summary = await b.transfer().restore(
          archiveFile.openRead,
          'haslo-$run',
        );
        final restoreGrowth = restoreRss.stop();
        step(
          'przywrócenie $summary w ${restoreWatch.elapsed}, '
          'RSS +${_mb(restoreGrowth)} (od ${_mb(restoreRss.base)})',
        );
        expect(summary!.files, 3);
        expect(restoreGrowth, lessThan(_bigSize ~/ 3));
        final bigCopy = b.kept.entries.singleWhere((f) => f.size == _bigSize);
        expect(await _fingerprint(b.kept.path(bigCopy.key)!), bigPrint);
        final restoredPruned = await b.stored(pruned);
        for (final m in old) {
          expect(restoredPruned[m.id], isTrue, reason: m.text);
        }

        // Hasło E2E po przywróceniu: klucz pliku wraca z zachowanego szyfrogramu.
        final bE2ee = b.account.e2ee!;
        await bE2ee.enterPassword(e2ePassword);
        E2eRoomState? roomState;
        final roomStates = bE2ee.watchRoom(secret).listen((s) => roomState = s);
        await _eventually(
          'B: klucz pokoju',
          () async => roomState == E2eRoomState.ready
              ? null
              : '$roomState, ${bE2ee.state.state}',
          timeout: const Duration(minutes: 1),
        );
        await roomStates.cancel();
        late E2eFileSecret fileSecret;
        late Attachment attachment;
        await _eventually('klucz pliku na B', () async {
          final restored = await b.message(secret, secretMessage.id);
          if (restored == null) return 'brak wiadomości';
          final found = restored.attachments.firstOrNull;
          final key = found == null ? null : await attachmentSecret(found);
          if (key == null) return 'bez klucza: ${restored.e2e}';
          attachment = found!;
          fileSecret = key;
          return null;
        });
        expect(attachment.title, 'tajne-$run.txt');
        final url = b.media.urls.file(attachment.titleLink!)!;
        final opened = await b.media.loader.loadDecrypted(url, fileSecret);
        expect(opened.bytes, plain);
        expect(
          b.network.opened,
          isNot(contains(url)),
          reason:
              'z kopii: ${ServerMediaUrls.cacheKey(url)} wśród '
              '${[for (final f in b.kept.entries) f.key]}',
        );
        step('plik z pokoju szyfrowanego z kopii po haśle E2E');

        // Automat: reszta historii, bez ponownego pobierania kopii.
        await b.archive.setEnabled(enabled: true);
        await _eventually('automat na B', () async {
          final inFiles = await b.stored(files);
          final missing = [
            ...after
                .where((m) => !inFiles.containsKey(m.id))
                .map((m) => m.text),
            if (!(await b.stored(fresh)).containsKey(inFresh.id)) inFresh.text,
          ];
          if (missing.isNotEmpty) return 'brak $missing';
          final progress = await b.archive.watchDownload().first;
          final waiting = [
            for (final rid in [files, secret, pruned, fresh])
              if (progress.rooms[rid]?.phase != ArchiveDownloadPhase.done) rid,
          ];
          return waiting.isEmpty ? null : 'pokoje w toku $waiting';
        }, timeout: const Duration(minutes: 3));
        final afterAuto = await b.stored(pruned);
        for (final m in old) {
          expect(afterAuto[m.id], isTrue, reason: 'po automacie: ${m.text}');
        }
        expect(b.kept.entries, hasLength(3));
        final bigUrl = b.media.urls.file(bigUpload.url)!;
        expect(b.network.opened, isNot(contains(bigUrl)));
        step('automat pobrał resztę');
      } finally {
        for (final device in devices) {
          await device.close();
        }
        if (bob case final account?) {
          await account.close();
          await wipeMediaCache(account.session.accountKey);
        }
        for (final MapEntry(key: rid, value: endpoint) in rooms.entries) {
          await admin
              .call('POST', endpoint, body: {'roomId': rid})
              .catchError((Object _) => const <String, Object?>{});
        }
        for (final id in userIds) {
          await admin
              .call(
                'POST',
                'users.delete',
                body: {'userId': id, 'confirmRelinquish': true},
              )
              .catchError((Object _) => const <String, Object?>{});
        }
        for (final MapEntry(:key, :value) in saved.entries) {
          await admin.setSetting(key, value);
        }
        ownerRest?.close();
        serverApi.close();
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
        await dir.delete(recursive: true);
      }
    },
  );
}
