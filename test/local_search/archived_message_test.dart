import 'package:flutchat/src/room/composer_cubit.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../room/fakes.dart';
import '../room/room_page_harness.dart';

const _archivedLabel =
    'Tylko na tym urządzeniu: serwer usunął ją po terminie przechowywania';

void main() {
  late RoomPageDeps deps;

  // Własna wiadomość z reakcją, której serwer już nie ma.
  final archived = message(
    'old',
    author: me,
    text: 'Stary plan\ndrugi wiersz',
    after: const Duration(days: -1),
    reactions: {
      ':+1:': const Reaction(usernames: ['bob']),
    },
  ).copyWith(archivedAt: t0);

  setUp(
    () => deps =
        RoomPageDeps(
            rooms: [
              roomEntry(roles: ['owner']),
            ],
            messages: [
              message('m1', text: 'Odpowiedź boba'),
              archived,
            ],
          )
          ..permissions = {
            'pin-message': {'owner'},
            'delete-own-message': {'owner'},
          },
  );

  Future<void> pump(WidgetTester tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1000, 700);
    addTearDown(tester.view.reset);
    await deps.start();
    await tester.pumpWidget(roomApp(deps));
    await tester.pumpAndSettle();
  }

  Finder tile() => find.ancestor(
    of: find.text('Stary plan', findRichText: true),
    matching: find.byType(RcMessageTile),
  );

  ComposerCubit composer(WidgetTester tester) =>
      BlocProvider.of<ComposerCubit>(tester.element(find.byType(RcRoomHeader)));

  Future<void> openMenu(WidgetTester tester) async {
    final gesture = await tester.startGesture(
      tester.getCenter(tile()),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('znak „tylko na tym urządzeniu” z opisem i dla czytnika', (
    tester,
  ) async {
    await pump(tester);
    final mark = find.descendant(
      of: tile(),
      matching: find.byIcon(RcIcons.archive),
    );
    expect(mark, findsOneWidget);
    expect(find.byIcon(RcIcons.archive), findsOneWidget);
    expect(
      find.ancestor(of: mark, matching: find.byTooltip(_archivedLabel)),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('Stary plan.*$_archivedLabel')),
      findsOneWidget,
    );
  });

  testWidgets('menu: tylko cytat jako tekst i kopiowanie', (tester) async {
    await pump(tester);
    await openMenu(tester);
    expect(find.text('Cytuj'), findsOneWidget);
    expect(find.text('Kopiuj tekst'), findsOneWidget);
    for (final label in [
      'Edytuj',
      'Kopiuj link',
      'Przypnij',
      'Dodaj gwiazdkę',
      'Usuń',
      'Odpowiedz w wątku',
      'Przekaż',
      'Dodaj reakcję',
    ]) {
      expect(find.text(label), findsNothing, reason: label);
    }

    await tester.tap(find.text('Cytuj'));
    await tester.pumpAndSettle();
    expect(composer(tester).state.quotes, isEmpty);
    expect(composer(tester).state.text, '> Stary plan\n> drugi wiersz\n\n');
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.focusNode.hasFocus, isTrue);
  });

  testWidgets('pasek nad wiadomością bez akcji serwera; reakcji nie da się '
      'zmienić', (tester) async {
    await pump(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: tester.getCenter(tile()));
    await tester.pumpAndSettle();
    final toolbar = find.byType(RcMessageHoverToolbar);
    expect(
      find.descendant(of: toolbar, matching: find.byIcon(RcIcons.quote)),
      findsOneWidget,
    );
    for (final icon in [RcIcons.emojiPlus, RcIcons.thread]) {
      expect(
        find.descendant(of: toolbar, matching: find.byIcon(icon)),
        findsNothing,
      );
    }

    final chip = tester.widget<RcReactionChip>(
      find.descendant(of: tile(), matching: find.byType(RcReactionChip)),
    );
    expect(chip.onPressed, isNull);
    expect(
      find.descendant(of: tile(), matching: find.byType(RcAddReactionChip)),
      findsNothing,
    );
  });

  testWidgets(
    'pokój rozgłoszeniowy: bez „Odpowiedz” pod wiadomością z archiwum',
    (tester) async {
      // „Odpowiedz” cytuje wiadomość linkiem, a serwer już jej nie ma.
      deps = RoomPageDeps(
        rooms: [roomEntry(broadcast: true)],
        messages: [
          message('m1', text: 'Ogłoszenie boba'),
          message(
            'old2',
            text: 'Stare ogłoszenie',
            after: const Duration(days: -1),
          ).copyWith(archivedAt: t0),
        ],
      );
      await pump(tester);
      Finder replyUnder(String text) => find.descendant(
        of: find.ancestor(
          of: find.text(text, findRichText: true),
          matching: find.byType(RcMessageTile),
        ),
        matching: find.widgetWithText(RcButton, 'Odpowiedz'),
      );
      expect(replyUnder('Ogłoszenie boba'), findsOneWidget);
      expect(replyUnder('Stare ogłoszenie'), findsNothing);
    },
  );
}
