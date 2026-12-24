import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/commands/command_texts.dart';
import 'package:flutchat/src/room/content/content_body.dart';
import 'package:flutchat/src/room/content/content_env.dart';
import 'package:flutchat/src/uikit/uikit_cubit.dart';
import 'package:flutchat/src/video_conf/video_conf_block.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Czy wiadomość ma bloki UiKit do pokazania.
bool hasUiKitBlocks(Message message) => message.blocks?.isNotEmpty ?? false;

/// Bloki UiKit wiadomości (UIK-01, UIK-02) z akcjami przez [UiKitCubit]: potwierdzenie przed
/// akcją z `confirm`, elementy nieaktywne w trakcie akcji i komunikat po błędzie.
///
/// Cubit czyta bloki raz, więc zmiana wiadomości (np. aplikacja podmienia bloki) tworzy nowy.
/// Wiadomość z archiwum (usunięta z serwera albo z opuszczonego pokoju) ma bloki bez akcji
/// i rozmowę bez pytania serwera: takie żądania i tak by się nie udały.
class MessageUiKitBlocks extends StatefulWidget {
  const MessageUiKitBlocks({
    required this.message,
    required this.env,
    super.key,
  });

  final Message message;
  final ContentEnv env;

  @override
  State<MessageUiKitBlocks> createState() => _MessageUiKitBlocksState();
}

class _MessageUiKitBlocksState extends State<MessageUiKitBlocks> {
  UiKitCubit? _cubit;

  @override
  void initState() {
    super.initState();
    _cubit = _create();
  }

  UiKitCubit? _create() {
    final account = widget.env.account;
    final api = account.uiKit;
    if (api == null || widget.message.archivedAt != null) return null;
    return UiKitCubit(
      message: widget.message,
      api: api,
      triggers: account.uiKitTriggers,
    );
  }

  @override
  void didUpdateWidget(MessageUiKitBlocks oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.message;
    final now = widget.message;
    if (before.id != now.id ||
        before.updatedAt != now.updatedAt ||
        before.archivedAt != now.archivedAt ||
        oldWidget.env.account != widget.env.account) {
      unawaited(_cubit?.close());
      _cubit = _create();
    }
  }

  @override
  void dispose() {
    unawaited(_cubit?.close());
    super.dispose();
  }

  Future<void> _onAction(UiKitElement element, Object? value) async {
    final cubit = _cubit;
    if (cubit == null) return;
    final confirm = element.confirm;
    if (confirm != null && !await uiKitConfirmed(context, confirm)) return;
    final outcome = await cubit.action(element, value: value);
    if (!mounted) return;
    final env = widget.env;
    switch (outcome) {
      case UiKitOpenUrl(:final url):
        env.actions.onLink(url.toString(), null);
      case UiKitCoreOutcome(
        action: UiKitCoreAction.joinVideoConference,
        :final id,
      ):
        // Jak web: dołączenie z wiadomości z mikrofonem, bez kamery.
        final calls = env.account.videoConf;
        if (calls == null) return _notify(context.l10n.uiKitUnsupported);
        calls.setDevices(mic: true, cam: false);
        unawaited(calls.join(id));
      case UiKitCoreOutcome(action: UiKitCoreAction.callBack, :final id):
        final calls = env.account.videoConf;
        if (calls == null) return _notify(context.l10n.uiKitUnsupported);
        unawaited(calls.requestStart(id));
      case UiKitCoreOutcome():
        _notify(context.l10n.uiKitUnsupported);
      case UiKitNothing() ||
          UiKitSendMessage() ||
          UiKitFillComposer() ||
          UiKitQuoteMessage():
        break;
    }
    // Opcja menu z adresem: adres otwiera klient, wybór i tak idzie do aplikacji.
    if (element case UiKitOverflow(:final options)) {
      final url = options.where((o) => o.value == value).firstOrNull?.url;
      if (url != null) env.actions.onLink(url.toString(), null);
    }
  }

  void _notify(String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));

  void _onError(UiKitState state) {
    final texts = CommandTexts(context.l10n.localeName);
    _notify(
      texts.translate(switch (state.error) {
        UiKitActionError.timeout => CommandTextKeys.uiKitTimeout,
        _ => CommandTextKeys.somethingWentWrong,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _cubit;
    final blocks =
        cubit?.state.blocks ?? parseUiKitBlocks(widget.message.blocks);
    Widget view(bool busy) => RcUiKitBlocks(
      // Nowa wersja wiadomości: wybory i pola od nowa z jej wartości początkowych.
      key: ValueKey((
        widget.message.id,
        widget.message.updatedAt,
        widget.message.archivedAt,
      )),
      blocks: blocks,
      message: true,
      scope: uiKitScope(
        context,
        widget.env,
        busy: busy || cubit == null,
        onAction: (element, value) => unawaited(_onAction(element, value)),
        videoConference: (context, block) => VideoConfMessageBlock(
          account: widget.env.account,
          callId: block.callId,
          rid: widget.message.rid,
          useRealName: widget.env.useRealName,
          offline: widget.message.archivedAt != null,
        ),
      ),
    );
    if (cubit == null) return view(true);
    return BlocConsumer<UiKitCubit, UiKitState>(
      bloc: cubit,
      listenWhen: (previous, current) =>
          current.errorSerial != previous.errorSerial && current.error != null,
      listener: (context, state) => _onError(state),
      buildWhen: (previous, current) => previous.busy != current.busy,
      builder: (context, state) => view(state.busy),
    );
  }
}

/// Pytanie `confirm` elementu UiKit przed akcją; prawda, gdy użytkownik potwierdził.
Future<bool> uiKitConfirmed(
  BuildContext context,
  UiKitConfirmation confirm,
) async {
  final ok = await showRcModal<bool>(
    context: context,
    builder: (context) => RcModal(
      title: uiKitPlainText(context, confirm.title),
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(uiKitPlainText(context, confirm.deny)),
        ),
        RcButton(
          variant: confirm.danger
              ? RcButtonVariant.danger
              : RcButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(uiKitPlainText(context, confirm.confirm)),
        ),
      ],
      child: Text(uiKitPlainText(context, confirm.text)),
    ),
  );
  return ok ?? false;
}

