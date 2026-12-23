import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/rooms/room_list_top_bar.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Nagłówek pokoju z [RoomCubit]: awatar, nazwa, ikona typu albo obecność rozmówcy, temat
/// i gwiazdka ulubionych. [onBack] (wąskie okno) dodaje przycisk powrotu do listy.
class RoomHeaderBar extends StatelessWidget {
  const RoomHeaderBar({required this.account, this.onBack, super.key});

  final Account account;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final (entry, presence, useRealName) = context
        .select<RoomCubit, (RoomEntry?, UserPresence?, bool)>(
          (cubit) => (
            cubit.state.entry,
            cubit.state.peerPresence,
            cubit.state.useRealName,
          ),
        );
    final back = onBack;
    final backButton = back == null
        ? null
        : RcIconButton(
            icon: RcIcons.arrowBack,
            semanticLabel: l10n.roomBack,
            onPressed: back,
          );
    if (entry == null) {
      return RcRoomHeader(title: '', leading: [?backButton]);
    }
    final favorite = entry.subscription.favorite;
    final peer = directPeerId(entry, account.session.userId);
    final size = m.roomHeaderAvatar;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final etag = entry.room?.avatarETag;
    return RcRoomHeader(
      title: entry.title(useRealName: useRealName),
      leading: [
        ?backButton,
        RcIconButton(
          icon: favorite ? RcIcons.starFilled : RcIcons.star,
          semanticLabel: favorite
              ? l10n.roomFavoriteRemove
              : l10n.roomFavoriteAdd,
          active: favorite,
          onPressed: () =>
              unawaited(_setFavorite(context, entry.rid, favorite: !favorite)),
        ),
      ],
      avatar: RcAvatar(
        name: entry.subscription.name,
        size: size,
        kind: peer != null
            ? RcAvatarKind.user
            : (entry.room?.teamMain ?? false)
            ? RcAvatarKind.group
            : RcAvatarKind.room,
        image: peer != null
            ? account.media.userAvatar(
                entry.subscription.name,
                size: size,
                devicePixelRatio: ratio,
              )
            : etag == null
            ? null
            : account.media.roomAvatar(
                entry.rid,
                size: size,
                devicePixelRatio: ratio,
                etag: etag,
              ),
      ),
      icon: roomTypeIcon(entry),
      presence: presence == null ? null : rcPresence(presence),
      presenceLabel: presence == null ? null : presenceLabel(l10n, presence),
      topic: entry.room?.topic,
    );
  }

  Future<void> _setFavorite(
    BuildContext context,
    String rid, {
    required bool favorite,
  }) async {
    try {
      await account.data.rooms.setFavorite(rid, favorite: favorite);
    } on RcException catch (error) {
      if (!context.mounted) return;
      final text = failureMessage(context.l10n, Failure.fromRc(error));
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));
    }
  }
}
