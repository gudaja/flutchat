import 'dart:async';

import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/preferences/preference_fields.dart';
import 'package:flutchat/src/profile/account_dialogs.dart';
import 'package:flutchat/src/profile/account_nav.dart';
import 'package:flutchat/src/profile/own_account_cubit.dart';
import 'package:flutchat/src/profile/profile_cubit.dart';
import 'package:flutchat/src/room/composer/media_picker.dart';
import 'package:flutchat/src/room/composer/uploads.dart';
import 'package:flutchat/src/room_info/panel_parts.dart';
import 'package:flutchat/src/rooms/room_list_peers.dart';
import 'package:flutchat/src/session/account.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Strona profilu (`/konto/profil`, PRF-03 i PRF-05), jak „Profile” oryginału: awatar,
/// imię, nazwa, pseudonim, opis, e-mail, pola własne, wylogowanie z innych miejsc
/// i usunięcie konta.
class ProfilePage extends StatelessWidget {
  const ProfilePage({this.leaveGuard, super.key});

  final AccountLeaveGuard? leaveGuard;

  @override
  Widget build(BuildContext context) {
    final account = context.select<SessionCubit, Account?>(
      (cubit) => cubit.state.account,
    );
    if (account == null) return const SizedBox.shrink();
    final own = switch (account.api) {
      final RcOwnAccountApi api => api,
      _ => null,
    };
    final session = context.read<SessionCubit>();
    return MultiBlocProvider(
      key: ObjectKey(account),
      providers: [
        BlocProvider(
          create: (_) => ProfileCubit(
            rest: account.api,
            events: account.realtime.events,
            settings: account.data.watchSettings(),
          ),
        ),
        if (own != null)
          BlocProvider(
            create: (_) =>
                OwnAccountCubit(api: own, runDeletion: session.deleteAccount),
          ),
      ],
      child: StreamBuilder<ServerSettings>(
        stream: account.data.watchSettings(),
        builder: (context, snapshot) => ProfileView(
          media: account.media,
          ownAccount: own != null,
          allowDeleteAccount:
              snapshot.data?.flag('Accounts_AllowDeleteOwnAccount') ?? false,
          messageErasureType: snapshot.data?.values['Message_ErasureType'],
          leaveGuard: leaveGuard,
        ),
      ),
    );
  }
}

/// Treść strony profilu nad [ProfileCubit] (i [OwnAccountCubit], gdy [ownAccount]).
class ProfileView extends StatefulWidget {
  const ProfileView({
    this.media,
    this.ownAccount = false,
    this.allowDeleteAccount = false,
    this.messageErasureType,
    this.leaveGuard,
    this.picker = const PlatformMediaPicker(),
    super.key,
  });

  /// Obrazy awatarów; null w testach (sam inicjał).
  final AccountMedia? media;

  /// Jest [OwnAccountCubit]: link potwierdzający, wylogowanie innych sesji, usunięcie.
  final bool ownAccount;

  /// `Accounts_AllowDeleteOwnAccount`.
  final bool allowDeleteAccount;

