import 'package:flutchat/src/app/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Ekran na czas odczytu zapamiętanej sesji.
class StartPage extends StatelessWidget {
  const StartPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(child: RcLoadingIndicator(label: context.l10n.loading)),
  );
}
