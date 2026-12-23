@Tags(['golden'])
library;

import 'package:flutchat/src/server_support/server_support_banner.dart';
import 'package:flutchat/src/server_support/supported_versions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../login/golden_frames.dart';

void main() {
  setUpAll(loadGoldenFonts);

  Widget screen(List<VersionSupport> supports) => Scaffold(
    body: Column(
      children: [
        for (final support in supports)
          ServerSupportNotice(
            support: support,
            domain: 'chat.example.com',
            onDismiss: () {},
            onOpenLink: (_) {},
          ),
      ],
    ),
  );

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('baner wersji serwera: $id, ${profile.name}', (tester) async {
        await expectGoldenFrames(
          tester,
          theme: RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens: [
            screen(const [
              VersionSupport(
                status: VersionSupportStatus.ending,
                remainingDays: 12,
              ),
              VersionSupport(
                status: VersionSupportStatus.ending,
                remainingDays: 15,
                serverVersion: '7.4.1',
                message: SupportMessage(
                  remainingDays: 15,
                  title: 'title',
                  subtitle: 'subtitle',
                  description: '',
                  link: 'https://docs.example.com/aktualizacja',
                ),
                i18n: {
                  'pl': {
                    'title': 'Zaktualizuj {{instance_domain}}',
                    'subtitle':
                        'Wersja {{instance_version}} przestanie być wspierana '
                        'za {{remaining_days}} dni.',
                  },
                },
              ),
              VersionSupport(status: VersionSupportStatus.unsupported),
            ]),
          ],
          file: 'goldens/baner-wersji/${id}_${profile.name}.png',
        );
      });
    }
  }
}
