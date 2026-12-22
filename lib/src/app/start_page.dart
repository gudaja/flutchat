import 'package:flutchat/src/app/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// Ekran na czas odczytu zapamiętanej sesji.
class StartPage extends StatelessWidget {
  const StartPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Semantics(
        label: context.l10n.loading,
        child: const CircularProgressIndicator(),
      ),
    ),
  );
}
