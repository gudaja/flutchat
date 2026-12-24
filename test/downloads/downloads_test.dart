import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutchat/src/downloads/download_log.dart';
import 'package:flutchat/src/downloads/downloads_page.dart';
import 'package:flutchat/src/media/file_opener.dart';
import 'package:flutchat/src/room/content/file_download.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';
import '../room/content/harness.dart' show app;

class _MockSessionCubit extends MockCubit<SessionState>
    implements SessionCubit {}

/// Okno zapisu, które od razu „wybiera miejsce” i zbiera treść.
class _FakePicker extends FilePickerPlatform {
  final saved = <String, List<int>>{};
  Completer<void>? gate;
  bool cancelDialog = false;

  @override
  bool get supportsSaveFileFromStream => true;

  @override
  Future<Uri?> saveFileFromStream({
    required String fileName,
    required Stream<Uint8List> data,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    void Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    if (cancelDialog) return null;
    final bytes = <int>[];
    await for (final chunk in data) {
      bytes.addAll(chunk);
      await gate?.future;
    }
    saved[fileName] = bytes;
    return Uri.file('/pobrane/$fileName');
  }
}

class _FakeOpener implements FileOpener {
  final opened = <String>[];

  @override
  bool get opensFromCache => false;

  @override
  Future<OpenOutcome> open(String path, {String? mimeType}) async {
    opened.add(path);
    return OpenOutcome.opened;
  }
}

/// Konto testowe z własną listą pobrań w pamięci.
final class _Account {
  _Account(Session session, {DownloadRecordStore? store}) {
    final api = MockRestApi();
    when(() => api.session).thenReturn(session);
    final realtime = MockRealtime();
    when(() => realtime.events).thenAnswer((_) => const Stream.empty());
    when(() => realtime.statusChanges).thenAnswer((_) => const Stream.empty());
    account = testAccount(
      api: api,
      realtime: realtime,
      data: FakeAccountRepository(),
      mediaClient: media,
      downloads: DownloadLog(store: store),
    );
  }

  final media = FakeMediaClient();
  late final Account account;

