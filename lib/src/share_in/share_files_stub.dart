import 'package:flutchat/src/share_in/share_inbox.dart';

/// Na web nie ma udostępniania z innych aplikacji, więc nie ma też kopii.
ShareFiles createShareFiles() => const _NoShareFiles();

final class _NoShareFiles implements ShareFiles {
  const _NoShareFiles();

  @override
  Future<String?> rename(String path, String name) async => null;

  @override
  Future<void> delete(String dir) async {}

  @override
  Future<List<String>> list(String root) async => const [];
}
