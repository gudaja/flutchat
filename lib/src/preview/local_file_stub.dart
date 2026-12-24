import 'dart:typed_data';

Future<Uint8List?> readLocalFile(String path, {int? maxBytes}) async => null;

Future<int?> localFileSize(String path) async => null;

Future<({int size, DateTime modified})?> localFileStat(String path) async =>
    null;

Future<bool> deleteLocalFile(String path) async => false;
