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

Future<bool> deleteLocalFile(String path) async {
  try {
    await File(path).delete();
    return true;
  } on FileSystemException {
    return false;
  }
}