  /// `Message_ErasureType`: treść ostrzeżenia przed usunięciem konta.
  final Object? messageErasureType;
  final AccountLeaveGuard? leaveGuard;
  final MediaPicker picker;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  VoidCallback? _detach;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<ProfileCubit>();
    _detach = widget.leaveGuard?.attach(() => cubit.state.isDirty);
  }

  @override
  void dispose() {
    _detach?.call();
    super.dispose();
  }

  Future<void> _save() async {
    final cubit = context.read<ProfileCubit>();
    final l10n = context.l10n;
    final result = await cubit.save();
    if (!mounted) return;
    switch (result) {
      case ProfileSaveResult.saved:
        showNotice(context, l10n.accountSaved);
      case ProfileSaveResult.secondFactorRequired:
        await showSecondFactorDialog<ProfileState>(
          context,
          cubit,
          prompt: (state) => state.secondFactor,
          busy: (state) => state.saving,
          confirm: (input) async {
            final confirmed = await cubit.confirmSecondFactor(input);
            if (mounted && confirmed == ProfileSaveResult.saved) {
              showNotice(context, l10n.accountSaved);
            }
          },
          cancel: cubit.cancelSecondFactor,
          resend: cubit.resendEmailCode,
        );
      case ProfileSaveResult.invalid ||
          ProfileSaveResult.failed ||
          ProfileSaveResult.ignored:
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<ProfileCubit>().state;
    final cubit = context.read<ProfileCubit>();
    final m = RcMetrics.of(context);
    if (state.status != ProfileStatus.ready) {
      return AccountPageFrame(
        title: l10n.accountProfile,
        children: [
          if (state.status == ProfileStatus.loading)
            Center(child: RcLoadingIndicator(label: context.l10n.loading))
          else ...[
            Text(l10n.accountLoadFailed),
            SizedBox(height: m.spacing(16)),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.medium,
                onPressed: cubit.retry,
                child: Text(l10n.retry),
              ),
            ),
          ],
        ],
      );
    }
    final failure = state.failure;
    return AccountPageFrame(
      title: l10n.accountProfile,
      footer: state.isDirty
          ? [
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.medium,
                onPressed: state.saving ? null : cubit.discard,
                child: Text(l10n.cancel),
              ),
              RcButton(
                size: RcButtonSize.medium,
                onPressed: state.canSave ? _save : null,
                child: Text(l10n.accountSave),
              ),
            ]
          : null,
      children: [
        if (failure != null) ...[
          FailureText(switch (state.customFieldRejection) {
            final rejection? => l10n.registerCustomFieldRejectedField(
              rejection.field.title,
            ),
            null => profileFailureText(l10n, failure),
          }),
          SizedBox(height: m.spacing(16)),
        ],
        _AvatarEditor(
          media: widget.media,
          picker: widget.picker,
          ownAccount: widget.ownAccount,
        ),
        SizedBox(height: m.spacing(24)),
        const _ProfileFields(),
        if (widget.ownAccount) ...[
          const AccountDivider(),
          Wrap(
            spacing: m.spacing(8),
            runSpacing: m.spacing(8),
            children: [
              const _LogoutOthersButton(),
              if (widget.allowDeleteAccount)
                RcButton(
                  variant: RcButtonVariant.secondaryDanger,
                  size: RcButtonSize.medium,
                  onPressed: () => showDeleteAccountDialog(
                    context,
                    context.read<OwnAccountCubit>(),
                    hasPassword: state.profile?.hasPassword ?? true,
                    erasureType: widget.messageErasureType,
                  ),
                  child: Text(l10n.accountDelete),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Tekst błędu zapisu profilu, hasła albo awatara (kody serwera z [ProfileErrorCodes]).
String profileFailureText(AppLocalizations l10n, Failure failure) =>
    switch (failure.code) {
      ProfileErrorCodes.identity => l10n.accountErrorIdentity,
      ProfileErrorCodes.blockedUsername => l10n.accountUsernameBlocked,
      ProfileErrorCodes.passwordPolicy => l10n.accountErrorPasswordPolicy,
      ProfileErrorCodes.samePassword => l10n.accountErrorSamePassword,
      ProfileErrorCodes.passwordInHistory => l10n.accountErrorPasswordHistory,
      ProfileErrorCodes.emailUnavailable => l10n.accountErrorEmailUnavailable,
      ProfileErrorCodes.invalidEmail => l10n.accountEmailInvalid,
      ProfileErrorCodes.bioTooLong => l10n.accountTooLong(maxBioLength),
      ProfileErrorCodes.nicknameTooLong => l10n.accountTooLong(
        maxNicknameLength,
      ),
      ProfileErrorCodes.invalidAvatarUrl => l10n.accountAvatarInvalidUrl,
      AccountAccessErrorCodes.customField => l10n.registerCustomFieldRejected,
      _ => failureMessage(l10n, failure),
    };

/// Błąd nad formularzem, czytany od razu przez czytnik ekranu.
class FailureText extends StatelessWidget {
  const FailureText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Text(text, style: t.p2.copyWith(color: c.fontDanger)),
    );
  }
}

class _AvatarEditor extends StatefulWidget {
  const _AvatarEditor({
    required this.media,
    required this.picker,
    required this.ownAccount,
  });

  final AccountMedia? media;
  final MediaPicker picker;
  final bool ownAccount;

  @override
  State<_AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends State<_AvatarEditor> {
  final _url = TextEditingController();
  Future<List<AvatarSuggestion>>? _suggestions;

  @override
  void initState() {
    super.initState();
    if (widget.ownAccount) {
      _suggestions = context.read<OwnAccountCubit>().avatarSuggestions();
    }
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _upload() async {
    final cubit = context.read<ProfileCubit>();
    final l10n = context.l10n;
    final files = await widget.picker.pick(
      kind: MediaPickKind.images,
      multiple: false,
    );
    final file = files.firstOrNull;
    if (file == null || !mounted) return;
    final rejection = await cubit.chooseAvatarFile(file);
    if (rejection == null || !mounted) return;
    showNotice(
      context,
      uploadRejectionText(
        l10n,
        rejection,
        name: file.name,
        maxFileSize: cubit.maxAvatarFileSize,
      ),
    );
  }

  void _useUrl() {
    if (_url.text.trim().isEmpty) return;
    if (context.read<ProfileCubit>().chooseAvatarUrl(_url.text)) _url.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final cubit = context.read<ProfileCubit>();
    final state = context.watch<ProfileCubit>().state;
    final username = state.profile?.username ?? '';
    final draft = state.avatarDraft;
    // Etag z listy pokoi: zdarzenie zmiany awatara przychodzi tam od razu, także po
    // przywróceniu domyślnego.
    final etag =
        context.select<RoomListPeersCubit?, String?>(
          (cubit) => cubit?.state.avatarEtags[username],
        ) ??
        state.profile?.avatarETag;
    final size = m.spacing(124);
    final image = switch (draft) {
      null => widget.media?.userAvatar(
        username,
        size: size,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        etag: etag,
      ),
      AvatarFileDraft(:final bytes) => MemoryImage(bytes),
      AvatarUrlDraft(:final preview?) => MemoryImage(preview),
      AvatarUrlDraft(:final url) => NetworkImage(
        url.toString(),
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      ),
      AvatarResetDraft() => null,
    };
    final avatarFailure = state.avatarFailure;
    final enabled = state.rules.avatar && !state.avatarBusy && !state.saving;
    final avatar = RcAvatar(
      name: username,
      size: size,
      image: image,
      semanticLabel: draft == null ? l10n.accountAvatar : l10n.accountAvatarNew,
    );
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: m.spacing(8),
          runSpacing: m.spacing(8),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: enabled ? _upload : null,
              child: Text(l10n.accountAvatarUpload),
            ),
            RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.medium,
              onPressed: enabled && draft is! AvatarResetDraft
                  ? cubit.chooseAvatarReset
                  : null,
              child: Text(l10n.accountAvatarReset),
            ),
            if (draft != null)
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.medium,
                onPressed: enabled ? cubit.clearAvatarDraft : null,
                child: Text(l10n.accountAvatarDiscard),
              ),
            if (_suggestions case final suggestions?)
              FutureBuilder<List<AvatarSuggestion>>(
                future: suggestions,
                builder: (context, snapshot) => Wrap(
                  spacing: m.spacing(8),
                  children: [
                    for (final suggestion
                        in snapshot.data ?? const <AvatarSuggestion>[])
                      RcTapTarget(
                        onTap: enabled
                            ? () => cubit.chooseAvatarUrl(
                                suggestion.url.toString(),
                                preview: suggestion.image,
                              )
                            : null,
                        semanticLabel: l10n.accountAvatarSuggestion(
                          suggestion.service,
                        ),
                        builder: (context, _) => RcAvatar(
                          name: suggestion.service,
                          size: m.buttonHeightMedium,
                          image: MemoryImage(suggestion.image),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
        SizedBox(height: m.spacing(16)),
        ListenableBuilder(
          listenable: _url,
          builder: (context, _) => RcTextField(
            controller: _url,
            label: l10n.accountAvatarUrl,
            placeholder: 'https://',
            enabled: enabled,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _useUrl(),
            trailing: RcIconButton(
              icon: RcIcons.plus,
              size: RcIconButtonSize.small,
              semanticLabel: l10n.accountAvatarUrlAdd,
              onPressed: enabled && _url.text.trim().isNotEmpty
                  ? _useUrl
                  : null,
            ),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.accountAvatar,
          style: t.p2m.copyWith(color: c.fontTitlesLabels),
        ),
        SizedBox(height: m.fieldLabelGap),
        if (!state.rules.avatar) ...[
          Align(alignment: AlignmentDirectional.centerStart, child: avatar),
          SizedBox(height: m.fieldHintGap),
          Text(
            l10n.accountAvatarDisabled,
            style: t.c1.copyWith(color: c.fontHint),
          ),
        ] else
          LayoutBuilder(
            builder: (context, constraints) =>
                constraints.maxWidth < m.spacing(400)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: avatar,
                      ),
                      SizedBox(height: m.spacing(16)),
                      controls,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      avatar,
                      SizedBox(width: m.spacing(16)),
                      Expanded(child: controls),
                    ],
                  ),
          ),
        if (avatarFailure != null) ...[
          SizedBox(height: m.fieldHintGap),
          FailureText(profileFailureText(l10n, avatarFailure)),
        ],
      ],
    );
  }
}

class _ProfileFields extends StatelessWidget {
  const _ProfileFields();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final state = context.watch<ProfileCubit>().state;
    final cubit = context.read<ProfileCubit>();
    final rules = state.rules;
    final disabled = l10n.accountFieldDisabled;
    final gap = SizedBox(height: m.spacing(16));
    final usernameError = switch (state.usernameCheck) {
      UsernameCheck.taken => l10n.accountUsernameTaken,
      UsernameCheck.invalid => l10n.accountUsernameInvalid,
      UsernameCheck.blocked => l10n.accountUsernameBlocked,
      UsernameCheck.empty => l10n.accountRequired,
      _ => null,
    };
    final usernameHint = switch (state.usernameCheck) {
      UsernameCheck.checking => l10n.accountUsernameChecking,
      UsernameCheck.available => l10n.accountUsernameAvailable,
      _ => rules.username ? null : disabled,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SyncedText(
          value: state.name,
          builder: (context, controller) => RcTextField(
            controller: controller,
            label: l10n.accountName,
            description: rules.realName ? null : disabled,
            enabled: rules.realName,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.next,
            onChanged: cubit.setName,
          ),
        ),
        gap,
        SyncedText(
          value: state.username,
          builder: (context, controller) => RcTextField(
            controller: controller,
            label: l10n.accountUsername,
            isRequired: true,
            description: usernameHint,
            errorText: usernameError,
            enabled: rules.username,
            leading: const _AtSign(),
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.username],
            textInputAction: TextInputAction.next,
            onChanged: cubit.setUsername,
          ),
        ),
        gap,
        SyncedText(
          value: state.nickname,
          builder: (context, controller) => RcTextField(
            controller: controller,
            label: l10n.accountNickname,
            description: rules.profile ? null : disabled,
            errorText: state.nicknameTooLong
                ? l10n.accountTooLong(maxNicknameLength)
                : null,
            enabled: rules.profile,
            autofillHints: const [AutofillHints.nickname],
            textInputAction: TextInputAction.next,
            onChanged: cubit.setNickname,
          ),
        ),
        gap,
        SyncedText(
          value: state.bio,
          builder: (context, controller) => RcTextField(
            controller: controller,
            label: l10n.accountBio,
            description: rules.profile ? null : disabled,
            errorText: state.bioTooLong
                ? l10n.accountTooLong(maxBioLength)
                : null,
            enabled: rules.profile,
            maxLines: 4,
            minLines: 2,
            keyboardType: TextInputType.multiline,
            onChanged: cubit.setBio,
          ),
        ),
        gap,
        const _EmailField(),
        for (final field in state.customFieldDefinitions) ...[
          gap,
          _CustomField(field),
        ],
      ],
    );
  }
}

