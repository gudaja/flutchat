import 'dart:async';

import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Przyciski aplikacji serwera ze słownikami ich etykiet.
@immutable
final class AppActionsState {
  const AppActionsState({
    this.buttons = const [],
    this.translations = const {},
    this.roleIds = const {},
  });

  final List<AppActionButton> buttons;
  final AppTranslations translations;

  /// Id ról po nazwie; pobierane tylko, gdy któryś przycisk ma warunek roli.
  final Map<String, String> roleIds;

  /// Etykieta przycisku w języku [language]; bez tłumaczenia angielska, a bez niej klucz
  /// (jak `app-<appId>.<klucz>` w i18next klienta web).
  String label(AppActionButton button, String language) {
    final app = translations[button.appId];
    return app?[language]?[button.labelI18n] ??
        app?['en']?[button.labelI18n] ??
        button.labelI18n;
  }

  AppActionsState copyWith({
    List<AppActionButton>? buttons,
    AppTranslations? translations,
    Map<String, String>? roleIds,
  }) => AppActionsState(
    buttons: buttons ?? this.buttons,
    translations: translations ?? this.translations,
    roleIds: roleIds ?? this.roleIds,
  );

  @override
  bool operator ==(Object other) =>
      other is AppActionsState &&
      listEquals(other.buttons, buttons) &&
      identical(other.translations, translations) &&
      mapEquals(other.roleIds, roleIds);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(buttons), translations.length, roleIds.length);
}

/// Przyciski akcji aplikacji konta (UIK-04): w nagłówku pokoju, menu wiadomości i polu
/// pisania. Pobierane po połączeniu i od nowa, gdy serwer zgłosi zmianę przycisków
/// (`actions/changed`) albo nową aplikację (`app/added`, słowniki).
///
/// W przeglądarce z klientem z innego źródła niż serwer (`crossOrigin`) błąd sieci przy
/// połączonym koncie to prawie zawsze CORS: serwer nie dodaje nagłówków CORS do
/// `/api/apps/*` (trasy aplikacji odpowiadają przed warstwą CORS), więc każde kolejne
/// zapytanie też zawiedzie. Po takim błędzie konto nie pyta już o aplikacje do końca sesji
/// (oryginał też nie ponawia). Z tego samego źródła błąd sieci jest chwilowy.
class AppActionsCubit extends Cubit<AppActionsState> {
  AppActionsCubit({
    required this._api,
    required Stream<RealtimeEvent> events,
    required Stream<RealtimeStatus> status,
    this._crossOrigin = false,
  }) : super(const AppActionsState()) {
    _events = events.listen((event) {
      if (event case AppsChanged(:final key)) {
        if (key == 'actions/changed') unawaited(_loadButtons());
        if (key == 'app/added') unawaited(_loadTranslations());
      }
    });
    // Jak web: przyciski pobierane przy każdym nawiązaniu połączenia.
    _status = status.listen((status) {
      if (status == RealtimeStatus.connected) unawaited(load());
    });
  }

  final RcAppsApi _api;
  final bool _crossOrigin;
  late final StreamSubscription<RealtimeEvent> _events;
  late final StreamSubscription<RealtimeStatus> _status;

  /// `/api/apps/*` niedostępne z tej przeglądarki (CORS): bez kolejnych zapytań.
  bool _unreachable = false;

  Future<void> load() => Future.wait([_loadButtons(), _loadTranslations()]);

  /// Błąd sieci przy innym źródle wyłącza kolejne zapytania (patrz opis klasy).
  void _failed(RcException error) {
    if (_crossOrigin &&
        error is RcNetworkException &&
        error is! RcCancelledException) {
      _unreachable = true;
    }
  }

  // Błąd pobrania (np. serwer bez aplikacji) zostawia to, co było: przycisków po prostu brak.
  Future<void> _loadButtons() async {
    if (_unreachable) return;
    try {
      final buttons = await _api.appActionButtons();
      if (isClosed) return;
      emit(state.copyWith(buttons: buttons));
      final roles = buttons.any(
        (b) => b.hasOneRole != null || b.hasAllRoles != null,
      );
      if (roles && state.roleIds.isEmpty) {
        final ids = await _api.roleIdsByName();
        if (!isClosed) emit(state.copyWith(roleIds: ids));
      }
    } on RcException catch (error) {
      _failed(error);
    }
  }

