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
  const NoticeBar({required this.icon, required this.text, super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: scheme.secondaryContainer,
        child: ListTile(
          leading: Icon(icon, color: scheme.onSecondaryContainer),
          title: Text(text),
          textColor: scheme.onSecondaryContainer,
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
        for (final entry in state.accounts)
          if (entry.status == AccountEntryStatus.rejected &&
              entry.key != state.activeKey)
            NoticeBar(
              icon: RcIcons.clock,
              text: l10n.accountsExpiredNotice(entry.session.baseUrl.authority),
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
