// Układ od prawej do lewej (I18N-03): komponenty.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'components/podstawy_support.dart';

const _rtl = TextDirection.rtl;
const _ltr = TextDirection.ltr;

Widget _dir(TextDirection direction, Widget child) =>
    Directionality(textDirection: direction, child: child);

void main() {
  group('komponenty od prawej do lewej', () {
    testWidgets('awatar: kropka statusu i wycięcie w lewym dolnym rogu', (
      tester,
    ) async {
      for (final direction in [_ltr, _rtl]) {
        await tester.pumpWidget(
          rcApp(
            RcThemes.light(),
            _dir(
              direction,
              const RcAvatar(
                name: 'alice',
                size: 36,
                presence: RcPresence.online,
              ),
            ),
          ),
        );
        final avatar = tester.getRect(find.byType(RcAvatar));
        final bullet = tester.getRect(find.byType(RcStatusBullet));
        final clip = tester.widget<ClipPath>(
          find.descendant(
            of: find.byType(RcAvatar),
            matching: find.byType(ClipPath),
          ),
        );
        final path = clip.clipper!.getClip(avatar.size);
        final corner = Offset(bullet.width / 2, avatar.height - 2);
        final mirrored = Offset(avatar.width - bullet.width / 2, corner.dy);
        if (direction == _rtl) {
          expect(bullet.left, avatar.left, reason: 'RTL');
          expect(path.contains(corner), isFalse, reason: 'RTL');
          expect(path.contains(mirrored), isTrue, reason: 'RTL');
        } else {
          expect(bullet.right, avatar.right, reason: 'LTR');
          expect(path.contains(corner), isTrue, reason: 'LTR');
          expect(path.contains(mirrored), isFalse, reason: 'LTR');
        }
      }
    });

    testWidgets('pasek serwerów: znacznik aktywnego konta przy początku, '
        'licznik wzmianek przy końcu', (tester) async {
      final labels = RcServerBarLabels(
        add: 'Dodaj',
        mentions: (count) => '$count wzmianki',
        unread: 'nieprzeczytane',
        muted: 'wyciszony',
        offline: 'offline',
        expired: 'wygasła',
      );
      for (final direction in [_ltr, _rtl]) {
        await tester.pumpWidget(
          rcApp(
            RcThemes.light(),
            nav: true,
            _dir(
              direction,
              SizedBox(
                height: 200,
                child: RcServerBar(
                  items: const [
                    RcServerBarItem(id: 'a', name: 'Firma', mentions: 3),
                  ],
                  selectedId: 'a',
                  onSelect: (_) {},
                  labels: labels,
                ),
              ),
            ),
          ),
        );
        final avatar = tester.getRect(find.byType(RcAvatar));
        final badge = tester.getRect(find.byType(RcBadge));
        final indicator = tester.getRect(find.byType(AnimatedContainer));
        if (direction == _rtl) {
          expect(badge.center.dx, lessThan(avatar.center.dx), reason: 'RTL');
          expect(indicator.left, greaterThan(avatar.right), reason: 'RTL');
        } else {
          expect(badge.center.dx, greaterThan(avatar.center.dx));
          expect(indicator.right, lessThan(avatar.left));
        }
      }
    });
  });
}
