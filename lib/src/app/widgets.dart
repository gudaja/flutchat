import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wąska kolumna formularza na środku ekranu, przewijana na małych oknach.
class FormColumn extends StatelessWidget {
  const FormColumn({required this.children, super.key});

  final List<Widget> children;

  // Szerokość formularza jak w oknach logowania oryginału.
  static const maxWidth = 420.0;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(RcMetrics.of(context).spacing(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}

/// Komunikat o błędzie, odczytywany przez czytniki ekranu od razu po pojawieniu się.
class ErrorText extends StatelessWidget {
  const ErrorText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      style: RcTypography.of(context).p2
          .copyWith(color: Theme.of(context).colorScheme.error),
    ),
  );
}

/// Informacja na pasku: wyróżnione tło, ikona i tekst.
class NoticeBar extends StatelessWidget {
  const NoticeBar({
    required this.icon,
    required this.text,
    this.action,
    super.key,
  });

  final IconData icon;
  final String text;

  /// Przycisk na końcu paska (etykieta i działanie).
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final action = this.action;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: scheme.secondaryContainer,
        child: ListTile(
          leading: Icon(icon, color: scheme.onSecondaryContainer),
          title: Text(text),
          textColor: scheme.onSecondaryContainer,
          trailing: action == null
              ? null
              : RcButton(
                  variant: RcButtonVariant.secondary,
                  size: RcButtonSize.small,
                  onPressed: action.$2,
                  child: Text(action.$1),
                ),
        ),
      ),
    );
  }
}

/// Komunikaty o sesji: wygasła, nie przetrwa zamknięcia programu, nie dała się otworzyć.
class SessionNotices extends StatelessWidget {
  const SessionNotices({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SessionCubit>().state;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.status == SessionStatus.tokenRejected)
          NoticeBar(
            icon: state.keysReset ? RcIcons.key : RcIcons.clock,
            text: state.keysReset
                ? l10n.loginE2eKeysReset
                : l10n.loginSessionExpired,
          ),
        // Wygasła sesja konta w tle (KS-06): reszta działa, to konto czeka na logowanie.
        // Przycisk przechodzi do jego logowania także wtedy, gdy wygasły wszystkie konta i nie
        // ma paska kont. Po resecie kluczy w tej aplikacji komunikat mówi o resecie.
        for (final entry in state.accounts)
          if (entry.status == AccountEntryStatus.rejected &&
              entry.key != state.activeKey)
            NoticeBar(
              icon: entry.keysReset ? RcIcons.key : RcIcons.clock,
              text: entry.keysReset
                  ? l10n.accountsKeysResetNotice(
                      entry.session.baseUrl.authority,
                    )
                  : l10n.accountsExpiredNotice(
                      entry.session.baseUrl.authority,
                    ),
              action: (
                l10n.accountsSignInAgain,
                () => context.read<SessionCubit>().activate(entry.key),
              ),
            ),
        if (state.failure == SessionFailure.storage)
          NoticeBar(icon: RcIcons.circleExclamation, text: l10n.errorStorage),
        if (state.failure == SessionFailure.accountOpen)
          NoticeBar(
            icon: RcIcons.circleExclamation,
            text: l10n.errorSessionOpen,
          ),
        if (!state.persistent)
          NoticeBar(icon: RcIcons.warning, text: l10n.sessionNotPersistent),
      ],
    );
  }
}
