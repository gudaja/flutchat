import 'dart:async';

import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutchat/src/uikit/app_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

class _Api implements RcAppsApi {
  List<AppActionButton> buttons = const [];
  AppTranslations translations = const {};
  int buttonCalls = 0;
  int translationCalls = 0;
  int roleCalls = 0;

  /// Błąd każdego zapytania o aplikacje (np. CORS w przeglądarce).
  RcException? error;

  @override
  Future<List<AppActionButton>> appActionButtons() async {
    buttonCalls++;
    if (error case final e?) throw e;
    return buttons;
  }

  @override
  Future<AppTranslations> appTranslations() async {
    translationCalls++;
    if (error case final e?) throw e;
    return translations;
  }

  @override
  Future<Map<String, String>> roleIdsByName() async {
    roleCalls++;
    return {'support': 'x8Kq2', 'owner': 'owner'};
  }
}

AppActionButton _button(
  String id, {
  AppActionContext context = AppActionContext.roomAction,
  Json when = const {},
  String? category,
}) => AppActionButton.fromJson({
  'appId': 'app-1',
  'actionId': id,
  'context': context.wire,
  'labelI18n': id,
  'category': ?category,
  'when': when,
})!;

const _channel = Room(id: 'r1', type: RoomType.channel);

List<String> _visible(
  List<AppActionButton> buttons, {
  Room room = _channel,
  AppActionContext context = AppActionContext.roomAction,
  Map<String, Set<String>> permissions = const {},
  List<String> userRoles = const ['user'],
  List<String> roomRoles = const [],
  Map<String, String> roleIds = const {},
  String? messageContext,
}) => [
  for (final button in visibleAppActions(
    AppActionsState(buttons: buttons, roleIds: roleIds),
    context,
    room: room,
    permissions: Permissions(permissions),
    userRoles: userRoles,
    roomRoles: roomRoles,
    messageContext: messageContext,
  ))
    button.actionId,
];

