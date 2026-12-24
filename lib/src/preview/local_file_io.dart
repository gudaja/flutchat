import 'dart:io';
import 'dart:typed_data';

Future<Uint8List?> readLocalFile(String path, {int? maxBytes}) async {
  try {
    final file = File(path);
    if (maxBytes != null && await file.length() > maxBytes) return null;
    return await file.readAsBytes();
  } on FileSystemException {
    return null;
  }
}

Future<int?> localFileSize(String path) async {
  try {
    final file = File(path);
    return file.existsSync() ? await file.length() : null;
  } on FileSystemException {
    return null;
  }
}

Future<({int size, DateTime modified})?> localFileStat(String path) async {
  try {
    // Dowiązanie albo katalog to już nie plik z pobrania.
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    if (type != FileSystemEntityType.file) return null;
    final stat = File(path).statSync();
    return (size: stat.size, modified: stat.modified);
  } on FileSystemException {
    return null;
  }
}

Future<bool> deleteLocalFile(String path) async {
  try {
    await File(path).delete();
    return true;
  } on FileSystemException {
    return false;
  }
}
