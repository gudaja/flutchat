import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutchat/src/settings/media_auto_download_scope.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('rodzaj sieci z connectivity_plus', () {
    expect(mediaNetworkOf([ConnectivityResult.wifi]), MediaNetwork.unmetered);
    expect(
      mediaNetworkOf([ConnectivityResult.ethernet]),
      MediaNetwork.unmetered,
    );
    expect(mediaNetworkOf([ConnectivityResult.mobile]), MediaNetwork.metered);
    expect(
      mediaNetworkOf([ConnectivityResult.vpn, ConnectivityResult.mobile]),
      MediaNetwork.metered,
    );
    expect(
      mediaNetworkOf([ConnectivityResult.mobile, ConnectivityResult.wifi]),
      MediaNetwork.unmetered,
      reason: 'Wi‑Fi wygrywa',
    );
    // Bez informacji jak Wi‑Fi.
    expect(mediaNetworkOf([ConnectivityResult.vpn]), MediaNetwork.unmetered);
    expect(mediaNetworkOf([ConnectivityResult.none]), MediaNetwork.unmetered);
    expect(mediaNetworkOf(const []), MediaNetwork.unmetered);
  });

  testWidgets('zakres bierze ustawienie z SettingsCubit i odświeża decyzję', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsCubit(
      SettingsStore(await SharedPreferences.getInstance()),
    );
    addTearDown(() => unawaited(settings.close()));
    final network = StreamController<MediaNetwork>();
    addTearDown(network.close);
    final decisions = <bool>[];
    await tester.pumpWidget(
      BlocProvider.value(
        value: settings,
        child: MediaAutoDownloadScope(
          network: network.stream,
          child: Builder(
            builder: (context) {
              decisions.add(
                MediaAutoDownloadScope.allows(
                  context,
                  kind: MediaKind.image,
                  preferences: UserPreferences.empty,
                ),
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    network.add(MediaNetwork.metered);
    await tester.pumpAndSettle();
    expect(decisions.last, isTrue, reason: 'domyślnie zawsze');

    await settings.setMediaAutoDownload(
      const MediaAutoDownloadSettings(mode: MediaAutoDownloadMode.unmetered),
    );
    await tester.pumpAndSettle();
    expect(decisions.last, isFalse);

    network.add(MediaNetwork.unmetered);
    await tester.pumpAndSettle();
    expect(decisions.last, isTrue);
  });
}
