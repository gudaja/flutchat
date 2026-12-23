import 'dart:async';

import 'package:flutchat/src/uikit/uikit_triggers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Błąd ostatniej akcji, do pokazania jako komunikat (tekst wybiera ekran:
/// `UIKit_Interaction_Timeout` albo `Something_went_wrong`, patrz `CommandTexts`).
enum UiKitActionError { timeout, failed }

@immutable
final class UiKitState {
  const UiKitState({
    this.blocks = const [],
    this.attachmentActions = const [],
    this.busy = false,
    this.error,
    this.errorSerial = 0,
  });

  /// Bloki z `Message.blocks`.
  final List<UiKitBlock> blocks;

  /// Stare przyciski z `attachments[].actions`, po kolei dla każdego załącznika.
  final List<List<AttachmentAction>> attachmentActions;

  /// Trwa akcja wysłana do aplikacji: kolejne naciśnięcia są ignorowane, ekran może
  /// wyszarzyć elementy.
  final bool busy;
  final UiKitActionError? error;

  /// Rośnie przy każdym błędzie, żeby ten sam błąd dwa razy z rzędu też dał komunikat.
  final int errorSerial;

  UiKitState copyWith({
    bool? busy,
    UiKitActionError? Function()? error,
    int? errorSerial,
  }) => UiKitState(
    blocks: blocks,
    attachmentActions: attachmentActions,
    busy: busy ?? this.busy,
    error: error == null ? this.error : error(),
    errorSerial: errorSerial ?? this.errorSerial,
  );

  @override
  bool operator ==(Object other) =>
      other is UiKitState &&
      listEquals(other.blocks, blocks) &&
      listEquals(other.attachmentActions, attachmentActions) &&
      other.busy == busy &&
      other.error == error &&
      other.errorSerial == errorSerial;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(blocks),
    Object.hashAll(attachmentActions),
    busy,
    error,
    errorSerial,
  );

  @override
  String toString() =>
      'UiKitState(${blocks.length} bloków, busy: $busy, błąd: $error)';
}

/// Co ekran ma zrobić po akcji użytkownika.
@immutable
sealed class UiKitOutcome {
  const UiKitOutcome();
}

/// Nic (akcja wysłana do aplikacji albo zignorowana: trwa inna, zły `appId`).
final class UiKitNothing extends UiKitOutcome {
  const UiKitNothing();

  @override
  bool operator ==(Object other) => other is UiKitNothing;

  @override
  int get hashCode => (UiKitNothing).hashCode;
}

/// Otworzyć adres http(s) (przycisk z `url`, opcja z `url`, stary przycisk z adresem).
final class UiKitOpenUrl extends UiKitOutcome {
  const UiKitOpenUrl(this.url, {this.webview = false});

  final Uri url;
  final bool webview;

  @override
  bool operator ==(Object other) =>
      other is UiKitOpenUrl && other.url == url && other.webview == webview;

  @override
  int get hashCode => Object.hash(url, webview);
}

/// Akcje wbudowanych „aplikacji” serwera, obsługiwane przez klienta, nie przez
/// `ui.interaction` (jak w `useMessageBlockContextValue` web).
enum UiKitCoreAction {
  /// `videoconf-core`/`join`: dołączyć do rozmowy [UiKitCoreOutcome.id] (callId).
  joinVideoConference,

  /// `videoconf-core`/`callBack`: oddzwonić w pokoju [UiKitCoreOutcome.id].
  callBack,

  /// `media-call-core`/`open-history`: historia połączeń.
  openCallHistory,

  /// `mention-core`/`share-message`: przekazać wiadomość wspomnianym osobom.
  shareMessage,
}

final class UiKitCoreOutcome extends UiKitOutcome {
  const UiKitCoreOutcome(this.action, this.id, {this.value});

  final UiKitCoreAction action;

  /// `blockId` elementu (callId, rid albo id wiadomości).
  final String id;
  final Object? value;

  @override
  bool operator ==(Object other) =>
      other is UiKitCoreOutcome &&
      other.action == action &&
      other.id == id &&
      other.value == value;

  @override
  int get hashCode => Object.hash(action, id, value);
}

/// Stary przycisk: wysłać [text] jako wiadomość.
final class UiKitSendMessage extends UiKitOutcome {
  const UiKitSendMessage(this.text);

  final String text;

  @override
  bool operator ==(Object other) =>
      other is UiKitSendMessage && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

/// Stary przycisk: wstawić [text] do pola pisania.
final class UiKitFillComposer extends UiKitOutcome {
  const UiKitFillComposer(this.text);

  final String text;

  @override
  bool operator ==(Object other) =>
      other is UiKitFillComposer && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

/// Stary przycisk: zacytować wiadomość [messageId] w polu pisania.
final class UiKitQuoteMessage extends UiKitOutcome {
  const UiKitQuoteMessage(this.messageId);

