import 'package:flutchat/src/media/media_source.dart';

/// Na web plików z dysku nie ma: przeglądarka podaje ich treść ([BytesMediaSource]).
Future<MediaSource> fileMediaSource(String path, {String? mimeType}) =>
    throw UnsupportedError('Pliki z dysku są niedostępne w przeglądarce');

/// Na web zapisem zajmuje się przeglądarka (adres z `ServerMediaUrls.withCredentials`).
Future<void> saveStreamToFile(
  Stream<List<int>> data,
  String path, {
  void Function(int received)? onChunk,
}) => throw UnsupportedError('Zapis plików jest niedostępny w przeglądarce');
