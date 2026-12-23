import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/room_create/user_picker_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pole „Dodaj osoby” (`UserAutoCompleteMultiple` oryginału): szukanie, podpowiedzi pod
/// polem i wybrane osoby jako etykiety, które usuwa kliknięcie.
class UserPickerField extends StatefulWidget {
  const UserPickerField({
    required this.cubit,
    required this.media,
    this.label,
    this.autofocus = false,
    super.key,
  });

  final UserPickerCubit cubit;
  final AccountMedia media;
  final String? label;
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

  void _select(UserRef user) {
    widget.cubit
      ..select(user)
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
            placeholder: l10n.createMembersHint,
            onChanged: widget.cubit.search,
            trailing: state.searching
                ? SizedBox.square(
                    dimension: m.iconSizeSmall,
                    child: const CircularProgressIndicator(),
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
          for (final user in state.suggestions)
            RcTapTarget(
              onTap: () => _select(user),
              semanticLabel: l10n.createMembersAdd(
                user.displayName(useRealName: true),
              ),
              builder: (context, interaction) => Container(
                constraints: BoxConstraints(minHeight: m.memberRowHeight),
                color: interaction.hovered || interaction.focused
                    ? c.surfaceHover
                    : null,
                padding: EdgeInsets.symmetric(horizontal: m.spacing(8)),
                child: Row(
                  children: [
                    _Avatar(user: user, media: widget.media),
                    SizedBox(width: m.spacing(8)),
                    Expanded(
                      child: Text(
                        _label(user),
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
                for (final user in state.selected)
                  RcTag(
                    label: '${user.username ?? user.name ?? user.id}  ✕',
                    semanticLabel: l10n.createMembersRemove(
                      user.username ?? user.name ?? user.id,
                    ),
                    onPressed: () => widget.cubit.unselect(user.id),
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
