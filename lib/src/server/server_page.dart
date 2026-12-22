import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/widgets.dart';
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
    final state = context.watch<ServerCubit>().state;
    final checking = state.status == ServerStatus.checking;
    final failure = state.failure;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.serverTitle)),
      body: Column(
        children: [
          const SessionNotices(),
          Expanded(
            child: FormColumn(
              children: [
                TextField(
                  controller: _address,
                  autofocus: true,
                  enabled: !checking,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.url],
                  decoration: InputDecoration(
                    labelText: l10n.serverAddressLabel,
                    hintText: l10n.serverAddressHint,
                    border: const OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                SizedBox(height: RcMetrics.of(context).spacing(16)),
                if (failure != null) ...[
                  ErrorText(failureMessage(l10n, failure)),
                  SizedBox(height: RcMetrics.of(context).spacing(16)),
                ],
                FilledButton(
                  onPressed: checking ? null : _submit,
                  child: Text(
                    checking ? l10n.serverChecking : l10n.serverConnect,
                  ),
                ),
                if (checking) ...[
                  SizedBox(height: RcMetrics.of(context).spacing(16)),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
