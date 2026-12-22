import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  final desktop = RcMetrics.desktop();
  final touch = RcMetrics.touch();

  test('wymiary desktop z §3 specyfikacji', () {
    expect(desktop.topBarHeight, 45);
    expect(desktop.sidebarWidth, 280);
    expect(
      [
        desktop.roomRowCondensed,
        desktop.roomRowMedium,
        desktop.roomRowExtended,
      ],
      [28, 36, 44],
    );
    expect(desktop.roomHeaderHeight, 44);
    expect(
      desktop.messagePadding,
      const EdgeInsets.symmetric(vertical: 4, horizontal: 24),
    );
    expect(desktop.messageAvatar, 36);
    expect(desktop.dayDividerHeight, 36);
    expect(desktop.reactionHeight, 22);
    expect(desktop.badgeSize, 16);
    expect(desktop.contextPanelWidth, 380);
    expect(desktop.modalWidth, 640);
    expect(
      [
        desktop.buttonHeightLarge,
        desktop.buttonHeightMedium,
        desktop.buttonHeightSmall,
      ],
      [40, 32, 28],
    );
    expect(desktop.minTapTarget, 0);
    expect(desktop.radiusMedium, 4);
    expect(desktop.radiusFull, 9999);
    expect(desktop.profile, RcInputProfile.desktop);
    expect(desktop.isTouch, isFalse);
  });

  test('profil touch: różnice z §1.3', () {
    expect(
      [touch.roomRowCondensed, touch.roomRowMedium, touch.roomRowExtended],
      [52, 64, 76],
    );
    expect(touch.roomAvatarCondensed, 36);
    expect(touch.minTapTarget, 48);
    expect(touch.menuItemHeight, 48);
    expect(touch.composerMinHeight, 48);
    expect(touch.messagePadding.horizontal, 24);
    expect(touch.isTouch, isTrue);
    // Wymiary bez wartości dotykowej są wspólne.
    expect(touch.topBarHeight, desktop.topBarHeight);
    expect(RcMetrics.forProfile(RcInputProfile.touch), touch);
  });

  test('scaled mnoży wymiary, ale nie ramki ani promienie', () {
    final big = desktop.scaled(1.5);
    for (final d in RcDim.values) {
      expect(big[d], d.scales ? d.desktop * 1.5 : d.desktop, reason: d.name);
    }
    expect(big.scale, 1.5);
    expect(big.spacing(4), 6);
    expect(big.scaled(2).roomRowMedium, 108);
    expect(desktop.spacing(4), 4);
  });

  test('copyWith', () {
    expect(desktop.copyWith(), desktop);
    final changed = desktop.copyWith(values: {RcDim.topBarHeight: 50});
    expect(changed.topBarHeight, 50);
    for (final d in RcDim.values.where((d) => d != RcDim.topBarHeight)) {
      expect(changed[d], desktop[d], reason: d.name);
    }
    expect(
      desktop.copyWith(profile: RcInputProfile.touch).profile,
      RcInputProfile.touch,
    );
  });

  test('lerp w tym samym profilu interpoluje każdy wymiar', () {
    final big = desktop.scaled(2);
    expect(desktop.lerp(big, 0), desktop);
    expect(desktop.lerp(big, 1), big);
    expect(desktop.lerp(null, .3), same(desktop));
    final mid = desktop.lerp(big, .5);
    for (final d in RcDim.values) {
      expect(mid[d], (desktop[d] + big[d]) / 2, reason: d.name);
    }
  });

  test('lerp między profilami przełącza w połowie', () {
    expect(desktop.lerp(touch, .49), same(desktop));
    expect(desktop.lerp(touch, .5), same(touch));
  });

  test('== i hashCode', () {
    expect(RcMetrics.desktop(), desktop);
    expect(RcMetrics.desktop().hashCode, desktop.hashCode);
    expect(desktop, isNot(touch));
    expect(desktop, isNot(desktop.scaled(1.1)));
  });

  test('breakpointy fuselage', () {
    expect(
      [RcBreakpoints.sm, RcBreakpoints.md, RcBreakpoints.lg, RcBreakpoints.xl],
      [600, 768, 1024, 1280],
    );
    expect([RcBreakpoints.xxl, RcBreakpoints.xxxl], [1600, 1920]);
  });
}
