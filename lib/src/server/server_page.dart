import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/login/entry_layout.dart';
import 'package:flutchat/src/server/server_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Wybór serwera. Po udanym sprawdzeniu przekierowanie prowadzi do logowania.
class ServerPage extends StatefulWidget {
  const ServerPage({super.key});

  @override
  State<ServerPage> createState() => _ServerPageState();
}

class _ServerPageState extends State<ServerPage> {
  late final _address = TextEditingController(
    text: context.read<ServerCubit>().state.address,
  );

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _submit() => context.read<ServerCubit>().check(_address.text);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = RcMetrics.of(context);
    final state = context.watch<ServerCubit>().state;
    final checking = state.status == ServerStatus.checking;
    final failure = state.failure;
    final gap = SizedBox(height: m.spacing(16));
    return EntryLayout(
      card: RcCard(
        title: Text(l10n.serverTitle),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RcTextField(
              controller: _address,
              label: l10n.serverAddressLabel,
              placeholder: l10n.serverAddressHint,
              isRequired: true,
              autofocus: true,
              enabled: !checking,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.url],
              onSubmitted: (_) => _submit(),
            ),
            // Ostrzeżenie widać już przy wpisywaniu, zanim adres trafi do serwera.
            ListenableBuilder(
              listenable: _address,
              builder: (context, _) => _isInsecure(_address.text)
                  ? Padding(
                      padding: EdgeInsets.only(top: m.spacing(16)),
                      child: EntryNotice(
                        l10n.serverInsecure,
                        kind: EntryNoticeKind.warning,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            if (failure != null) ...[
              gap,
              EntryNotice(
                failureMessage(l10n, failure),
                kind: EntryNoticeKind.error,
              ),
            ],
          ],
        ),
        footer: EntryButtons(
          children: [
            RcButton(
              onPressed: checking ? null : _submit,
              child: Text(checking ? l10n.serverChecking : l10n.serverConnect),
            ),
          ],
        ),
      ),
    );
  }

  static bool _isInsecure(String address) =>
      address.trim().toLowerCase().startsWith('http://');
}
