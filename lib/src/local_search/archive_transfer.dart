import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/media/file_keeper.dart';
import 'package:flutchat/src/media/kept_files.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Dlaczego pliku archiwum nie da się przywrócić.
enum ArchiveTransferError {
  /// To nie jest plik archiwum.
  notArchive,

  /// Nowsza wersja formatu.
  unsupported,

  /// Złe hasło (albo uszkodzony początek pliku).
  wrongPassword,

  /// Plik uszkodzony albo ucięty.
  corrupted,

  /// Archiwum innego konta albo serwera.
  otherAccount,
}

final class ArchiveTransferException implements Exception {
  const ArchiveTransferException(this.error);

  final ArchiveTransferError error;

  @override
  String toString() => 'ArchiveTransferException(${error.name})';
}

/// Wynik przywrócenia: `skipped` to kopie plików z pliku, których nie zapisano, bo nie
/// mieszczą się w limitach miejsca tego urządzenia, a `locked` kopie z pokoi szyfrowanych,
/// które trafiły tu do opuszczonych: bez klucza pokoju by się nie otworzyły.
typedef RestoreSummary = ({int messages, int files, int skipped, int locked});

/// Kopie plików w pliku archiwum większe niż limit jednego pliku na tym urządzeniu.
typedef LargeFiles = ({int count, int bytes, int limit});

/// Etap przywracania: sprawdzanie całego pliku (bez zmian w bazie), potem zapis.
enum RestorePhase { checking, restoring }

/// Rodzaje rekordów w jawnej treści pliku (wewnątrz szyfrowania): bajt rodzaju, długość
/// (u32) i treść.
abstract final class _Kind {
  static const meta = 1;
  static const batch = 2;
  static const fileStart = 3;
  static const fileData = 4;
  static const fileEnd = 5;
  static const end = 6;
}

const _format = 1;

/// Największy rekord: uszkodzony albo obcy plik nie każe trzymać w pamięci dowolnie dużo.
const _maxRecord = 64 * 1024 * 1024;

