import 'package:flutchat/src/media/media_cache.dart';

MediaCache openMediaCache(
  String accountKey, {
  required int maxBytes,
  String? root,
  String? keptRoot,
}) => MemoryMediaCache();

Future<void> wipeMediaCache(
  String accountKey, {
  String? root,
  String? keptRoot,
}) async {}