  Future<void> _loadTranslations() async {
    if (_unreachable) return;
    try {
      final translations = await _api.appTranslations();
      if (!isClosed) emit(state.copyWith(translations: translations));
    } on RcException catch (error) {
      _failed(error);
    }
  }

  @override
  Future<void> close() async {
    await _events.cancel();
    await _status.cancel();
    return super.close();
  }
}

/// Miejsce wiadomości w menu (`messageActionContext`).
abstract final class AppMessageContext {
  static const message = 'message';
  static const messageMobile = 'message-mobile';
  static const threads = 'threads';
  static const starred = 'starred';
}

/// Przyciski [context] widoczne w pokoju (`useApplyButtonFilters` web, kategoria
/// domyślna): typ pokoju, uprawnienia globalne i role (także te z pokoju). Dla menu
/// wiadomości [messageContext] zawęża do przycisków z tym miejscem.
List<AppActionButton> visibleAppActions(
  AppActionsState state,
  AppActionContext context, {
  required Room? room,
  required Permissions permissions,
  required List<String> userRoles,
  List<String> roomRoles = const [],
  String? messageContext,
}) {
  if (room == null) return const [];
  return _visibleAppActions(
    state,
    context,
    room: room,
    permissions: permissions,
    userRoles: userRoles,
    roomRoles: roomRoles,
    messageContext: messageContext,
  );
}

/// Przyciski `userDropdownAction` (menu konta): bez pokoju warunek typu pokoju nie
/// obowiązuje (`applyButtonFilters` web bez pokoju), role i uprawnienia tak.
List<AppActionButton> visibleUserAppActions(
  AppActionsState state, {
  required Permissions permissions,
  required List<String> userRoles,
}) => _visibleAppActions(
  state,
  AppActionContext.userDropdownAction,
  room: null,
  permissions: permissions,
  userRoles: userRoles,
);

List<AppActionButton> _visibleAppActions(
  AppActionsState state,
  AppActionContext context, {
  required Room? room,
  required Permissions permissions,
  required List<String> userRoles,
  List<String> roomRoles = const [],
  String? messageContext,
}) {
  bool permitted(String permission) =>
      permissions.has(permission, userRoles: userRoles);
  // Znane id wygrywa z nazwą; nieznana wartość zostaje, jak w web.
  final ids = state.roleIds.values.toSet();
  final roles = {...userRoles, ...roomRoles};
  bool hasRole(String role) =>
      roles.contains(ids.contains(role) ? role : state.roleIds[role] ?? role);
  return [
    for (final button in state.buttons)
      if (button.context == context &&
          (button.category == null || button.category == 'default') &&
          (messageContext == null ||
              (button.messageActionContexts?.contains(messageContext) ??
                  true)) &&
          (room == null || _roomMatches(button.roomTypes, room)) &&
          (button.hasAllPermissions?.every(permitted) ?? true) &&
          (button.hasOnePermission?.any(permitted) ?? true) &&
          (button.hasAllRoles?.every(hasRole) ?? true) &&
          (button.hasOneRole?.any(hasRole) ?? true))
        button,
  ];
}

bool _roomMatches(List<String>? types, Room room) =>
    types == null ||
    types.any(
      (type) => switch (type) {
        'public_channel' => room.type == RoomType.channel,
        'private_channel' => room.type == RoomType.privateGroup,
        'public_team' => room.teamMain && room.type == RoomType.channel,
        'private_team' => room.teamMain && room.type == RoomType.privateGroup,
        'public_discussion' =>
          room.parentRoomId != null && room.type == RoomType.channel,
        'private_discussion' =>
          room.parentRoomId != null && room.type == RoomType.privateGroup,
        'direct' => room.type == RoomType.direct,
        'direct_multiple' =>
          room.type == RoomType.direct && room.uids.length > 2,
        'livechat' => room.type == RoomType.omnichannel,
        _ => false,
      },
    );

/// Czy przeglądarka łączy się z [server] z innego źródła ([page] to adres strony aplikacji).
/// Poza przeglądarką CORS nie istnieje.
bool isCrossOrigin(Uri server, {Uri? page, bool web = kIsWeb}) =>
    web && (page ?? Uri.base).origin != server.origin;
