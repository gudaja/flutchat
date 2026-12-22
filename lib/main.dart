import 'package:material_ui/material_ui.dart';

void main() => runApp(const FlutchatApp());

/// Punkt startowy; ekrany dochodzą w zadaniu f1-aplikacja.
class FlutchatApp extends StatelessWidget {
  const FlutchatApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    title: 'flutchat',
    home: Scaffold(body: Center(child: Text('flutchat'))),
  );
}
