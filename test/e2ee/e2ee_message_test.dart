import 'package:flutchat/l10n/generated/app_localizations_pl.g.dart';
import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/e2ee/e2ee_cubit.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutchat/src/room/composer/uploads.dart';
import 'package:flutchat/src/room/room_cubit.dart';
import 'package:flutchat/src/room/text/room_texts.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/focus_helpers.dart';
import '../room/fakes.dart';
import '../room/room_page_harness.dart';
import 'e2ee_fakes.dart';

const _e2eOn = ServerSettings({'E2E_Enable': true});

Message _e2e(
  String id,
  E2eMessageState state, {
  Duration after = Duration.zero,
}) => message(
  id,
  text: state.undecryptable ? '' : 'Odszyfrowana $id',
  systemType: 'e2e',
  after: after,
).copyWith(e2e: state);

Message _blocked(
  String id,
  E2eSendBlockReason reason, {
  required DeliveryStatus delivery,
  required Duration after,
}) => message(
  id,
  author: me,
  text: 'Niewysłana $id',
  after: after,
  delivery: delivery,
).copyWith(sendBlock: reason, e2e: E2eMessageState.encrypted);

RoomPageDeps _deps(List<Message> messages) => RoomPageDeps(
  rooms: [roomEntry(type: RoomType.privateGroup, encrypted: true)],
  messages: messages,
  settings: _e2eOn,
)..e2ee = FakeE2eeCubit(const E2eeStatus(state: E2eState.ready));

Future<void> _pump(WidgetTester tester, RoomPageDeps deps) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(1000, 900);
  addTearDown(tester.view.reset);
  await deps.start();
  await tester.pumpWidget(roomApp(deps));
  await tester.pumpAndSettle();
}

Finder _tile(String text) =>
    find.ancestor(of: find.text(text), matching: find.byType(RcMessageTile));