class _AtSign extends StatelessWidget {
  const _AtSign();

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final t = RcTypography.of(context);
    return ExcludeSemantics(
      child: Text('@', style: t.p2.copyWith(color: c.fontHint)),
    );
  }
}

class _EmailField extends StatelessWidget {
  const _EmailField();

  Future<void> _resend(BuildContext context, String email) async {
    final l10n = context.l10n;
    final failure = await context.read<OwnAccountCubit>().sendVerificationEmail(
      email,
    );
    if (!context.mounted) return;
    if (failure == null) {
      showNotice(context, l10n.accountEmailSent);
    } else {
      showFailure(context, failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final state = context.watch<ProfileCubit>().state;
    final cubit = context.read<ProfileCubit>();
    final profile = state.profile;
    final saved = profile?.email;
    final unchanged = saved != null && state.email.trim() == saved;
    final verified = unchanged && (profile?.emailVerified ?? false);
    final own = context.select<OwnAccountCubit?, OwnAccountAction?>(
      (cubit) => cubit?.state,
    );
    final hasOwn = context.read<OwnAccountCubit?>() != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SyncedText(
          value: state.email,
          builder: (context, controller) => RcTextField(
            controller: controller,
            label: l10n.accountEmail,
            description: !state.rules.email
                ? l10n.accountFieldDisabled
                : !unchanged
                ? null
                : verified
                ? l10n.accountEmailVerified
                : l10n.accountEmailNotVerified,
            errorText: state.emailMissing
                ? l10n.accountRequired
                : state.emailValid
                ? null
                : l10n.accountEmailInvalid,
            enabled: state.rules.email,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            onChanged: cubit.setEmail,
            trailing: unchanged
                ? Icon(
                    verified ? RcIcons.circleCheck : RcIcons.mail,
                    size: m.iconSize,
                    color: verified ? c.statusFontOnSuccess : c.fontHint,
                  )
                : null,
          ),
        ),
        if (unchanged && !verified && hasOwn) ...[
          SizedBox(height: m.spacing(8)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RcButton(
              variant: RcButtonVariant.secondary,
              size: RcButtonSize.small,
              onPressed: own == null ? () => _resend(context, saved) : null,
              child: Text(l10n.accountEmailResend),
            ),
          ),
        ],
      ],
    );
  }
}

