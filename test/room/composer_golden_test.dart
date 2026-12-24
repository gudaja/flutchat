@Tags(['golden'])
library;

import 'dart:async';

import 'package:flutchat/src/media/device_camera.dart';
import 'package:flutchat/src/room/composer/uploads.dart';
import 'package:flutchat/src/room/composer_bar.dart';
import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';
import '../helpers/media_fakes.dart';
import '../login/entry_harness.dart';
import '../login/golden_frames.dart';
import 'composer_harness.dart';
import 'fakes.dart';

/// Pokój z polem pisania na dole; każdy ekran ma własne konto i cubity.
final class _Screen {
  _Screen() {
    final data = RoomTestAccount()
      ..rooms.current = [roomEntry()]
      ..messages.timeline = [
        message(
          'm1',
          text: 'Wyniki są w raporcie, zerknijcie przed spotkaniem.',
        ),
      ]
      ..setSettings(const ServerSettings({'FileUpload_MaxFileSize': 4000}));
    final realtime = FakeRoomRealtime();
    deps = ComposerDeps(data: data, realtime: realtime)
      ..spotlight = (_) => (users: const [ewa], rooms: const <Room>[]);
    room = RoomCubit(
      account: data,
      realtime: realtime,
      session: testSession(),
      rid: 'r1',
      clock: FakeClock(),
    );
    composer = ComposerCubit(
      room: room,
      account: data,
      realtime: realtime,
      drafts: deps.account.drafts,
    );
    addTearDown(() {
      unawaited(composer.close());
      unawaited(room.close());
    });
  }

  late final ComposerDeps deps;
  late final RoomCubit room;
  late final ComposerCubit composer;

  Widget get widget => Builder(
    builder: (context) => Material(
      color: RcColors.of(context).surfaceRoom,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: room),
            BlocProvider.value(value: composer),
          ],
          child: ComposerBar(
            account: deps.account,
            mediaPicker: deps.picker,
            camera: const NoDeviceCamera(),
          ),
        ),
      ),
    ),
  );
}

const _framesKey = ValueKey('pole');

/// Ekrany obok siebie, każdy jako osobna aplikacja: okna i dymki otwierają się
/// w nawigatorze głównym, więc tak zostają w swoim kadrze.
Future<void> _pumpFrames(
  WidgetTester tester,
  RcThemeBundle theme,
  List<_Screen> screens,
) async {
  // Desktop w najwęższym oknie z okienkiem emoji zamiast arkusza.
  final frame = theme.metrics.isTouch
      ? goldenFrame(theme.metrics.profile)
      : const Size(RcBreakpoints.md, 800);
  setView(tester, Size(frame.width * screens.length, frame.height));
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _framesKey,
      child: Row(
        textDirection: TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final screen in screens)
            SizedBox.fromSize(
              size: frame,
              child: ClipRect(
                child: MediaQuery(
                  data: MediaQueryData(size: frame),
                  child: testApp(screen.widget, theme: theme),
                ),
              ),
            ),
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _within(int frame, Finder finder) =>
    find.descendant(of: find.byType(MaterialApp).at(frame), matching: finder);

/// Przycisk z ikoną; etykiety semantyczne zasłania okno modalne innego kadru.
Finder _button(String label) => find.byWidgetPredicate(
  (widget) => widget is RcIconButton && widget.semanticLabel == label,
);

void main() {
  setUpAll(loadGoldenFonts);

  for (final id in goldenThemeIds) {
    for (final profile in RcInputProfile.values) {
      testWidgets('pole pisania: $id, ${profile.name}', (tester) async {
        // Cytat z paskiem wysyłek; podpowiedzi; wybór emoji; okno plików.
        final screens = [_Screen(), _Screen(), _Screen(), _Screen()];
        final [bar, suggestions, emoji, dialog] = screens;
        bar.deps.picker.picked = [
          memoryFile('raport-kwartalny.pdf', List.filled(1200, 1)),
          memoryFile('plan.png', tinyPng, mimeType: 'image/png'),
        ];
        bar.deps.api.uploadGate = Completer<void>();
        dialog.deps.picker.picked = [
          memoryFile('zrzut-ekranu.png', tinyPng, mimeType: 'image/png'),
          memoryFile('nagranie.mov', List.filled(5000, 1)),
          memoryFile('notatki.txt', List.filled(2300, 1)),
        ];

        await _pumpFrames(
          tester,
          RcThemes.byId(id, metrics: RcMetrics.forProfile(profile))!,
          screens,
        );

        await tester.tap(_within(3, _button('Dołącz pliki')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find
              .descendant(
                of: find.byType(UploadDialog),
                matching: find.byType(TextField),
              )
              .first,
          'Wygląd po zmianach',
        );
        await tester.pumpAndSettle();

        await tester.tap(_within(2, _button('Emoji')));
        await tester.pumpAndSettle();

        // Kolejka ma pasek postępu bez wartości, który się nie zatrzymuje.
        Future<void> settle() async {
          for (var i = 0; i < 5; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }

        bar.composer.addQuote('https://chat.example.com/channel/r1?msg=m1');
        await tester.tap(_within(0, _button('Dołącz pliki')));
        await tester.pumpAndSettle();
        await tester.tap(_within(0, find.text('Wyślij')));
        await settle();
        await tester.tap(
          _within(0, _button('Przerwij wysyłanie raport-kwartalny.pdf')),
        );
        await settle();

        await tester.enterText(_within(1, find.byType(TextField)), 'Dzięki @');
        await settle();

        await expectLater(
          find.byKey(_framesKey),
          matchesGoldenFile('goldens/pole_pisania/${id}_${profile.name}.png'),
        );
      });
    }
  }
}
