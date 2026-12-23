import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../../../../test/architektura/kierunek.dart';

void main() {
  final pairs = <String, (IconData, IconData)>{
    'arrowBack': (
      RcIcons.arrowBack,
      RcDirectionalIcons.arrowBack,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'arrowForward': (
      RcIcons.arrowForward,
      RcDirectionalIcons.arrowForward,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'arrowLeft': (
      RcIcons.arrowLeft,
      RcDirectionalIcons.arrowLeft,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'arrowRight': (
      RcIcons.arrowRight,
      RcDirectionalIcons.arrowRight,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'arrowBackUp': (
      RcIcons.arrowBackUp,
      RcDirectionalIcons.arrowBackUp,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'arrowReturn': (
      RcIcons.arrowReturn,
      RcDirectionalIcons.arrowReturn,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'arrowJump': (
      RcIcons.arrowJump,
      RcDirectionalIcons.arrowJump,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'back': (
      RcIcons.back,
      RcDirectionalIcons.back,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'balloonArrowLeft': (
      RcIcons.balloonArrowLeft,
      RcDirectionalIcons.balloonArrowLeft,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'burgerArrowLeft': (
      RcIcons.burgerArrowLeft,
      RcDirectionalIcons.burgerArrowLeft,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'chevronLeft': (
      RcIcons.chevronLeft,
      RcDirectionalIcons.chevronLeft,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'chevronLeftBig': (
      RcIcons.chevronLeftBig,
      RcDirectionalIcons.chevronLeftBig,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'chevronRight': (
      RcIcons.chevronRight,
      RcDirectionalIcons.chevronRight,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'chevronRightBig': (
      RcIcons.chevronRightBig,
      RcDirectionalIcons.chevronRightBig,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'exit': (
      RcIcons.exit,
      RcDirectionalIcons.exit,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'jumpToMessage': (
      RcIcons.jumpToMessage,
      RcDirectionalIcons.jumpToMessage,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'login': (
      RcIcons.login,
      RcDirectionalIcons.login,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'reply': (
      RcIcons.reply,
      RcDirectionalIcons.reply,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'replyDirectly': (
      RcIcons.replyDirectly,
      RcDirectionalIcons.replyDirectly,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'send': (
      RcIcons.send,
      RcDirectionalIcons.send,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'sendActive': (
      RcIcons.sendActive,
      RcDirectionalIcons.sendActive,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'sendFilled': (
      RcIcons.sendFilled,
      RcDirectionalIcons.sendFilled,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'teamArrowRight': (
      RcIcons.teamArrowRight,
      RcDirectionalIcons.teamArrowRight,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'undo': (
      RcIcons.undo,
      RcDirectionalIcons.undo,
    ), // rc-kierunek-ok: porównanie z RcIcons
    'userArrowRight': (
      RcIcons.userArrowRight,
      RcDirectionalIcons.userArrowRight,
    ), // rc-kierunek-ok: porównanie z RcIcons
  };

  test('każda ikona z listy bramki ma odbitą wersję z tym samym znakiem', () {
    expect(pairs.keys.toSet(), directionalIconNames);
    for (final MapEntry(key: name, value: (plain, mirrored)) in pairs.entries) {
      expect(mirrored.codePoint, plain.codePoint, reason: name);
      expect(mirrored.fontFamily, plain.fontFamily, reason: name);
      expect(mirrored.fontPackage, plain.fontPackage, reason: name);
      expect(mirrored.matchTextDirection, isTrue, reason: name);
      expect(plain.matchTextDirection, isFalse, reason: name);
    }
  });

  testWidgets('Icon odbija ikonę kierunkową tylko w RTL', (tester) async {
    Future<bool> mirrored(IconData icon, TextDirection direction) async {
      await tester.pumpWidget(
        Directionality(textDirection: direction, child: Icon(icon)),
      );
      return find
          .descendant(of: find.byType(Icon), matching: find.byType(Transform))
          .evaluate()
          .isNotEmpty;
    }

    expect(await mirrored(RcDirectionalIcons.send, TextDirection.rtl), isTrue);
    expect(await mirrored(RcDirectionalIcons.send, TextDirection.ltr), isFalse);
    expect(await mirrored(RcIcons.play, TextDirection.rtl), isFalse);
    expect(await mirrored(RcIcons.clock, TextDirection.rtl), isFalse);
  });
}
