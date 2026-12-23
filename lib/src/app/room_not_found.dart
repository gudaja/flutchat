import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Adres nieznanego pokoju (`/channel/<nazwa>` z linku albo wpisany), jak `RoomNotFound`
/// oryginału: ikona lupy, tytuł, wyjaśnienie i powrót na stronę główną (`NotFoundState`).
class RoomNotFoundPage extends StatelessWidget {
  const RoomNotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Material(
      color: c.surfaceRoom,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(m.spacing(16)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: c.surfaceNeutral,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: EdgeInsets.all(m.spacing(16)),
                  child: Icon(
                    RcIcons.magnifier,
                    size: m.spacing(32),
                    color: c.fontSecondaryInfo,
                  ),
                ),
              ),
              SizedBox(height: m.spacing(20)),
              Semantics(
                header: true,
                child: Text(
                  l10n.roomNotFoundTitle,
                  textAlign: TextAlign.center,
                  style: t.h3.copyWith(color: c.fontDefault),
                ),
              ),
              SizedBox(height: m.spacing(8)),
              Text(
                l10n.roomNotFoundSubtitle,
                textAlign: TextAlign.center,
                style: t.p1.copyWith(color: c.fontSecondaryInfo),
              ),
              SizedBox(height: m.spacing(16)),
              RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.medium,
                onPressed: () => context.go(Routes.rooms),
                child: Text(l10n.roomNotFoundHome),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