/// Tekst UiKit jednowierszowy: na razie bez słowników aplikacji, więc sam [UiKitText.text]
/// z podstawionymi argumentami `{{x}}`.
String uiKitPlainText(BuildContext context, UiKitText text) {
  if (text.i18nArgs.isEmpty) return text.text;
  return text.text.replaceAllMapped(
    RegExp(r'{{\s*(\w+)\s*}}'),
    (match) => text.i18nArgs[match[1]] ?? match[0]!,
  );
}

/// [RcUiKitScope] wiadomości z kontem [env]: `mrkdwn` przez parser z opcjami konta, obrazy
/// przez pliki konta (dane logowania tylko dla serwera). Okno i panel aplikacji podają
/// też formularz: [valueOf], [onChanged], [onSubmit] i [errors].
RcUiKitScope uiKitScope(
  BuildContext context,
  ContentEnv env, {
  required bool busy,
  required void Function(UiKitElement element, Object? value) onAction,
  Object? Function(UiKitElement element)? valueOf,
  void Function(UiKitElement element, Object? value)? onChanged,
  VoidCallback? onSubmit,
  Map<String, String> errors = const {},
  Widget Function(BuildContext context, UiKitVideoConference block)?
  videoConference,
}) {
  final l10n = context.l10n;
  return RcUiKitScope(
    labels: RcUiKitLabels(
      selectPlaceholder: l10n.uiKitSelect,
      datePlaceholder: l10n.uiKitDate,
      more: l10n.messageTileMore,
      videoConference: l10n.uiKitVideoConference,
      timePlaceholder: l10n.uiKitTime,
      showMore: l10n.uiKitShowMore,
    ),
    busy: busy,
    plain: (text) => uiKitPlainText(context, text),
    // Adresy przeszły `uiKitSafeUrl` (tylko http i https), więc obraz zawsze jest.
    image: (url) => env.media.attachmentImage(url.toString())!,
    onAction: onAction,
    valueOf: valueOf,
    onChanged: onChanged,
    onSubmit: onSubmit,
    errors: errors,
    videoConference: videoConference,
    text: (context, text, style) => switch (text) {
      UiKitMarkdown(:final verbatim) => DefaultTextStyle.merge(
        style: style,
        child: ContentBody(
          blocks: verbatim
              ? textBlocks(uiKitPlainText(context, text))
              : markdownBlocks(
                  uiKitPlainText(context, text),
                  options: env.account.markdown.options,
                ),
          env: env,
        ),
      ),
      UiKitPlainText() => Text(uiKitPlainText(context, text), style: style),
    },
  );
}

/// Stare przyciski załącznika (UIK-05) jak `ActionAttachment` web: adres otwiera
/// przeglądarkę, wiadomość idzie od razu do pokoju z pominięciem komend slash (przycisk
/// nieaktywny do końca wysyłki), odpowiedź trafia do pola pisania, cytat do cytatów.
class AttachmentActionsView extends StatefulWidget {
  const AttachmentActionsView({
    required this.attachment,
    required this.env,
    super.key,
  });

  final Attachment attachment;
  final ContentEnv env;

  @override
  State<AttachmentActionsView> createState() => _AttachmentActionsViewState();
}

class _AttachmentActionsViewState extends State<AttachmentActionsView> {
  bool _busy = false;

  Future<void> _press(AttachmentAction action) async {
    final env = widget.env;
    final message = env.message;
    switch (attachmentActionOutcome(action)) {
      case UiKitOpenUrl(:final url):
        env.actions.onLink(url.toString(), null);
      case UiKitSendMessage(:final text):
        if (message == null) return;
        setState(() => _busy = true);
        try {
          await env.account.data.messages.send(
            message.rid,
            text,
            threadId: message.threadId,
          );
        } on RcException {
          if (mounted) {
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(content: Text(context.l10n.composerSendFailed)),
            );
          }
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      case UiKitFillComposer(:final text):
        env.actions.onFillComposer?.call(text);
      case UiKitQuoteMessage(:final messageId):
        env.actions.onQuoteMessage?.call(messageId);
      case UiKitNothing() || UiKitCoreOutcome():
        break;
    }
  }

  @override
  Widget build(BuildContext context) => RcAttachmentActions(
    actions: parseAttachmentActions(widget.attachment.actions),
    busy: _busy,
    // Adresy przeszły `uiKitSafeUrl` (tylko http i https), więc obraz zawsze jest.
    image: (url) => widget.env.media.attachmentImage(url.toString())!,
    onPressed: (action) => unawaited(_press(action)),
  );
}
