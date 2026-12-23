import 'dart:io';
import 'dart:typed_data';

/// Zapisuje [data] porcjami do [target]; po błędzie usuwa niepełny plik.
Future<void> writeArchiveFile(Uri target, Stream<Uint8List> data) async {
  final file = File.fromUri(target);
  final sink = file.openWrite();
  try {
    await sink.addStream(data);
    await sink.close();
  } on Object {
    await sink.close().then<void>((_) {}, onError: (Object _) {});
    if (file.existsSync()) file.deleteSync();
    rethrow;
  }
}