  DownloadLog get log => account.downloads;
}

final _server = Uri.parse('https://chat.example.com');
final _start = DateTime.utc(2026, 12, 24, 10);

void main() {
  setUpAll(() => registerFallbackValue(''));

  group('lista pobrań konta', () {
    test(
      'początek i koniec trafiają na dysk, postęp tylko do pamięci',
      () async {
        final store = MemoryDownloadRecordStore();
        final log = DownloadLog(store: store, now: () => _start);
        final handle = _Handle();
        final id = log.started(
          handle: handle,
          link: '/file-upload/A/a.txt',
          name: 'a.txt',
          size: 10,
        );
        expect(store.records[id]?['state'], 'running');
        log.progress(id, 5, 10);
        expect(log[id]?.received, 5);
        expect(store.records[id]?['received'], 0);
        log.finished(id, savedTo: Uri.file('/pobrane/a.txt'));
        expect(store.records[id]?['state'], 'done');
        expect(store.records[id]?['savedTo'], 'file:///pobrane/a.txt');
        log.cancel(id);
        expect(handle.cancelled, isFalse);
      },
    );

    test(
      'bez długości z serwera gotowy wpis ma rozmiar z pobranych bajtów',
      () {
        final store = MemoryDownloadRecordStore();
        final log = DownloadLog(store: store, now: () => _start);
        final id = log.started(
          handle: _Handle(),
          link: '/file-upload/A/a.log',
          name: 'a.log',
        );
        log
          ..progress(id, 4096, null)
          ..finished(id, savedTo: Uri.file('/pobrane/a.log'));
        expect(log[id]?.size, 4096);
        expect(store.records[id]?['size'], 4096);
      },
    );

    test('nowe pobranie po restarcie nie nadpisuje starego wpisu', () async {
      final store = MemoryDownloadRecordStore();
      final old = DownloadLog(
        store: store,
        now: () => _start,
      ).started(handle: _Handle(), link: '/file-upload/A/a.txt', name: 'a.txt');
      final log = DownloadLog(store: store, now: () => _start);
      await log.load();
      final id = log.started(
        handle: _Handle(),
        link: '/file-upload/B/b.txt',
        name: 'b.txt',
      );
      expect(id, isNot(old));
      expect(log[old]?.state, DownloadState.interrupted);
      expect(store.records.keys, unorderedEquals([old, id]));
    });

    test(
      'po restarcie trwające są przerwane (i tak zapisane), reszta zostaje',
      () async {
        final store = MemoryDownloadRecordStore();
        final before = DownloadLog(store: store, now: () => _start);
        final running = before.started(
          handle: _Handle(),
          link: '/file-upload/A/w-toku.txt',
          name: 'w-toku.txt',
          secret: const {
            'encryption': {'key': 'k'},
          },
        );
        final done = before.started(
          handle: _Handle(),
          link: '/file-upload/B/gotowy.txt',
          name: 'gotowy.txt',
        );
        before.finished(done, savedTo: Uri.file('/pobrane/gotowy.txt'));

        final after = DownloadLog(store: store);
        await after.load();
        expect(after[running]?.state, DownloadState.interrupted);
        expect(after[running]?.secret, {
          'encryption': {'key': 'k'},
        });
        expect(store.records[running]?['state'], 'interrupted');
        expect(after[done]?.state, DownloadState.done);
        expect(after.running, 0);
      },
    );

    test('zły zapis jest pomijany; usuwanie wpisów nie rusza plików', () async {
      final store = MemoryDownloadRecordStore()..records['zly'] = {'name': 3};
      final log = DownloadLog(store: store, now: () => _start);
      await log.load();
      expect(log.records, isEmpty);
      final a = log.started(handle: _Handle(), link: 'a', name: 'a');
      final b = log.started(handle: _Handle(), link: 'b', name: 'b');
      log
        ..failed(a)
        ..clearFinished();
      expect(log.records.map((r) => r.id), [b]);
      final handle = _Handle();
      final c = log.started(handle: handle, link: 'c', name: 'c');
      log.remove(c);
      expect(handle.cancelled, isTrue);
      expect(store.records.keys, [b]);
    });
  });

  group('pobieranie pliku na liście', () {
    late _FakePicker picker;
    late _Account a;

    setUp(() {
      picker = _FakePicker();
      FilePickerPlatform.instance = picker;
      a = _Account(testSession(userId: 'uAnna'));
    });
    tearDown(() => unawaited(a.account.close()));

    FileDownload download(String name) => FileDownload(
      media: a.account.media,
      link: '/file-upload/F/$name',
      fileName: name,
    );

    test(
      'serwer bez długości: postęp z rozmiaru podanego w wiadomości',
      () async {
        a.media.serve(
          _server.resolve('/file-upload/F/duzy.log'),
          FakeMedia(List.filled(6, 65), sendsLength: false),
        );
        final sizes = <int?>[];
        a.log.addListener(() => sizes.add(a.log.records.firstOrNull?.size));
        final file = FileDownload(
          media: a.account.media,
          link: '/file-upload/F/duzy.log',
          fileName: 'duzy.log',
          size: 6,
        );
        await file.start();
        expect(file.total, 6);
        expect(sizes.first, 6);
        expect(a.log.records.single.state, DownloadState.done);
      },
    );

    test(
      'zapis, przerwanie, błąd, zamknięte okno zapisu i ponowienie',
      () async {
        a.media.serve(
          _server.resolve('/file-upload/F/a.txt'),
          FakeMedia(List.filled(6, 65)),
        );
        final ok = download('a.txt');
        await ok.start();
        final saved = a.log.records.single;
        expect(saved.state, DownloadState.done);
        expect(saved.savedTo, Uri.file('/pobrane/a.txt'));
        expect(saved.size, 6);

        picker.cancelDialog = true;
        await download('a.txt').start();
        expect(a.log.records, hasLength(1));
        picker.cancelDialog = false;

        final failing = download('brak.txt');
        await failing.start();
        final failed = a.log.records.firstWhere((r) => r.name == 'brak.txt');
        expect(failed.state, DownloadState.failed);

        a.media.serve(
          _server.resolve('/file-upload/F/brak.txt'),
          FakeMedia(List.filled(3, 66)),
        );
        failing.retryOf = failed.id;
        await failing.start();
        expect(a.log.records, hasLength(2));
        expect(a.log[failed.id]?.state, DownloadState.done);

        a.media.serve(
          _server.resolve('/file-upload/F/duzy.txt'),
          FakeMedia(List.filled(10, 67)),
        );
        a.media.chunkSize = 2;
        picker.gate = Completer();
        final big = download('duzy.txt');
        final started = big.start();
        await pumpEventQueue();
        final running = a.log.records.firstWhere((r) => r.name == 'duzy.txt');
        expect(running.state, DownloadState.running);
        a.log.cancel(running.id);
        picker.gate!.complete();
        await started;
        expect(a.log[running.id]?.state, DownloadState.cancelled);
      },
    );
  });

  group('ekran pobrań', () {
    late _Account anna;
    late _Account ewa;
    late _MockSessionCubit cubit;
    late _FakeOpener opener;
    late _FakePicker picker;
    late StreamController<SessionState> states;

    SessionState state(List<_Account> accounts) => SessionState(
      status: SessionStatus.loggedIn,
      account: accounts.first.account,
      accounts: [
        for (final a in accounts)
          AccountEntry(
            a.account.session,
            AccountEntryStatus.open,
            account: a.account,
          ),
      ],
      activeKey: accounts.first.account.session.accountKey,
    );

    setUp(() {
      anna = _Account(testSession(userId: 'uAnna'));
      ewa = _Account(
        testSession(
          userId: 'uEwa',
          username: 'ewa',
          baseUrl: Uri.parse('https://dom.example.org'),
        ),
      );
      cubit = _MockSessionCubit();
      opener = _FakeOpener();
      picker = _FakePicker();
      FilePickerPlatform.instance = picker;
      states = StreamController<SessionState>();
      whenListen(cubit, states.stream, initialState: state([anna, ewa]));
    });
    tearDown(() {
      unawaited(states.close());
      unawaited(anna.account.close());
      unawaited(ewa.account.close());
    });

    Future<void> pump(WidgetTester tester, {double width = 800}) async {
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          BlocProvider<SessionCubit>.value(
            value: cubit,
            child: DownloadsPage(opener: opener, desktop: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Operacje na prawdziwych plikach (sprawdzenie, usunięcie) i okna po nich.
    Future<void> settleFiles(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
      }
    }

    testWidgets('wpisy obu kont z nazwą konta, postęp i przerwanie', (
      tester,
    ) async {
      final handle = _Handle();
      final id = anna.log.started(
        handle: handle,
        link: '/file-upload/A/raport.txt',
        name: 'raport.txt',
        size: 2048,
      );
      anna.log.progress(id, 1024, 2048);
      final done = ewa.log.started(
        handle: _Handle(),
        link: '/file-upload/B/plan.pdf',
        name: 'plan.pdf',
      );
      ewa.log.finished(done, savedTo: Uri.parse('content://pobrane/plan.pdf'));
      await pump(tester);

      expect(find.text('raport.txt'), findsOneWidget);
      expect(find.text('anna · chat.example.com'), findsOneWidget);
      expect(find.text('ewa · dom.example.org'), findsOneWidget);
      expect(find.text('Pobieranie… 50% · 1 KB / 2 KB'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Przerwij pobieranie'));
      expect(handle.cancelled, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    });

    testWidgets('przerwane po restarcie: ponowienie pobiera plik od nowa', (
      tester,
    ) async {
      final store = MemoryDownloadRecordStore()
        ..records['d1'] = {
          'link': '/file-upload/A/notatka.txt',
          'name': 'notatka.txt',
          'state': 'running',
          'received': 3,
          'startedAt': _start.millisecondsSinceEpoch,
        };
      final restored = _Account(testSession(userId: 'uAnna'), store: store);
      addTearDown(() => unawaited(restored.account.close()));
      await restored.log.load();
      whenListen(cubit, states.stream, initialState: state([restored]));
      restored.media.serve(
        _server.resolve('/file-upload/A/notatka.txt'),
        FakeMedia(List.filled(4, 65)),
      );
      await pump(tester);
      expect(find.text('Przerwane przez zamknięcie aplikacji'), findsOneWidget);
      // Jedno konto: bez nazwy konta.
      expect(find.text('anna · chat.example.com'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Ponów'));
      await tester.pumpAndSettle();
      expect(picker.saved['notatka.txt'], List.filled(4, 65));
      expect(restored.log.records.single.id, 'd1');
      expect(restored.log.records.single.state, DownloadState.done);
      expect(store.records['d1']?['state'], 'done');
      // Atrapa okna zapisu nie tworzy pliku: wpis pokazuje, że go nie ma.
      expect(
        find.textContaining('Pliku nie ma w zapisanym miejscu'),
        findsOneWidget,
      );
    });

    testWidgets(
      'plik usunięty poza aplikacją, otwarcie, folder i usunięcie pliku',
      (tester) async {
        final dir = await tester.runAsync(
          () => Directory.systemTemp.createTemp('flutchat-pobrane'),
        );
        addTearDown(() => dir!.deleteSync(recursive: true));
        final file = File('${dir!.path}/jest.txt')..writeAsStringSync('treść');
        final kept = anna.log.started(
          handle: _Handle(),
          link: '/file-upload/A/jest.txt',
          name: 'jest.txt',
        );
        anna.log
          ..progress(kept, 7, 7)
          ..finished(kept, savedTo: file.uri);
        final gone = anna.log.started(
          handle: _Handle(),
          link: '/file-upload/A/zniknal.txt',
          name: 'zniknal.txt',
        );
        anna.log.finished(gone, savedTo: Uri.file('${dir.path}/zniknal.txt'));
        await pump(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Pliku nie ma w zapisanym miejscu'),
          findsOneWidget,
        );
        // Brakujący plik można pobrać jeszcze raz.
        expect(find.bySemanticsLabel('Ponów'), findsOneWidget);
        expect(find.bySemanticsLabel('Otwórz plik'), findsOneWidget);
        expect(find.bySemanticsLabel('Pokaż w folderze'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Otwórz plik'));
        await tester.pump();
        expect(opener.opened, [file.path]);

        await tester.tap(find.bySemanticsLabel('Akcje pliku jest.txt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Usuń plik z dysku'));
        await tester.pumpAndSettle();
        expect(find.text('Usunąć plik?'), findsOneWidget);
        expect(file.existsSync(), isTrue);
        await tester.tap(
          find.descendant(
            of: find.byType(RcModal),
            matching: find.text('Usuń plik z dysku'),
          ),
        );
        await settleFiles(tester);
        expect(file.existsSync(), isFalse);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Pliku nie ma w zapisanym miejscu'),
          findsNWidgets(2),
        );
        expect(find.bySemanticsLabel('Ponów'), findsNWidgets(2));
      },
    );

    testWidgets(
      'program według nazwy na dysku albo po oczyszczeniu: bez „Otwórz”',
      (tester) async {
        final dir = await tester.runAsync(
          () => Directory.systemTemp.createTemp('flutchat-pobrane'),
        );
        addTearDown(() => dir!.deleteSync(recursive: true));
        // Okno zapisu zmieniło nazwę, a w drugiej nazwie rozszerzenie rozdziela niewidoczny
        // znak, którego nie ma w nazwie na dysku.
        for (final (name, onDisk) in [
          ('raport.txt', 'raport.exe'),
          ('skrypt.j\u200es', 'skrypt.js'),
        ]) {
          final file = File('${dir!.path}/$onDisk')..writeAsStringSync('x');
          final id = anna.log.started(
            handle: _Handle(),
            link: name,
            name: name,
          );
          anna.log
            ..progress(id, 1, 1)
            ..finished(id, savedTo: file.uri);
        }
        await pump(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Pokaż w folderze'), findsNWidgets(2));
        expect(find.bySemanticsLabel('Otwórz plik'), findsNothing);
      },
    );

    testWidgets(
      '„Usuń plik z dysku” nie usuwa pliku podmienionego po pobraniu',
      (tester) async {
        final dir = await tester.runAsync(
          () => Directory.systemTemp.createTemp('flutchat-pobrane'),
        );
        addTearDown(() => dir!.deleteSync(recursive: true));
        final other = File('${dir!.path}/inny.txt')..writeAsStringSync('abcde');
        final same = File('${dir.path}/ten-sam.txt')
          ..writeAsStringSync('abcde');
        for (final file in [other, same]) {
          final name = file.uri.pathSegments.last;
          final id = anna.log.started(
            handle: _Handle(),
            link: name,
            name: name,
          );
          anna.log
            ..progress(id, 5, 5)
            ..finished(id, savedTo: file.uri);
        }
        // Użytkownik zapisał w tych miejscach inne pliki: dłuższy i tej samej długości,
        // ale nowszy niż koniec pobrania.
        other.writeAsStringSync('zupełnie inny dokument');
        same
          ..writeAsStringSync('12345')
          ..setLastModifiedSync(DateTime.now().add(const Duration(hours: 1)));
        await pump(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        for (final file in [other, same]) {
          final name = file.uri.pathSegments.last;
          await tester.tap(find.bySemanticsLabel('Akcje pliku $name'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Usuń plik z dysku'));
          await tester.pumpAndSettle();
          await tester.tap(
            find.descendant(
              of: find.byType(RcModal),
              matching: find.text('Usuń plik z dysku'),
            ),
          );
          await settleFiles(tester);
          expect(file.existsSync(), isTrue, reason: name);
          expect(
            find.textContaining('zmienił się po pobraniu'),
            findsOneWidget,
            reason: name,
          );
          await tester.tap(find.text('Zamknij'));
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets('usunięcie wpisu i wylogowanie konta usuwają je z listy', (
      tester,
    ) async {
      final a = anna.log.started(handle: _Handle(), link: 'a', name: 'a.txt');
      anna.log.failed(a);
      final b = ewa.log.started(handle: _Handle(), link: 'b', name: 'b.txt');
      ewa.log.failed(b);
      await pump(tester);
      await tester.tap(find.bySemanticsLabel('Akcje pliku a.txt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usuń z listy'));
      await tester.pumpAndSettle();
      expect(find.text('a.txt'), findsNothing);
      expect(find.text('b.txt'), findsOneWidget);

      states.add(state([anna]));
      await tester.pumpAndSettle();
      expect(find.text('b.txt'), findsNothing);
      expect(find.text('Nic jeszcze nie pobrano.'), findsOneWidget);
    });

    testWidgets('wejście: bez wpisów nic, trwające wyróżnione liczbą', (
      tester,
    ) async {
      DownloadsEntry? seen;
      await tester.pumpWidget(
        app(
          BlocProvider<SessionCubit>.value(
            value: cubit,
            child: DownloadsEntryBuilder(
              builder: (context, entry) {
                seen = entry;
                return entry == null
                    ? const SizedBox()
                    : DownloadsButton(entry: entry);
              },
            ),
          ),
        ),
      );
      expect(seen, isNull);
      final id = ewa.log.started(handle: _Handle(), link: 'x', name: 'x.txt');
      await tester.pump();
      expect(seen?.running, 1);
      expect(
        find.bySemanticsLabel(RegExp('^Pobrane pliki, trwa 1 pobieranie')),
        findsOneWidget,
      );
      ewa.log.finished(id);
      await tester.pump();
      expect(seen?.running, 0);
      expect(find.bySemanticsLabel(RegExp('^Pobrane pliki')), findsOneWidget);
    });
  });
}

final class _Handle implements DownloadHandle {
  bool cancelled = false;

  @override
  void cancel() => cancelled = true;
}
