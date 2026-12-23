import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_room.dart';
import 'package:flutchat/src/message_lists/recipient_picker.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Okno „Utwórz dyskusję” w pokoju [parentRid], opcjonalnie z wiadomości [message] (jak
/// `CreateDiscussion` w oryginale: nazwa, członkowie, pierwsza wiadomość). Po utworzeniu
/// otwiera dyskusję.
Future<void> showCreateDiscussion(
  BuildContext context, {
  required Account account,
  required String parentRid,
  Message? message,
}) async {
  final entry = await account.data.rooms.watchRoom(parentRid).first;
  final settings = await account.data.watchSettings().first;
  if (!context.mounted) return;
  final rid = await showRcModal<String>(
    context: context,
    builder: (_) => CreateDiscussionForm(
      account: account,
      parentRid: parentRid,
      parentTitle: entry?.title(useRealName: settings.useRealName) ?? parentRid,
      message: message,
      encrypted: isEncryptedRoom(entry, settings),
    ),
  );
  if (rid != null && context.mounted) context.go(Routes.room(rid));
}

/// Treść okna „Utwórz dyskusję”; zamyka się z `rid` nowej dyskusji.
class CreateDiscussionForm extends StatefulWidget {
  const CreateDiscussionForm({
    required this.account,
    required this.parentRid,
    required this.parentTitle,
    this.message,
    this.encrypted = false,
    super.key,
  });

  final Account account;
  final String parentRid;
  final String parentTitle;
  final Message? message;

  /// Pokój nadrzędny jest szyfrowany: serwer odrzuca pierwszą wiadomość (`reply`), więc
  /// pole jest wyłączone, jak w oryginale.
  final bool encrypted;

  @override
  State<CreateDiscussionForm> createState() => _CreateDiscussionFormState();
}

class _CreateDiscussionFormState extends State<CreateDiscussionForm> {
  late final _parent = TextEditingController(text: widget.parentTitle);
  final _name = TextEditingController();
  final _reply = TextEditingController();
  List<Recipient> _members = const [];
  bool _busy = false;
  Failure? _failure;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _parent.dispose();
    _name.dispose();
    _reply.dispose();
    super.dispose();
  }

  bool get _ready => _name.text.trim().isNotEmpty && !_busy;

  Future<void> _create() async {
    if (!_ready) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final rid = await widget.account.operations.createDiscussion(
        parentRid: widget.parentRid,
        name: _name.text.trim(),
        parentMessageId: widget.message?.id,
        reply: widget.encrypted ? null : _reply.text.trim(),
        users: [for (final m in _members) ?m.username],
      );
      if (mounted) Navigator.of(context).pop(rid);
    } on RcException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = Failure.fromRc(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final source = widget.message;
    final failure = _failure;
    return RcModal(
      title: l10n.discussionCreateTitle,
      closeLabel: l10n.close,
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        RcButton(
          onPressed: _ready ? _create : null,
          child: Text(l10n.discussionCreate),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: m.spacing(16),
        children: [
          RcTextField(
            controller: _parent,
            label: l10n.discussionParent,
            readOnly: true,
            leading: Icon(
              RcIcons.hash,
              size: m.iconSizeSmall,
              color: c.fontSecondaryInfo,
            ),
          ),
          if (source != null)
            Text(
              l10n.discussionFromMessage(
                plainText(messageBlocks(source)).trim(),
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: t.p2.copyWith(color: c.fontSecondaryInfo),
            ),
          RcTextField(
            controller: _name,
            label: l10n.discussionName,
            isRequired: true,
            autofocus: true,
            textInputAction: TextInputAction.next,
          ),
          RecipientPicker(
            label: l10n.discussionMembers,
            placeholder: l10n.discussionMembersHint,
            removeLabel: l10n.discussionRemoveMember,
            search: (query) => searchPeople(widget.account, query),
            selected: _members,
            onChanged: (members) => setState(() => _members = members),
          ),
          RcTextField(
            controller: _reply,
            label: l10n.discussionMessage,
            enabled: !widget.encrypted,
            description: widget.encrypted
                ? l10n.e2eDiscussionFirstMessageDisabled
                : l10n.discussionMessageHint,
            maxLines: 4,
            minLines: 2,
          ),
          if (failure != null)
            Semantics(
              liveRegion: true,
              child: Text(
                '${l10n.discussionCreateFailed} '
                '${failureMessage(l10n, failure)}',
                style: t.p2.copyWith(color: c.fontDanger),
              ),
            ),
        ],
      ),
    );
  }
}
