import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/session/database_encryption.dart';
import 'package:flutchat/src/session/session_cubit.dart';
import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Szyfrowanie baz dla widżetów pod spodem (sekcja w preferencjach).
class DatabaseEncryptionScope extends InheritedNotifier<DatabaseEncryption> {
  const DatabaseEncryptionScope({
    required DatabaseEncryption encryption,
    required super.child,
    super.key,
  }) : super(notifier: encryption);

  /// Null bez szyfrowania w drzewie (testy, przeglądarka bez niego).
  static DatabaseEncryption? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DatabaseEncryptionScope>()
      ?.notifier;
}

/// Nazwa konta w opisach: użytkownik i serwer.
String databaseAccountLabel(Session session) =>
    '${session.me.username} (${session.baseUrl.host})';

/// Nad aplikacją: gdy bazy któregoś konta nie da się otworzyć z braku klucza (F-09), ekran
/// z wyjaśnieniem i decyzją. Chwilowy brak: „Spróbuj ponownie”. Utrata: „Zacznij od nowa”
/// dopiero po potwierdzeniu. „Nie teraz” zostawia konto zamknięte (inne działają), a sesja
/// zostaje, więc kolejne uruchomienie spróbuje znowu. Nic nie znika samo.
///
/// Daje też [DatabaseEncryptionScope] widżetom pod spodem.
class DatabaseProblemGate extends StatelessWidget {
  const DatabaseProblemGate({
    required this.encryption,
    required this.child,
    super.key,
  });

  final DatabaseEncryption encryption;
  final Widget child;

  @override
  Widget build(BuildContext context) => DatabaseEncryptionScope(
    encryption: encryption,
    child: ListenableBuilder(
      listenable: encryption,
      builder: (context, child) {
        final problem = encryption.pendingProblems.firstOrNull;
        return Stack(
          fit: StackFit.expand,
          children: [
            ExcludeFocus(
              excluding: problem != null,
              child: ExcludeSemantics(excluding: problem != null, child: child),
            ),
            if (problem != null)
              _ProblemPage(
                key: ValueKey(problem.session.accountKey),
                encryption: encryption,
                problem: problem,
              ),
          ],
        );
      },
      child: child,
    ),
  );
}

class _ProblemPage extends StatefulWidget {
  const _ProblemPage({
    required this.encryption,
    required this.problem,
    super.key,
  });

  final DatabaseEncryption encryption;
  final DatabaseKeyProblem problem;

  @override
  State<_ProblemPage> createState() => _ProblemPageState();
}

class _ProblemPageState extends State<_ProblemPage> {
  bool _confirming = false;
  bool _busy = false;
  bool _stillFailing = false;

  Session get _session => widget.problem.session;

  Future<void> _open({required bool startOver}) async {
    if (_busy) return;
    final sessions = context.read<SessionCubit>();
    setState(() => _busy = true);
    final key = _session.accountKey;
    if (startOver) {
      await widget.encryption.discard(key);
    } else {
      await widget.encryption.refreshKeys();
    }
    // Otwarcie od nowa tą samą drogą co logowanie: konto wraca na listę albo problem wraca.
    final opened = await sessions.signIn(_session);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _confirming = false;
      _stillFailing = !opened;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final account = databaseAccountLabel(_session);
    final lost = widget.problem.kind == DatabaseKeyProblemKind.lost;
    final body = t.p2.copyWith(color: c.fontDefault);
    final buttons = <Widget>[
      if (_confirming) ...[
        RcButton(
          variant: RcButtonVariant.danger,
          size: RcButtonSize.medium,
          onPressed: _busy ? null : () => _open(startOver: true),
          child: Text(l10n.dbKeyStartOverAction),
        ),
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: _busy ? null : () => setState(() => _confirming = false),
          child: Text(l10n.dbKeyCancel),
        ),
      ] else ...[
        RcButton(
          size: RcButtonSize.medium,
          onPressed: _busy ? null : () => _open(startOver: false),
          child: Text(l10n.dbKeyRetry),
        ),
        if (lost)
          RcButton(
            variant: RcButtonVariant.danger,
            size: RcButtonSize.medium,
            onPressed: _busy ? null : () => setState(() => _confirming = true),
            child: Text(l10n.dbKeyStartOver),
          ),
        RcButton(
          variant: RcButtonVariant.secondary,
          size: RcButtonSize.medium,
          onPressed: _busy
              ? null
              : () => widget.encryption.dismiss(_session.accountKey),
          child: Text(l10n.dbKeyLater),
        ),
      ],
    ];
    return Material(
      color: c.surfaceLight,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(m.spacing(24)),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: m.spacing(480)),
              child: FocusTraversalGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  spacing: m.spacing(16),
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        lost ? RcIcons.circleExclamation : RcIcons.key,
                        size: m.spacing(48),
                        color: lost ? c.fontDanger : c.fontHint,
                      ),
                    ),
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        lost ? l10n.dbKeyLostTitle : l10n.dbKeyUnavailableTitle,
                        textAlign: TextAlign.center,
                        style: t.h2.copyWith(color: c.fontTitlesLabels),
                      ),
                    ),
                    Text(
                      lost
                          ? l10n.dbKeyLostBody(account)
                          : l10n.dbKeyUnavailableBody(account),
                      style: body,
                    ),
                    if (_confirming)
                      Text(
                        l10n.dbKeyStartOverConfirm(account),
                        style: t.p2b.copyWith(color: c.fontDanger),
                      ),
                    if (_stillFailing && !_confirming)
                      Semantics(
                        container: true,
                        liveRegion: true,
                        child: Text(
                          l10n.dbKeyStillFailing,
                          style: body.copyWith(color: c.fontDanger),
                        ),
                      ),
                    Wrap(
                      spacing: m.spacing(8),
                      runSpacing: m.spacing(8),
                      alignment: WrapAlignment.center,
                      children: buttons,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