Future<void> _openMenu(WidgetTester tester, String text) async {
  final gesture = await tester.startGesture(
    tester.getCenter(_tile(text)),
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await gesture.up();
  await tester.pumpAndSettle();
}

Finder _inTile(String text, Finder matching) =>
    find.descendant(of: _tile(text), matching: matching);

void main() {
  setUpAll(() => registerFallbackValue(Uri()));
  final l10n = AppLocalizationsPl();

  group('treść wiadomości szyfrowanej', () {
    testWidgets('każdy stan odszyfrowania ma swój opis zamiast szyfrogramu', (
      tester,
    ) async {
      await _pump(
        tester,
        _deps([
          _e2e(
            'ok',
            E2eMessageState.encrypted,
            after: const Duration(minutes: 6),
          ),
          _e2e(
            'w',
            E2eMessageState.waitingForKey,
            after: const Duration(minutes: 5),
          ),
          _e2e(
            'n',
            E2eMessageState.notReady,
            after: const Duration(minutes: 4),
          ),
          _e2e(
            'u',
            E2eMessageState.unknownKey,
            after: const Duration(minutes: 3),
          ),
          _e2e(
            'c',
            E2eMessageState.corrupted,
            after: const Duration(minutes: 2),
          ),
          _e2e(
            'x',
            E2eMessageState.unsupported,
            after: const Duration(minutes: 1),
          ),
          message('raw', text: '', systemType: 'e2e'),
        ]),
      );
      for (final text in [
        'Odszyfrowana ok',
        'Czekam na klucz szyfrowania…',
        'Szyfrowanie end-to-end nie jest gotowe',
        'Wiadomość zaszyfrowana kluczem, którego nie masz',
        'Nie udało się odszyfrować wiadomości',
        'Nieobsługiwany sposób szyfrowania',
        l10n.sysEncrypted,
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    testWidgets('odszyfrowana ma klucz z podpowiedzią, nieczytelne nie', (
      tester,
    ) async {
      await _pump(
        tester,
        _deps([
          _e2e(
            'ok',
            E2eMessageState.encrypted,
            after: const Duration(minutes: 1),
          ),
          _e2e('c', E2eMessageState.corrupted),
          message('zwykla', text: 'Zwykła', after: const Duration(minutes: 2)),
        ]),
      );
      expect(
        tester.widget<RcMessageTile>(_tile('Odszyfrowana ok')).encryptedLabel,
        'Zaszyfrowana end-to-end',
      );
      expect(find.byTooltip('Zaszyfrowana end-to-end'), findsOneWidget);
      expect(
        tester.widget<RcMessageTile>(_tile('Zwykła')).encryptedLabel,
        isNull,
      );
      expect(
        tester
            .widget<RcMessageTile>(
              _tile('Nie udało się odszyfrować wiadomości'),
            )
            .semanticLabel,
        contains('Nie udało się odszyfrować wiadomości'),
      );
    });

    testWidgets('nieczytelnej nie da się cytować, przekazać ani edytować', (
      tester,
    ) async {
      final own = message(
        'moja',
        author: me,
        text: '',
        systemType: 'e2e',
      ).copyWith(e2e: E2eMessageState.unknownKey);
      final readable = message(
        'czytelna',
        author: me,
        text: 'Czytelna',
        systemType: 'e2e',
        after: const Duration(minutes: 1),
      ).copyWith(e2e: E2eMessageState.encrypted);
      await _pump(tester, _deps([readable, own]));

      await _openMenu(tester, 'Czytelna');
      expect(find.text('Cytuj'), findsOneWidget);
      expect(find.text('Edytuj'), findsOneWidget);
      expect(find.text('Przekaż'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await _openMenu(
        tester,
        'Wiadomość zaszyfrowana kluczem, którego nie masz',
      );
      expect(find.text('Edytuj'), findsNothing);
      expect(find.text('Przekaż'), findsNothing);
      expect(find.text('Kopiuj tekst'), findsNothing);
      expect(find.text('Cytuj'), findsNothing);
    });
  });

  group('wysyłka zatrzymana przez szyfrowanie', () {
    testWidgets('pokój przestał szyfrować: powód, ponów, odrzuć, wyślij jawnie '
        'dopiero po zgodzie', (tester) async {
      final deps = _deps([
        _blocked(
          'b',
          E2eSendBlockReason.encryptionDisabled,
          delivery: DeliveryStatus.failed,
          after: Duration.zero,
        ),
      ]);
      await _pump(tester, deps);
      expect(
        find.text('Pokój nie jest już szyfrowany, więc wiadomość nie poszła'),
        findsOneWidget,
      );
      expect(find.text('Nie wysłano'), findsNothing);
      expect(_inTile('Niewysłana b', find.text('Ponów')), findsOneWidget);
      expect(_inTile('Niewysłana b', find.text('Odrzuć')), findsOneWidget);

      await tester.tap(find.text('Wyślij bez szyfrowania'));
      await tester.pumpAndSettle();
      expect(find.text('Wysłać bez szyfrowania?'), findsOneWidget);
      expect(focusedButtonText(), 'Anuluj');
      await tester.tap(find.widgetWithText(RcButton, 'Anuluj'));
      await tester.pumpAndSettle();
      final cubit = deps.e2ee! as FakeE2eeCubit;
      expect(cubit.calls, isNot(contains('allow:r1')));

      await tester.tap(find.text('Wyślij bez szyfrowania'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(RcModal),
          matching: find.widgetWithText(RcButton, 'Wyślij bez szyfrowania'),
        ),
      );
      await tester.pumpAndSettle();
      expect(cubit.calls, contains('allow:r1'));

      await tester.tap(_inTile('Niewysłana b', find.text('Ponów')));
      await tester.pumpAndSettle();
      expect(deps.data.messages.calls, contains('retry b'));
    });

    testWidgets('czeka na szyfrowanie: powód i tylko „Odrzuć”', (tester) async {
      final deps = _deps([
        _blocked(
          'w',
          E2eSendBlockReason.notReady,
          delivery: DeliveryStatus.waiting,
          after: Duration.zero,
        ),
      ]);
      await _pump(tester, deps);
      expect(find.text('Wyślę, gdy szyfrowanie będzie gotowe'), findsOneWidget);
      expect(find.text('Czeka na sieć'), findsNothing);
      expect(find.text('Wyślij bez szyfrowania'), findsNothing);
      expect(_inTile('Niewysłana w', find.text('Ponów')), findsNothing);
      await tester.tap(_inTile('Niewysłana w', find.text('Odrzuć')));
      await tester.pumpAndSettle();
      expect(deps.data.messages.calls, contains('discard w'));
    });

    testWidgets(
      'serwer nie pozwala na pliki: bez ponowienia i jawnej wysyłki',
      (tester) async {
        await _pump(
          tester,
          _deps([
            _blocked(
              'f',
              E2eSendBlockReason.filesDisabled,
              delivery: DeliveryStatus.failed,
              after: Duration.zero,
            ),
          ]),
        );
        expect(
          find.text(
            'Serwer nie pozwala wysyłać plików w pokojach szyfrowanych',
          ),
          findsOneWidget,
        );
        expect(_inTile('Niewysłana f', find.text('Ponów')), findsNothing);
        expect(find.text('Wyślij bez szyfrowania'), findsNothing);
        expect(_inTile('Niewysłana f', find.text('Odrzuć')), findsOneWidget);
      },
    );

    testWidgets('zwykły błąd wysyłki bez zmian', (tester) async {
      await _pump(
        tester,
        _deps([
          message(
            'e',
            author: me,
            text: 'Błąd',
            delivery: DeliveryStatus.failed,
          ),
        ]),
      );
      expect(find.text('Nie wysłano'), findsOneWidget);
      expect(find.text('Odrzuć'), findsNothing);
    });

    testWidgets('tekst 200% na 320 px bez przepełnień', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final deps = _deps([
        _blocked(
          'b',
          E2eSendBlockReason.encryptionDisabled,
          delivery: DeliveryStatus.failed,
          after: const Duration(minutes: 1),
        ),
        _e2e('c', E2eMessageState.unknownKey),
      ]);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 900);
      addTearDown(tester.view.reset);
      await deps.start();
      await tester.pumpWidget(roomApp(deps));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Wyślij bez szyfrowania'), findsOneWidget);
    });
  });

  group('komunikaty', () {
    test('edycja zatrzymana przez szyfrowanie: powód w jednym zdaniu', () {
      expect(
        roomActionFailureText(
          l10n,
          const RoomActionFailure(
            MessageAction.edit,
            'm',
            Failure(FailureKind.server, code: 'e2e-send-blocked'),
            e2eBlock: E2eSendBlockReason.waitingForKey,
          ),
        ),
        'Nie można edytować tej wiadomości. Brak klucza szyfrowania pokoju.',
      );
    });

    test('plik do pokoju bez kluczy: „szyfrowanie nie jest gotowe”', () {
      const task = UploadTask(
        id: 'u',
        rid: 'r1',
        fileName: 'a.png',
        size: 1,
        mimeType: 'image/png',
        phase: UploadPhase.failed,
        error: RcE2eBlockedException(E2eSendBlockReason.notReady),
      );
      expect(
        uploadStatusText(l10n, task, maxFileSize: 0),
        'Nie udało się wysłać pliku. Szyfrowanie end-to-end nie jest gotowe.',
      );
    });
  });
}