/// Eksport archiwum konta do jednego pliku i przywrócenie go na innym urządzeniu (ARC-04).
///
/// Plik jest zawsze szyfrowany hasłem ([sealStream]: PBKDF2-HMAC-SHA256 i AES-256-GCM
/// porcjami z ochroną kolejności i końca), strumieniowo w obie strony. W środku: opis
/// (serwer, użytkownik, czas), porcje pokoi i wiadomości z [MessageArchive.exportBatches],
/// opcjonalnie kopie plików i zakończenie z liczbami. Bez tokenów, haseł i kluczy E2EE,
/// także kluczy plików: kopie z pokoi szyfrowanych zostają szyfrogramem, a klucz pliku
/// odtwarza po przywróceniu baza konta z zachowanej zaszyfrowanej treści wiadomości, gdy
/// urządzenie ma klucz pokoju. Kopii z opuszczonych pokoi szyfrowanych nie ma w pliku:
/// klucz pokoju zniknął przy wyjściu, więc inne urządzenie by ich nie otworzyło. Z tego
/// samego powodu przywracanie pomija kopie z pokoi szyfrowanych, które trafiają tu do
/// opuszczonych.
///
/// Przywrócenie czyta plik dwa razy: najpierw sprawdza całość (hasło, konto, budowa,
/// liczby) bez żadnej zmiany, dopiero potem zapisuje. Zapis nie nadpisuje danych tego
/// urządzenia i można go powtórzyć: przerwane przywracanie kończy ponowne przywrócenie
/// tego samego pliku.
final class ArchiveTransfer {
  ArchiveTransfer({
    required this.archive,
    required this.server,
    required this.userId,
    this.kept,
    this.keeper,
    this.iterations = sealedMinIterations,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final MessageArchive archive;

  /// Adres serwera i id użytkownika konta: przywrócić można tylko archiwum tego konta.
  final Uri server;
  final String userId;

  /// Kopie plików (poza web).
  final KeptFiles? kept;

  /// Kopie plików w tle: czekają, aż przywracanie skończy zapisywać kopie z pliku.
  final FileKeeper? keeper;
  final int iterations;
  final DateTime Function() _now;

  /// Zaszyfrowany plik archiwum; [files] dołącza kopie plików. [onLocked] dostaje na końcu
  /// liczbę kopii pominiętych, bo nie otworzą się na innym urządzeniu.
  Stream<Uint8List> export(
    String password, {
    bool files = false,
    void Function(int messages)? onProgress,
    void Function(int files)? onLocked,
  }) => sealStream(
    _plain(files: files, onProgress: onProgress, onLocked: onLocked),
    password,
    iterations: iterations,
  );

  Stream<List<int>> _plain({
    required bool files,
    void Function(int messages)? onProgress,
    void Function(int files)? onLocked,
  }) async* {
    yield _json(_Kind.meta, {
      'format': _format,
      'server': '$server',
      'userId': userId,
      'exportedAt': _now().toUtc().toIso8601String(),
    });
    var messages = 0;
    var rooms = 0;
    var copies = 0;
    var locked = 0;
    await for (final batch in archive.exportBatches()) {
      messages += batch.messages.length;
      rooms += batch.rooms.length;
      yield _json(_Kind.batch, batch.toJson());
      onProgress?.call(messages);
    }
    final kept = this.kept;
    if (files && kept != null) {
      await kept.load();
      // Najnowsze pierwsze: przy limicie miejsca drugiego urządzenia zostają najnowsze.
      final entries = kept.entries.toList()
        ..sort((a, b) => b.ts.compareTo(a.ts));
      for (final file in entries) {
        // Bez kopii wiadomości, których już nie ma (np. usuniętych ręcznie).
        if ((await archive.missingMessages({file.messageId})).isNotEmpty) {
          continue;
        }
        if ((await archive.lockedFileMessages({file.messageId})).isNotEmpty) {
          locked++;
          continue;
        }
        final response = kept.open(file.key);
        if (response == null) continue;
        yield _json(_Kind.fileStart, file.toJson());
        await for (final chunk in response.body) {
          yield _record(_Kind.fileData, chunk);
        }
        yield _record(_Kind.fileEnd, const []);
        copies++;
      }
    }
    onLocked?.call(locked);
    yield _json(_Kind.end, {
      'rooms': rooms,
      'messages': messages,
      'files': copies,
    });
  }

  static Uint8List _json(int kind, Object value) =>
      _record(kind, utf8.encode(jsonEncode(value)));

  static Uint8List _record(int kind, List<int> payload) {
    final out = Uint8List(5 + payload.length);
    out[0] = kind;
    out.buffer.asByteData().setUint32(1, payload.length);
    out.setRange(5, out.length, payload);
    return out;
  }

  /// Przywraca plik z [open] (każde wywołanie czyta go od początku). Rzuca
  /// [ArchiveTransferException] (przed jakąkolwiek zmianą) albo [RcException] (zapis).
  /// [onProgress] dostaje etap i bajty pliku przeczytane w nim dotąd.
  ///
  /// Gdy w pliku są kopie większe niż limit jednego pliku na tym urządzeniu, [onLarge]
  /// decyduje przed zapisem: true zapisuje je mimo limitu, false pomija, a null przerywa
  /// bez zmian (wynik null).
  Future<RestoreSummary?> restore(
    Stream<List<int>> Function() open,
    String password, {
    void Function(RestorePhase phase, int bytes)? onProgress,
    Future<bool?> Function(LargeFiles large)? onLarge,
  }) async {
    final check = await _read(
      open(),
      password,
      apply: false,
      onProgress: onProgress,
    );
    var ignoreFileLimit = false;
    if (check.large case final large? when onLarge != null) {
      final answer = await onLarge(large);
      if (answer == null) return null;
      ignoreFileLimit = answer;
    }
    Future<RestoreSummary> apply() async => (await _read(
      open(),
      password,
      apply: true,
      ignoreFileLimit: ignoreFileLimit,
      onProgress: onProgress,
    )).summary;
    return keeper?.paused(apply) ?? apply();
  }

  Future<({RestoreSummary summary, LargeFiles? large})> _read(
    Stream<List<int>> source,
    String password, {
    required bool apply,
    bool ignoreFileLimit = false,
    void Function(RestorePhase phase, int bytes)? onProgress,
  }) async {
    final phase = apply ? RestorePhase.restoring : RestorePhase.checking;
    var read = 0;
    final counted = source.map((chunk) {
      read += chunk.length;
      onProgress?.call(phase, read);
      return chunk;
    });
    var meta = false;
    var ended = false;
    var rooms = 0;
    var messages = 0;
    var files = 0;
    var added = 0;
    var keptFiles = 0;
    var skipped = 0;
    var locked = 0;
    var large = 0;
    var largeBytes = 0;
    KeptFile? file;
    var fileBytes = 0;
    StreamController<List<int>>? body;
    Future<void>? writing;
    KeptFilesSettings? settings;
    // Zapis kopii czeka na kolejną porcję: odczyt pliku nie wyprzedza dysku.
    Completer<void>? ready;
    void wake() {
      final waiting = ready;
      ready = null;
      waiting?.complete();
    }

    try {
      await for (final (kind, payload) in _records(
        openSealedStream(counted, password),
      )) {
        if (ended || (!meta && kind != _Kind.meta)) throw _corrupted;
        if (file != null && kind != _Kind.fileData && kind != _Kind.fileEnd) {
          throw _corrupted;
        }
        switch (kind) {
          case _Kind.meta:
            if (meta) throw _corrupted;
            meta = true;
            final json = _decode(payload);
            _checkMeta(json);
            if (apply) {
              archive.beginRestore(
                exportedAt: switch (json['exportedAt']) {
                  final String at => DateTime.tryParse(at),
                  _ => null,
                },
              );
            }
          case _Kind.batch:
            final batch = _batch(_decode(payload));
            rooms += batch.rooms.length;
            messages += batch.messages.length;
            if (apply) added += await archive.restoreBatch(batch);
          case _Kind.fileStart:
            file = KeptFile.fromJson(_decode(payload));
            if (file == null) throw _corrupted;
            fileBytes = 0;
            final kept = this.kept;
            if (kept == null || kept.has(file.key)) break;
            final limits = settings ??= await archive.watchFileSettings().first;
            final maxFile = limits.maxFileBytes;
            final over = maxFile != null && file.size > maxFile;
            if (over) {
              large++;
              largeBytes += file.size;
            }
            if (!apply) break;
            // Wiadomości są już w bazie (porcje przed kopiami), a z nimi stan pokoju.
            if ((await archive.lockedFileMessages({file.messageId}))
                .isNotEmpty) {
              locked++;
            } else if ((over && !ignoreFileLimit) ||
                _overTotal(kept, file, limits)) {
              skipped++;
            } else if ((await archive.missingMessages({file.messageId}))
                .isEmpty) {
              final controller = body = StreamController<List<int>>(
                onListen: wake,
                onResume: wake,
                onCancel: wake,
              );
              // Błąd zapisu wychodzi przy końcu pliku, nie jako nieobsłużony.
              writing = kept.keep(
                file,
                controller.stream,
                contentType: file.contentType,
              )..ignore();
            }
          case _Kind.fileData:
            if (file == null) throw _corrupted;
            fileBytes += payload.length;
            if (body case final sink?) {
              sink.add(payload);
              if (sink.isPaused) {
                await Future.any([
                  (ready = Completer<void>()).future,
                  writing!,
                ]);
              }
            }
          case _Kind.fileEnd:
            if (file == null || fileBytes != file.size) throw _corrupted;
            if (body != null) {
              // Bez czekania na zamknięcie: zapis, który nie ruszył, nigdy by go nie odebrał.
              unawaited(body.close());
              await writing;
              keptFiles++;
            }
            body = null;
            writing = null;
            file = null;
            files++;
          case _Kind.end:
            final end = _decode(payload);
            if (end['rooms'] != rooms ||
                end['messages'] != messages ||
                end['files'] != files) {
              throw _corrupted;
            }
            ended = true;
          default:
            throw const ArchiveTransferException(
              ArchiveTransferError.unsupported,
            );
        }
      }
    } on SealedFileException catch (error) {
      throw ArchiveTransferException(switch (error.error) {
        SealedFileError.notSealed => ArchiveTransferError.notArchive,
        SealedFileError.unsupported => ArchiveTransferError.unsupported,
        SealedFileError.wrongPassword => ArchiveTransferError.wrongPassword,
        SealedFileError.corrupted => ArchiveTransferError.corrupted,
      });
    } finally {
      if (body != null) {
        body.addError(_corrupted);
        unawaited(body.close());
        await writing?.then<void>((_) {}, onError: (Object _) {});
      }
    }
    if (!ended) throw _corrupted;
    final limit = settings?.maxFileBytes;
    return (
      summary: (
        messages: added,
        files: keptFiles,
        skipped: skipped,
        locked: locked,
      ),
      large: large == 0 || limit == null
          ? null
          : (count: large, bytes: largeBytes, limit: limit),
    );
  }

  /// Czy kopia [file] przekroczyłaby miejsce na kopie. Tego limitu nie da się pominąć:
  /// kopie w tle i tak usunęłyby najstarsze, żeby się w nim zmieścić.
  static bool _overTotal(
    KeptFiles kept,
    KeptFile file,
    KeptFilesSettings settings,
  ) {
    final max = settings.maxBytes;
    return max != null && kept.totalBytes + file.size > max;
  }

  static const _corrupted = ArchiveTransferException(
    ArchiveTransferError.corrupted,
  );

  void _checkMeta(Json meta) {
    final format = meta['format'];
    if (format is! int) throw _corrupted;
    if (format != _format) {
      throw const ArchiveTransferException(ArchiveTransferError.unsupported);
    }
    if (meta['server'] != '$server' || meta['userId'] != userId) {
      throw const ArchiveTransferException(ArchiveTransferError.otherAccount);
    }
  }

  static Json _decode(Uint8List payload) {
    try {
      final value = jsonDecode(utf8.decode(payload));
      if (value is Json) return value;
    } on FormatException {
      // Niżej.
    }
    throw _corrupted;
  }

  /// Porcja ze sprawdzeniem budowy wierszy: zły wiersz wykrywa już sprawdzanie pliku.
  static ArchiveBatch _batch(Json json) {
    try {
      final batch = ArchiveBatch.fromJson(json);
      for (final entry in batch.rooms) {
        final room = entry['room']! as Json;
        room['id']! as String;
        Room.fromJson(jsonDecode(room['json']! as String) as Json);
      }
      for (final row in batch.messages) {
        row['id']! as String;
        row['rid']! as String;
        row['ts']! as int;
        final message = Message.fromJson(
          jsonDecode(row['json']! as String) as Json,
        );
        if (message.id != row['id'] || message.rid != row['rid']) {
          throw _corrupted;
        }
      }
      return batch;
    } on ArchiveTransferException {
      rethrow;
    } on Object {
      throw _corrupted;
    }
  }

  /// Rekordy z jawnej treści.
  static Stream<(int, Uint8List)> _records(Stream<Uint8List> plain) async* {
    final buffer = BytesBuilder(copy: false);
    var pending = Uint8List(0);
    await for (final chunk in plain) {
      buffer
        ..add(pending)
        ..add(chunk);
      pending = buffer.takeBytes();
      var offset = 0;
      while (pending.length - offset >= 5) {
        final length = ByteData.sublistView(
          pending,
          offset + 1,
          offset + 5,
        ).getUint32(0);
        if (length > _maxRecord) throw _corrupted;
        if (pending.length - offset - 5 < length) break;
        yield (
          pending[offset],
          Uint8List.sublistView(pending, offset + 5, offset + 5 + length),
        );
        offset += 5 + length;
      }
      pending = Uint8List.sublistView(pending, offset);
    }
    if (pending.isNotEmpty) throw _corrupted;
  }
}
