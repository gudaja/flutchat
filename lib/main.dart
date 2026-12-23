import 'package:flutchat/src/app/app.dart';
import 'package:flutchat/src/app/licenses.dart';
import 'package:flutchat/src/room/content/media_player.dart';
import 'package:flutchat/src/session/open_account.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_rest/rc_rest.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAssetLicenses();
  initMediaPlayback();
  // Ustawienia przed pierwszą klatką, żeby nie mignął zły motyw ani język.
  final prefs = await SharedPreferences.getInstance();
  final serverApi = DioServerApi();
  runApp(
    FlutchatApp(
      dependencies: AppDependencies(
        serverApi: serverApi,
        sessionStore: SecureSessionStore(),
        settingsStore: SettingsStore(prefs),
        accountFactory: (session, {required onTokenRejected}) => openAccount(
          session,
          serverApi: serverApi,
          onTokenRejected: onTokenRejected,
        ),
      ),
    ),
  );
}