void main() {
  group('warunki przycisków (useApplyButtonFilters)', () {
    test('miejsce i kategoria: tylko domyślna', () {
      expect(
        _visible([
          _button('a'),
          _button('b', context: AppActionContext.messageAction),
          _button('c', category: 'ai'),
          _button('d', category: 'default'),
        ]),
        ['a', 'd'],
      );
    });

    test('typy pokoju', () {
      final buttons = [
        _button(
          'kanal',
          when: {
            'roomTypes': ['public_channel'],
          },
        ),
        _button(
          'zespol',
          when: {
            'roomTypes': ['public_team'],
          },
        ),
        _button(
          'dyskusja',
          when: {
            'roomTypes': ['private_discussion'],
          },
        ),
        _button(
          'grupa-dm',
          when: {
            'roomTypes': ['direct_multiple'],
          },
        ),
        _button(
          'dm',
          when: {
            'roomTypes': ['direct'],
          },
        ),
      ];
      expect(_visible(buttons), ['kanal']);
      expect(
        _visible(
          buttons,
          room: const Room(id: 'r', type: RoomType.channel, teamMain: true),
        ),
        ['kanal', 'zespol'],
      );
      expect(
        _visible(
          buttons,
          room: const Room(
            id: 'r',
            type: RoomType.privateGroup,
            parentRoomId: 'p',
          ),
        ),
        ['dyskusja'],
      );
      expect(
        _visible(
          buttons,
          room: const Room(
            id: 'r',
            type: RoomType.direct,
            uids: ['a', 'b', 'c'],
          ),
        ),
        ['grupa-dm', 'dm'],
      );
    });

    test('uprawnienia globalne: wszystkie albo choć jedno', () {
      final buttons = [
        _button(
          'all',
          when: {
            'hasAllPermissions': ['create-c', 'create-p'],
          },
        ),
        _button(
          'one',
          when: {
            'hasOnePermission': ['create-c', 'manage-apps'],
          },
        ),
      ];
      expect(
        _visible(
          buttons,
          permissions: {
            'create-c': {'user'},
            'create-p': {'admin'},
          },
        ),
        ['one'],
      );
    });

    test('role: z pokoju i po nazwie roli własnej', () {
      final buttons = [
        _button(
          'owner',
          when: {
            'hasOneRole': ['owner'],
          },
        ),
        _button(
          'support',
          when: {
            'hasAllRoles': ['support', 'user'],
          },
        ),
      ];
      expect(_visible(buttons), isEmpty);
      expect(_visible(buttons, roomRoles: ['owner']), ['owner']);
      expect(
        _visible(
          buttons,
          userRoles: ['user', 'x8Kq2'],
          roleIds: {'support': 'x8Kq2'},
        ),
        ['support'],
      );
    });

    // Menu konta nie ma pokoju: web (`applyButtonFilters` bez pokoju) pomija warunek typu
    // pokoju, a role i uprawnienia sprawdza.
    test('menu konta: bez pokoju typ pokoju nie obowiązuje, role tak', () {
      final buttons = [
        _button('any', context: AppActionContext.userDropdownAction),
        _button(
          'direct',
          context: AppActionContext.userDropdownAction,
          when: {
            'roomTypes': ['direct'],
          },
        ),
        _button(
          'admin',
          context: AppActionContext.userDropdownAction,
          when: {
            'hasOneRole': ['admin'],
          },
        ),
        _button('room'),
      ];
      List<String> user(List<String> roles) => [
        for (final button in visibleUserAppActions(
          AppActionsState(buttons: buttons),
          permissions: const Permissions({}),
          userRoles: roles,
        ))
          button.actionId,
      ];
      expect(user(['user']), ['any', 'direct']);
      expect(user(['user', 'admin']), ['any', 'direct', 'admin']);
    });

    test('menu wiadomości: messageActionContext', () {
      final buttons = [
        _button('zawsze', context: AppActionContext.messageAction),
        _button(
          'watki',
          context: AppActionContext.messageAction,
          when: {
            'messageActionContext': ['threads'],
          },
        ),
      ];
      expect(
        _visible(
          buttons,
          context: AppActionContext.messageAction,
          messageContext: AppMessageContext.message,
        ),
        ['zawsze'],
      );
      expect(
        _visible(
          buttons,
          context: AppActionContext.messageAction,
          messageContext: AppMessageContext.threads,
        ),
        ['zawsze', 'watki'],
      );
    });
  });

  group('AppActionsCubit', () {
    test('ładowanie po połączeniu, odświeżenie po actions/changed', () async {
      final api = _Api()..buttons = [_button('a')];
      final events = StreamController<RealtimeEvent>.broadcast();
      final status = StreamController<RealtimeStatus>.broadcast();
      final cubit = AppActionsCubit(
        api: api,
        events: events.stream,
        status: status.stream,
      );
      addTearDown(() async {
        await cubit.close();
        await events.close();
        await status.close();
      });
      expect(cubit.state.buttons, isEmpty);
      status.add(RealtimeStatus.connected);
      await pumpEventQueue();
      expect(cubit.state.buttons.single.actionId, 'a');
      expect(api.roleCalls, 0, reason: 'bez warunków ról bez roles.list');

      api.buttons = [
        _button(
          'b',
          when: {
            'hasOneRole': ['support'],
          },
        ),
      ];
      events.add(const AppsChanged('actions/changed'));
      await pumpEventQueue();
      expect(cubit.state.buttons.single.actionId, 'b');
      expect(cubit.state.roleIds, {'support': 'x8Kq2', 'owner': 'owner'});
    });

    for (final crossOrigin in [true, false]) {
      test(
        crossOrigin
            ? 'inne źródło: po błędzie sieci (CORS) bez kolejnych zapytań'
            : 'to samo źródło: błąd sieci nie wyłącza zapytań',
        () async {
          final api = _Api()
            ..error = const RcNetworkException('XMLHttpRequest');
          final events = StreamController<RealtimeEvent>.broadcast();
          final status = StreamController<RealtimeStatus>.broadcast();
          final cubit = AppActionsCubit(
            api: api,
            events: events.stream,
            status: status.stream,
            crossOrigin: crossOrigin,
          );
          addTearDown(() async {
            await cubit.close();
            await events.close();
            await status.close();
          });
          status.add(RealtimeStatus.connected);
          await pumpEventQueue();
          expect((api.buttonCalls, api.translationCalls), (1, 1));
          // Ponowne połączenie i zdarzenia aplikacji.
          status
            ..add(RealtimeStatus.waiting)
            ..add(RealtimeStatus.connected);
          events
            ..add(const AppsChanged('actions/changed'))
            ..add(const AppsChanged('app/added'));
          await pumpEventQueue();
          expect((
            api.buttonCalls,
            api.translationCalls,
          ), crossOrigin ? (1, 1) : (3, 3));
        },
      );
    }

    test('inne źródło tylko w przeglądarce i przy innym adresie strony', () {
      final server = Uri.parse('https://czat.example.org/rocket');
      final same = Uri.parse('https://czat.example.org/app/#/home');
      final other = Uri.parse('https://app.example.org/');
      expect(isCrossOrigin(server, page: same, web: true), isFalse);
      expect(isCrossOrigin(server, page: other, web: true), isTrue);
      expect(isCrossOrigin(server, page: other, web: false), isFalse);
    });

    test('inne źródło: błąd serwera (nie sieci) nie wyłącza zapytań', () async {
      final api = _Api()..error = const RcApiException('brak', statusCode: 404);
      final status = StreamController<RealtimeStatus>.broadcast();
      final cubit = AppActionsCubit(
        api: api,
        events: const Stream.empty(),
        status: status.stream,
        crossOrigin: true,
      );
      addTearDown(() async {
        await cubit.close();
        await status.close();
      });
      status
        ..add(RealtimeStatus.connected)
        ..add(RealtimeStatus.connected);
      await pumpEventQueue();
      expect(api.buttonCalls, 2);
    });

    test('etykieta: język, potem angielski, potem klucz', () {
      const state = AppActionsState(
        translations: {
          'app-1': {
            'en': {'a': 'Summarize', 'b': 'Translate'},
            'pl': {'a': 'Podsumuj'},
          },
        },
      );
      expect(state.label(_button('a'), 'pl'), 'Podsumuj');
      expect(state.label(_button('b'), 'pl'), 'Translate');
      expect(state.label(_button('c'), 'pl'), 'c');
    });
  });
}
