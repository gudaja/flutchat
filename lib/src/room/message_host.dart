import 'package:flutchat/src/permissions/room_rules.dart';
import 'package:flutchat/src/room/composer_cubit.dart';

/// Miejsce z wiadomościami, na których działają kafelki i menu: pokój (`RoomCubit`) albo
/// wątek (`ThreadCubit`). Operacje zwracają, czy się udały; błędy idą do ekranu osobno.
abstract interface class MessageHost implements ComposerTarget {
  RoomRules get rules;

  Future<bool> retry(String messageId);

  Future<bool> discard(String messageId);

  Future<bool> delete(String messageId);

  Future<bool> toggleReaction(String messageId, String emoji);
}
