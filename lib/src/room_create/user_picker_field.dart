import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/room_create/user_picker_cubit.dart';
import 'package:flutchat/src/rooms/room_list_pane.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pole „Dodaj osoby” (`UserAutoCompleteMultiple` oryginału): szukanie, podpowiedzi pod
/// polem (z [UserPickerCubit.rooms] także pokoje), Enter wybiera pierwszą, a wybrani są
/// etykietami, które usuwa kliknięcie.
class UserPickerField extends StatefulWidget {
  const UserPickerField({
    required this.cubit,
    required this.media,
    this.label,
    this.placeholder,
    this.autofocus = false,
    super.key,
  });

  final UserPickerCubit cubit;
  final AccountMedia media;
  final String? label;

  /// Podpowiedź w pustym polu; domyślnie „Dodaj osoby”.
  final String? placeholder;
  final bool autofocus;

  @override
  State<UserPickerField> createState() => _UserPickerFieldState();
}

class _UserPickerFieldState extends State<UserPickerField> {
  final _text = TextEditingController();
  final _focus = FocusNode(debugLabel: 'Dodaj osoby');

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _select(Recipient recipient) {
    widget.cubit
      ..select(recipient)
      ..search('');
    _text.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return BlocBuilder<UserPickerCubit, UserPickerState>(
      bloc: widget.cubit,
      builder: (context, state) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RcTextField(
            controller: _text,
            focusNode: _focus,
            autofocus: widget.autofocus,
            label: widget.label,
            semanticLabel: widget.label ?? l10n.createMembersHint,
            placeholder: widget.placeholder ?? l10n.createMembersHint,
            onChanged: widget.cubit.search,
            onSubmitted: (_) {
              if (state.suggestions.firstOrNull case final first?) {
                _select(first);
              }
            },
            trailing: state.searching
                ? SizedBox.square(
                    dimension: m.iconSizeSmall,
                    child: RcLoadingIndicator(label: context.l10n.loading),
                  )
                : null,
          ),
          if (state.failure case final failure?)
            Padding(
              padding: EdgeInsets.only(top: m.fieldHintGap),
              child: Text(
                failureMessage(l10n, failure),
                style: t.c1.copyWith(color: c.fontDanger),
              ),
            ),
          for (final recipient in state.suggestions)
            RcTapTarget(
              onTap: () => _select(recipient),
              semanticLabel: l10n.createMembersAdd(
                recipient.user?.displayName(useRealName: true) ??
                    recipient.label,
              ),
              excludeVisualSemantics: true,
              builder: (context, interaction) => Container(
                constraints: BoxConstraints(minHeight: m.memberRowHeight),
                color: interaction.hovered || interaction.focused
                    ? c.surfaceHover
                    : null,
                padding: EdgeInsets.symmetric(horizontal: m.spacing(8)),
                child: Row(
                  children: [
                    if (recipient.user case final user?)
                      _Avatar(user: user, media: widget.media)
                    else
                      SizedBox.square(
                        dimension: m.memberAvatar,
                        child: Icon(
                          switch (recipient.entry) {
                            final entry? => roomTypeIcon(entry),
                            null => RcIcons.hash,
                          },
                          size: m.iconSize,
                          color: c.fontSecondaryInfo,
                        ),
                      ),
                    SizedBox(width: m.spacing(8)),
                    Expanded(
                      child: Text(
                        switch (recipient.user) {
                          final user? => _label(user),
                          null => recipient.label,
                        },
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.p2.copyWith(color: c.fontDefault),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (state.selected.isNotEmpty) ...[
            SizedBox(height: m.spacing(8)),
            Wrap(
              spacing: m.spacing(4),
              runSpacing: m.spacing(4),
              children: [
                for (final recipient in state.selected)
                  RcTag(
                    label: '${recipient.label}  ✕',
                    semanticLabel: l10n.createMembersRemove(recipient.label),
                    onPressed: () => widget.cubit.unselect(recipient.id),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String _label(UserRef user) {
  final name = user.name;
  final username = user.username;
  if (name == null || name == username) return username ?? user.id;
  return username == null ? name : '$name ($username)';
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.user, required this.media});

  final UserRef user;
  final AccountMedia media;

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final username = user.username;
    return RcAvatar(
      name: username ?? user.name ?? user.id,
      size: m.memberAvatar,
      image: username == null
          ? null
          : media.userAvatar(
              username,
              size: m.memberAvatar,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
            ),
    );
  }
}
