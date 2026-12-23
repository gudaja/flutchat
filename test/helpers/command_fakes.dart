import 'dart:async';

import 'package:rc_core/rc_core.dart';

/// Atrapa [RcCommandsApi]: odpowiedzi ustawia test; każde wywołanie jest zapisywane.
/// Odpowiedzi podglądu można przytrzymać przez [previewReplies] (Completer per wywołanie).
class FakeCommandsApi implements RcCommandsApi {
  FakeCommandsApi({this.serverCommands = const [], this.pageSize = 50});

  List<SlashCommand> serverCommands;
  final int pageSize;

  /// Kolejne odpowiedzi `appsLoaded` (po wyczerpaniu: true).
  final appsLoaded = <bool>[];
  Exception? listError;
  Exception? runError;
  Exception? previewRunError;

  /// Gdy prawda, każde `runCommand` czeka na swój Completer z [runHolds].
  bool holdRuns = false;
  final runHolds = <Completer<void>>[];
  final listCalls = <int>[];
  final runs = <SlashCommandCall>[];
  final previewCalls = <(String, String, String)>[];
  final previewReplies = <Completer<CommandPreview?>>[];
  final previewRuns = <(SlashCommandCall, CommandPreviewItem)>[];

  /// Gdy ustawione, `runCommandPreview` czeka na jego zakończenie.
  Completer<void>? previewRunHold;

  @override
  Future<SlashCommandPage> commands({int offset = 0, int count = 50}) async {
    listCalls.add(offset);
    if (listError case final error?) throw error;
    if (appsLoaded.isNotEmpty && !appsLoaded.removeAt(0)) {
      return (commands: const <SlashCommand>[], total: 0, appsLoaded: false);
    }
    final page = serverCommands.skip(offset).take(pageSize).toList();
    return (commands: page, total: serverCommands.length, appsLoaded: true);
  }

  @override
  Future<void> runCommand(SlashCommandCall call) async {
    runs.add(call);
    if (holdRuns) {
      final hold = Completer<void>();
      runHolds.add(hold);
      await hold.future;
    }
    if (runError case final error?) throw error;
  }

  @override
  Future<CommandPreview?> commandPreview(
    String command,
    String params,
    String roomId,
  ) {
    previewCalls.add((command, params, roomId));
    final reply = Completer<CommandPreview?>();
    previewReplies.add(reply);
    return reply.future;
  }

  @override
  Future<void> runCommandPreview(
    SlashCommandCall call,
    CommandPreviewItem item,
  ) async {
    previewRuns.add((call, item));
    await previewRunHold?.future;
    if (previewRunError case final error?) throw error;
  }
}

/// Atrapa [RcUiKitApi]: odpowiedź każdej akcji to Completer z [replies].
class FakeUiKitApi implements RcUiKitApi {
  final actions = <(UiKitBlockAction, String)>[];
  final replies = <Completer<UiKitServerInteraction?>>[];

  @override
  Future<UiKitServerInteraction?> sendBlockAction(
    UiKitBlockAction action, {
    required String triggerId,
  }) {
    actions.add((action, triggerId));
    final reply = Completer<UiKitServerInteraction?>();
    replies.add(reply);
    return reply.future;
  }

  /// Interakcje okien, paneli i banerów: (appId, ciało).
  final interactions = <(String, Json)>[];
  final interactionReplies = <Completer<UiKitServerInteraction?>>[];

  @override
  Future<UiKitServerInteraction?> sendInteraction(String appId, Json body) {
    interactions.add((appId, body));
    final reply = Completer<UiKitServerInteraction?>();
    interactionReplies.add(reply);
    return reply.future;
  }
}
