import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/app/routes.dart';
import 'package:flutchat/src/room_create/create_dialogs.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../room/room_page_harness.dart';

/// Lista pokoi z przyciskiem „Utwórz nowe” (albo [home]) pod `/pokoje` i pokojem pod
/// `/pokoj/:rid`.
Widget createApp(
  RoomPageDeps deps, {
  Widget? home,
  RcThemeBundle? theme,
  void Function(GoRouter router)? router,
}) {
  final goRouter = GoRouter(
    initialLocation: Routes.rooms,
    routes: [
      GoRoute(
        path: Routes.rooms,
        builder: (_, _) => Scaffold(
          body:
              home ??
              Align(
                alignment: AlignmentDirectional.topStart,
                child: Builder(
                  builder: (button) => RcIconButton(
                    icon: RcIcons.plus,
                    semanticLabel: 'Utwórz nowe',
                    onPressed: () => unawaited(showCreateMenu(button)),
                  ),
                ),
              ),
        ),
      ),
      GoRoute(
        path: Routes.roomPattern,
        builder: (_, state) =>
            Scaffold(body: Text('pokój ${state.pathParameters['rid']}')),
      ),
    ],
  );
  router?.call(goRouter);
  return MultiBlocProvider(
    providers: [
      BlocProvider.value(value: deps.session),
      BlocProvider.value(value: deps.roomList),
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(theme ?? RcThemes.light()),
      themeAnimationDuration: Duration.zero,
      locale: const Locale('pl'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      routerConfig: goRouter,
    ),
  );
}
