import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/e2ee/e2ee_files.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/media_fakes.dart';

/// Szyfrowanie na niby: pokoje z [encrypted] dostają plik „zaszyfrowany” XOR-em, a treść
/// wiadomości trafia tylko do [confirmed] (jak do szyfrogramu).
final class _FakeEncryption implements UploadEncryption {
  _FakeEncryption(this.api);

  final FakeUploadApi api;
  final encrypted = <String>{};
  final blocked = <String, E2eSendBlockReason>{};
  final uploaded = <String, List<int>>{};
  final confirmed = <String>[];
  RcException? confirmError;
  int prepared = 0;

  @override
  Future<EncryptedUpload?> prepare(
    String rid, {
    required String name,
    required String mimeType,
    required int length,
    required Stream<List<int>> Function() read,
  }) async {
    final reason = blocked[rid];
    if (reason != null) throw RcE2eBlockedException(reason);
    if (!encrypted.contains(rid)) return null;
    prepared++;
    return _Upload(
      length,
      () => read().map((c) => [for (final b in c) b ^ 0x5a]),
    );
  }

  @override
  Future<UploadedFile> upload(
    String rid,
    EncryptedUpload upload, {
    void Function(int sent, int total)? onProgress,
    RcCancelToken? cancel,
  }) async {
    final bytes = <int>[];
    await for (final chunk in (upload as _Upload).read()) {
      bytes.addAll(chunk);
    }
    final id = 'E${uploaded.length + 1}';
    uploaded[id] = bytes;
    api.calls.add('uploadEncrypted $rid skrot-nazwy');
    onProgress?.call(bytes.length, bytes.length);
    return UploadedFile(
      id: id,
      url: '/file-upload/$id/x',
      serverTime: api.serverTime,
    );
  }

  @override
  Future<Message> confirm(
    String rid,
    EncryptedUpload upload,
    UploadedFile uploaded, {
    String? text,
    String? description,
    String? threadId,
  }) async {
    api.calls.add('confirmEncrypted $rid ${uploaded.id}');
    if (confirmError case final RcException error) {
      confirmError = null;
      throw error;
    }
    confirmed.add('$text|$description');
    final message = Message(
      id: 'EM${confirmed.length}',
      rid: rid,
      ts: DateTime.utc(2026, 12, 22),
      updatedAt: DateTime.utc(2026, 12, 22),
      author: const UserRef(id: 'me', username: 'ja'),
      text: text ?? '',
      systemType: 'e2e',
      attachments: [Attachment(fileId: uploaded.id)],
    );
    api.messages.add(message);
    return message;
  }
}

/// [EncryptedUpload] z „szyfrogramem” XOR (bez prawdziwych kluczy).
final class _Upload implements EncryptedUpload {
  _Upload(this.length, this.read);

  final int length;
  final Stream<List<int>> Function() read;
}

void main() {
  late FakeUploadApi api;
  late _FakeEncryption encryption;
  late UploadManager manager;

  setUp(() {
    api = FakeUploadApi();
    encryption = _FakeEncryption(api);
    manager = UploadManager(
      api: api,
      settings: () => const ServerSettings({
        'FileUpload_Enabled': true,
        'FileUpload_MaxFileSize': 1000,
      }),
      encryption: encryption,
    );
  });

  tearDown(() => manager.close());

  Future<void> settle() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  MediaSource file(String name, String text) => BytesMediaSource(
    name,
    Uint8List.fromList(text.codeUnits),
    mimeType: 'text/plain',
  );

  UploadTask task(String id) => manager.tasks.firstWhere((t) => t.id == id);

  test(
    'pokój szyfrowany: na serwer idzie szyfrogram, tekst tylko w szyfrogramie',
    () async {
      encryption.encrypted.add('tajny');
      final t = manager.add(
        'tajny',
        file('notatka.txt', 'JAWNE'),
        text: 'opis JAWNY',
        description: 'alt',
      );
      await settle();
      expect(task(t.id).phase, UploadPhase.done);
      expect(api.calls, [
        'uploadEncrypted tajny skrot-nazwy',
        'confirmEncrypted tajny E1',
      ]);
      expect(api.uploadedBytes, isEmpty);
      expect(String.fromCharCodes(encryption.uploaded['E1']!), isNot('JAWNE'));
      expect(encryption.confirmed, ['opis JAWNY|alt']);
      expect(manager.holdsSource(t.id), isFalse);
    },
  );

  test('zwykły pokój: zwykła wysyłka bez szyfrowania', () async {
    final t = manager.add('jawny', file('a.txt', 'treść'));
    await settle();
    expect(task(t.id).phase, UploadPhase.done);
    expect(api.calls, ['upload jawny a.txt', 'confirm jawny F1']);
    expect(encryption.prepared, 0);
  });

  test(
    'pokój bez klucza: błąd z powodem blokady, nic nie wysłane; ponowienie po '
    'kluczu idzie zaszyfrowane',
    () async {
      encryption.blocked['tajny'] = E2eSendBlockReason.waitingForKey;
      final t = manager.add('tajny', file('a.txt', 'JAWNE'));
      await settle();
      final failed = task(t.id);
      expect(failed.phase, UploadPhase.failed);
      expect(
        failed.error,
        isA<RcE2eBlockedException>().having(
          (e) => e.reason,
          'reason',
          E2eSendBlockReason.waitingForKey,
        ),
      );
      expect(api.calls, isEmpty);

      encryption.blocked.clear();
      encryption.encrypted.add('tajny');
      expect(manager.retry(t.id), isTrue);
      await settle();
      expect(task(t.id).phase, UploadPhase.done);
      expect(api.calls.first, startsWith('uploadEncrypted'));
    },
  );

  test('niepewne potwierdzenie: ponowienie szuka wiadomości, nie wysyła pliku drugi raz', () async {
    encryption
      ..encrypted.add('tajny')
      ..confirmError = const RcNetworkException('zerwane');
    final t = manager.add('tajny', file('a.txt', 'JAWNE'));
    await settle();
    expect(task(t.id).phase, UploadPhase.uncertain);
    expect(manager.retry(t.id), isTrue);
    await settle();
    expect(task(t.id).phase, UploadPhase.done);
    expect(
      api.calls.where((c) => c.startsWith('uploadEncrypted')),
      hasLength(1),
    );
    expect(encryption.prepared, 1);
  });
}
