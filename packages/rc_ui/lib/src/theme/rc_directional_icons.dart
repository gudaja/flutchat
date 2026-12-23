import 'package:flutter/widgets.dart';
import 'package:rc_ui/src/theme/generated/rc_icons.g.dart';

/// Ikony kierunkowe odbijane w układzie od prawej do lewej (I18N-03): strzałki,
/// wstecz i dalej, odpowiedz, wyślij, wejście i wyjście. Te same znaki co
/// w [RcIcons], z `matchTextDirection`, więc `Icon` odbija je w RTL.
///
/// Odtwarzanie, zegar, logo i strzałki pionowe zostają w [RcIcons]: w RTL się
/// nie odbijają. Bramka `test/architektura/kierunek.dart` pilnuje, żeby
/// ikony z tej listy nie były brane wprost z [RcIcons].
abstract final class RcDirectionalIcons {
  /// `arrow-back`
  static const IconData arrowBack = IconData(
    0x2989,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `arrow-forward`
  static const IconData arrowForward = IconData(
    0xe101,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `arrow-left`
  static const IconData arrowLeft = IconData(
    0x300c,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `arrow-right`
  static const IconData arrowRight = IconData(
    0x3010,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `arrow-back-up`
  static const IconData arrowBackUp = IconData(
    0x29da,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `arrow-return`
  static const IconData arrowReturn = IconData(
    0x298d,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `arrow-jump`
  static const IconData arrowJump = IconData(
    0x298b,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `back`
  static const IconData back = IconData(
    0x28,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `balloon-arrow-left`
  static const IconData balloonArrowLeft = IconData(
    0xe0c6,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `burger-arrow-left`
  static const IconData burgerArrowLeft = IconData(
    0xe0c3,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `chevron-left`
  static const IconData chevronLeft = IconData(
    0x7b,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `chevron-left-big`
  static const IconData chevronLeftBig = IconData(
    0x2e59,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `chevron-right`
  static const IconData chevronRight = IconData(
    0xf3a,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `chevron-right-big`
  static const IconData chevronRightBig = IconData(
    0x3008,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `exit`
  static const IconData exit = IconData(
    0xf3c,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `jump-to-message`
  static const IconData jumpToMessage = IconData(
    0xe09e,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `login`
  static const IconData login = IconData(
    0xe0b8,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `reply`
  static const IconData reply = IconData(
    0x2308,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `reply-directly`
  static const IconData replyDirectly = IconData(
    0x230a,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `send`
  static const IconData send = IconData(
    0x2329,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `send-active`
  static const IconData sendActive = IconData(
    0x2768,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `send-filled`
  static const IconData sendFilled = IconData(
    0xe0a2,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `team-arrow-right`
  static const IconData teamArrowRight = IconData(
    0xe0d1,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `undo`
  static const IconData undo = IconData(
    0x2770,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );

  /// `user-arrow-right`
  static const IconData userArrowRight = IconData(
    0x2997,
    fontFamily: 'RocketChatIcons',
    fontPackage: 'rc_ui',
    matchTextDirection: true,
  );
}
