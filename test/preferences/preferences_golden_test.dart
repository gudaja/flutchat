@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutchat/src/app/account_services.dart';
import 'package:flutchat/src/notifications/notification_banners.dart';
import 'package:flutchat/src/notifications/notification_models.dart';
import 'package:flutchat/src/preferences/memory_preferences.dart';
import 'package:flutchat/src/preferences/preferences_page.dart';
import 'package:flutchat/src/preferences/status_cubit.dart';
import 'package:flutchat/src/preferences/status_dialog.dart';
import 'package:flutchat/src/storage/settings_store.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/golden_frames.dart';
import 'preferences_harness.dart';
import 'status_harness.dart';

/// Okno „Własny status” otwarte w nawigatorze ekranu.
class _StatusOpened extends StatefulWidget {
  const _StatusOpened(this.cubit);

  final StatusCubit cubit;

  @override
  State<_StatusOpened> createState() => _StatusOpenedState();
}

class _StatusOpenedState extends State<_StatusOpened> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => showRcModal<void>(
        context: context,
        useRootNavigator: false,
        builder: (_) => BlocProvider.value(
          value: widget.cubit,
          child: const StatusDialog(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: RcColors.of(context).surfaceRoom);
}

void main() {
  setUpAll(loadGoldenFonts);

  for (final (:id, :direction) in goldenVariants) {
    for (final profile in RcInputProfile.values) {
      testWidgets(
        'preferencje, status i baner: $id, ${profile.name}${rtlSuffix(direction)}',
        (tester) async {
          final deps = PreferencesDeps();
          await deps.start();
          await deps.settings.setThemeMode(AppThemeMode.dark);
          final status = StatusCubit(
            preferences: MemoryPreferences(
              const Me(
                id: 'u1',
                username: 'anna',
                status: UserPresence.busy,
                statusText: 'Na spotkaniu',
              ),
            ),
            api: FakeStatusApi(),
          );
          addTearDown(() => unawaited(status.close()));
          final banners = StreamController<InAppBanner>.broadcast(sync: true);
          addTearDown(banners.close);

          await expectGoldenFrames(
            tester,
            theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
            screens: [
              MultiBlocProvider(
                providers: [
                  BlocProvider.value(value: deps.session),
                  BlocProvider.value(value: deps.settings),
                ],
                child: AccountServicesScope(
                  appearance: deps.appearance,
                  notifications: deps.notifications,
                  center: null,
                  child: const PreferencesPage(),
                ),
              ),
              _StatusOpened(status),
              NotificationBanners(
                banners: banners.stream,
                onOpen: (_) {},
                closeLabel: 'Zamknij',
                child: Builder(
                  builder: (context) => ColoredBox(
                    color: RcColors.of(context).surfaceRoom,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ],
            file: goldenPath('preferencje', id, profile, direction: direction),
            direction: direction,
            prepare: () async {
              banners.add(
                const InAppBanner(
                  target: NotificationTarget(accountKey: 'konto', rid: 'r1'),
                  title: 'Anna Kowalska w #general',
                  body: 'Spotkanie przeniesione na 15:00, sala na drugim piętrze.',
                  senderUsername: 'anna',
                ),
              );
              await tester.pumpAndSettle();
            },
          );
        },
      );
    }
  }
}
