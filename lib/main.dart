import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/unwired.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Ustawienia przed pierwszą klatką, żeby nie mignął zły motyw ani język.
  final prefs = await SharedPreferences.getInstance();
  runApp(
    FlutchatApp(
      dependencies: AppDependencies(
        serverApi: const UnwiredServerApi(),
        sessionStore: SecureSessionStore(),
        settingsStore: SettingsStore(prefs),
        accountFactory: unwiredAccountFactory,
      ),
    ),
  );
}
