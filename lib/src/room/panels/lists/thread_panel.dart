import 'package:flutchat/src/room/panels/lists/threads_panel.dart';
import 'package:flutchat/src/room/panels/room_panel.dart';
import 'package:flutchat/src/thread/thread_view.dart';
import 'package:material_ui/material_ui.dart';

/// Treść panelu „Wątek” (`/pokoj/<rid>/watek/<id wiadomości>`); bez id lista wątków.
Widget threadPanel(BuildContext context, RoomPanelArgs args) =>
    args.param == null
    ? threadsPanel(context, args)
    : ThreadView(key: ValueKey(args.param), args: args);