  final String messageId;

  @override
  bool operator ==(Object other) =>
      other is UiKitQuoteMessage && other.messageId == messageId;

  @override
  int get hashCode => messageId.hashCode;
}

/// Bloki UiKit i stare przyciski jednej wiadomości (UIK-01, UIK-02, UIK-05).
///
/// Akcja na elemencie idzie do `POST /api/apps/ui.interaction/<appId>` z nowym `triggerId`
/// z [UiKitTriggers]. Na odpowiedź czeka [timeout] (5 s jak web); w tym czasie kolejne akcje
/// tej wiadomości są ignorowane. Odpowiedź z treści HTTP trafia do [UiKitTriggers.handle],
/// a stamtąd do ekranów okien i banerów; po czasie albo przy błędzie stan dostaje
/// [UiKitState.error].
class UiKitCubit extends Cubit<UiKitState> {
  UiKitCubit({
    required this.message,
    required this._api,
    required this._triggers,
    this.timeout = const Duration(seconds: 5),
  }) : super(
         UiKitState(
           blocks: parseUiKitBlocks(message.blocks),
           attachmentActions: List.unmodifiable([
             for (final attachment in message.attachments)
               parseAttachmentActions(attachment.actions),
           ]),
         ),
       );

  final Message message;
  final RcUiKitApi _api;
  final UiKitTriggers _triggers;
  final Duration timeout;
  bool _closing = false;

  /// Akcja na elemencie: [value] to wartość wybrana przez użytkownika (opcja, data, lista
  /// wartości); dla przycisku jego `value`.
  Future<UiKitOutcome> action(UiKitElement element, {Object? value}) async {
    final appId = element.appId;
    final actionId = element.actionId;
    final blockId = element.blockId ?? '';
    final payload = value ?? (element is UiKitButton ? element.value : null);
    final link = switch (element) {
      UiKitButton(:final url?) => UiKitOpenUrl(url),
      _ => null,
    };
    if (actionId == null || appId == null) {
      return link ?? const UiKitNothing();
    }
    final core = switch ((appId, actionId)) {
      ('videoconf-core', 'join') => UiKitCoreAction.joinVideoConference,
      ('videoconf-core', 'callBack') => UiKitCoreAction.callBack,
      ('media-call-core', 'open-history') => UiKitCoreAction.openCallHistory,
      ('mention-core', 'share-message') => UiKitCoreAction.shareMessage,
      _ => null,
    };
    if (core != null) return UiKitCoreOutcome(core, blockId, value: payload);
    if (!isValidUiKitAppId(appId) || state.busy || _closing) {
      return link ?? const UiKitNothing();
    }
    // Przycisk z adresem: adres otwiera ekran, a akcja i tak idzie do aplikacji.
    unawaited(
      _send(
        UiKitBlockAction(
          appId: appId,
          actionId: actionId,
          blockId: blockId,
          value: payload,
          messageId: message.id,
          roomId: message.rid,
          threadId: message.threadId,
        ),
      ),
    );
    return link ?? const UiKitNothing();
  }

  Future<void> _send(UiKitBlockAction action) async {
    final triggerId = _triggers.create(action.appId);
    emit(state.copyWith(busy: true, error: () => null));
    UiKitActionError? error;
    try {
      final interaction = await _api
          .sendBlockAction(action, triggerId: triggerId)
          .timeout(timeout);
      if (interaction != null) _triggers.handle(interaction);
    } on TimeoutException {
      error = UiKitActionError.timeout;
    } on RcException {
      error = UiKitActionError.failed;
    }
    if (_closing) return;
    emit(
      state.copyWith(
        busy: false,
        error: () => error,
        errorSerial: error == null ? null : state.errorSerial + 1,
      ),
    );
  }

  /// Stary przycisk z załącznika: wynik wykonuje ekran (bez zapytania do serwera).
  UiKitOutcome attachmentAction(AttachmentAction action) =>
      attachmentActionOutcome(action);

  @override
  Future<void> close() {
    _closing = true;
    return super.close();
  }
}

/// Co zrobić po naciśnięciu starego przycisku załącznika (bez zapytania do serwera).
UiKitOutcome attachmentActionOutcome(AttachmentAction action) {
  if (action.url case final url?) {
    return UiKitOpenUrl(url, webview: action.isWebview);
  }
  final text = action.message;
  switch (action.processing) {
    case AttachmentActionProcessing.sendMessage:
      return text == null || text.isEmpty
          ? const UiKitNothing()
          : UiKitSendMessage(text);
    case AttachmentActionProcessing.respondWithMessage:
      return text == null || text.isEmpty
          ? const UiKitNothing()
          : UiKitFillComposer(text);
    case AttachmentActionProcessing.respondWithQuotedMessage:
      final id = action.messageId;
      return id == null || id.isEmpty
          ? const UiKitNothing()
          : UiKitQuoteMessage(id);
  }
}