/// Pole własne serwera z etykietą z ustawień (`label`, jak w oryginale) i błędem przy polu,
/// także wtedy, gdy zapis odrzucił serwer (NAP-04); pole odrzucone przez serwer dostaje fokus.
class _CustomField extends StatefulWidget {
  const _CustomField(this.field);

  final CustomFieldDefinition field;

  @override
  State<_CustomField> createState() => _CustomFieldState();
}

class _CustomFieldState extends State<_CustomField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    final l10n = context.l10n;
    final state = context.watch<ProfileCubit>().state;
    final cubit = context.read<ProfileCubit>();
    final enabled = state.rules.profile;
    final rejection = state.customFieldRejection?.field.name == field.name
        ? state.customFieldRejection
        : null;
    String text(CustomFieldError? error, {int? limit}) => switch (error) {
      null => '',
      CustomFieldError.required => l10n.accountRequired,
      CustomFieldError.notAnOption => l10n.accountCustomChoose,
      CustomFieldError.tooShort => l10n.accountCustomTooShort(
        limit ?? field.minLength ?? 0,
      ),
      CustomFieldError.tooLong => l10n.accountTooLong(
        limit ?? field.maxLength ?? 0,
      ),
    };
    final error = rejection != null
        ? text(rejection.error, limit: rejection.limit)
        : state.customFieldErrors[field.name] == null
        ? null
        : text(state.customFieldErrors[field.name]);
    final Widget input;
    if (field.type == CustomFieldType.select) {
      input = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PreferenceSelect<String>(
            label: field.title,
            value: state.customField(field),
            options: [for (final option in field.options) (option, option)],
            onChanged: enabled
                ? (value) => cubit.setCustomField(field.name, value)
                : null,
          ),
          if (error != null) FailureText(error),
        ],
      );
    } else {
      input = SyncedText(
        value: state.customField(field),
        builder: (context, controller) => RcTextField(
          controller: controller,
          focusNode: _focus,
          label: field.title,
          isRequired: field.required,
          errorText: error,
          enabled: enabled,
          onChanged: (value) => cubit.setCustomField(field.name, value),
        ),
      );
    }
    return BlocListener<ProfileCubit, ProfileState>(
      listenWhen: (previous, current) =>
          current.customFieldRejection?.field.name == field.name &&
          previous.customFieldRejection != current.customFieldRejection,
      listener: (context, state) => _focus.requestFocus(),
      child: input,
    );
  }
}

class _LogoutOthersButton extends StatelessWidget {
  const _LogoutOthersButton();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final busy = context.select<OwnAccountCubit, bool>(
      (cubit) => cubit.state != null,
    );
    return RcButton(
      variant: RcButtonVariant.secondary,
      size: RcButtonSize.medium,
      onPressed: busy
          ? null
          : () async {
              final failure = await context
                  .read<OwnAccountCubit>()
                  .logoutOtherClients();
              if (!context.mounted) return;
              if (failure == null) {
                showNotice(context, l10n.accountLogoutOthersDone);
              } else {
                showFailure(context, failure);
              }
            },
      child: Text(l10n.accountLogoutOthers),
    );
  }
}
