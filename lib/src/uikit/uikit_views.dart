import 'dart:async';

import 'package:flutchat/src/room/clock.dart';
import 'package:flutchat/src/uikit/uikit_cubit.dart' show UiKitActionError;
import 'package:flutchat/src/uikit/uikit_triggers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Gdzie stoi widok aplikacji.
enum UiKitSurface { modal, contextualBar, banner }

/// Wartość pola formularza: `blockId` bloku, z którego pochodzi (bez niego pole nie trafia
/// do stanu, jak w kliencie web).
typedef UiKitField = ({Object? value, String? blockId});

/// Otwarty widok aplikacji z wypełnionym formularzem i błędami pól.
@immutable
final class UiKitOpenView {
  const UiKitOpenView({
    required this.surface,
    required this.view,
    this.values = const {},
    this.errors = const {},
  });

  final UiKitSurface surface;
  final UiKitView view;

  /// Wartości pól po `actionId`.
  final Map<String, UiKitField> values;

  /// Błędy pól od aplikacji (`errors`), po `actionId`.
  final Map<String, String> errors;

  String get id => view.id;
  String get appId => view.appId;

  /// `state` widoku: `{blockId: {actionId: wartość}}`. Pola bez bloku pomija; pole bez
  /// wartości znika, ale jego blok zostaje jako `{}`, jak `JSON.stringify` w kliencie web
  /// (aplikacje czytają `state.<blok>.<pole>` bez sprawdzania bloku).
  Json get formState {
    final state = <String, Json>{};
    for (final MapEntry(key: actionId, value: field) in values.entries) {
      final blockId = field.blockId;
      if (blockId == null) continue;
      final block = state[blockId] ??= {};
      if (field.value != null) block[actionId] = field.value;
    }
    return state;
  }

  /// Widok do `viewSubmit` i `viewClosed`: jak od aplikacji, z `id` i stanem formularza.
  Json get payload => {...view.json, 'id': id, 'state': formState};

  UiKitOpenView copyWith({
    UiKitView? view,
    Map<String, UiKitField>? values,
    Map<String, String>? errors,
  }) => UiKitOpenView(
    surface: surface,
    view: view ?? this.view,
    values: values ?? this.values,
    errors: errors ?? this.errors,
  );

  @override
  bool operator ==(Object other) =>
      other is UiKitOpenView &&
      other.surface == surface &&
      identical(other.view, view) &&
      mapEquals(other.values, values) &&
      mapEquals(other.errors, errors);

  @override
  int get hashCode => Object.hash(surface, view, values.length, errors.length);
}

@immutable
final class UiKitViewsState {
  const UiKitViewsState({this.views = const [], this.busy = false});

  /// Otwarte widoki w kolejności otwarcia (okna od spodu do wierzchu).
  final List<UiKitOpenView> views;

  /// Trwa interakcja z aplikacją: przyciski formularzy są nieaktywne.
  final bool busy;

  UiKitOpenView? view(String id) =>
      views.where((view) => view.id == id).firstOrNull;

  /// Okna aplikacji od spodu do wierzchu.
  List<UiKitOpenView> get modals => [
    for (final view in views)
      if (view.surface == UiKitSurface.modal) view,
  ];

  /// Widoczny baner: pierwszy z kolejki, jak `BannerRegion` w web.
  UiKitOpenView? get banner =>
      views.where((view) => view.surface == UiKitSurface.banner).firstOrNull;

  UiKitViewsState copyWith({List<UiKitOpenView>? views, bool? busy}) =>
      UiKitViewsState(views: views ?? this.views, busy: busy ?? this.busy);

  @override
  bool operator ==(Object other) =>
      other is UiKitViewsState &&
      listEquals(other.views, views) &&
      other.busy == busy;

  @override
  int get hashCode => Object.hash(Object.hashAll(views), busy);
}

/// Wartość początkowa elementu (`getInitialValue` z fuselage-ui-kit).
Object? uiKitInitialValue(UiKitElement element) => switch (element) {
  UiKitTextInput(:final initialValue) => initialValue,
  UiKitDatePicker(:final initialDate) => initialDate,
  UiKitTimePicker(:final initialTime) => initialTime,
  UiKitLinearScale(:final initialValue) => initialValue,
  UiKitSelect(:final multiple, :final initialValues) =>
    multiple
        ? (initialValues.isEmpty ? null : initialValues)
        : initialValues.firstOrNull,
  UiKitToggle(:final kind, :final initialValues) =>
    kind == UiKitToggleKind.radio
        ? initialValues.firstOrNull
        : (initialValues.isEmpty ? null : initialValues),
  _ => null,
};

/// Wartości początkowe pól z bloków `input` i `actions` (`extractInitialStateFromLayout`).
Map<String, UiKitField> uiKitInitialValues(List<UiKitBlock> blocks) => {
  for (final block in blocks)
    for (final element in switch (block) {
      UiKitInput(:final element) => [element],
      UiKitActions(:final elements) => elements,
      _ => const <UiKitElement>[],
    })
      ?element.actionId: (
        value: uiKitInitialValue(element),
        blockId: block.blockId,
      ),
};

/// Okna, panele i banery aplikacji jednego konta (`ActionManager` klienta web, UIK-03).
///
/// Odpowiedzi aplikacji przychodzą z [UiKitTriggers] (tylko dla znanego, jeszcze ważnego
/// `triggerId`, czyli po działaniu użytkownika) albo z treści odpowiedzi na interakcje
/// wysłane stąd. Każda interakcja czeka na odpowiedź [timeout] (5 s jak web); po czasie
/// widok, którego dotyczyła, się zamyka, a [errors] dostaje [UiKitActionError.timeout].
class UiKitViewsCubit extends Cubit<UiKitViewsState> {
  UiKitViewsCubit({
    required this._api,
    required this._triggers,
    this.timeout = const Duration(seconds: 5),
    this._clock = const SystemRoomClock(),
  }) : super(const UiKitViewsState()) {
    _subscription = _triggers.interactions.listen(apply);
  }

  final RcUiKitApi _api;
  final UiKitTriggers _triggers;
  final RoomClock _clock;
  final Duration timeout;

  /// Najwięcej okien jednej aplikacji naraz (`MODAL_STACK_LIMIT`).
  static const modalStackLimit = 3;

  /// Opóźnienie akcji `on_character_entered` (700 ms jak web).
  static const typingDelay = Duration(milliseconds: 700);

  late final StreamSubscription<UiKitServerInteraction> _subscription;
  final _barOpened = StreamController<String>.broadcast();
  final _errors = StreamController<UiKitActionError>.broadcast();
  final _typing = <String, Timer>{};
  int _pending = 0;

  /// Id panelu otwartego przez aplikację: ekran pokazuje go w bieżącym pokoju.
  Stream<String> get barOpened => _barOpened.stream;

  /// Błędy interakcji do pokazania jako komunikat.
  Stream<UiKitActionError> get errors => _errors.stream;

  /// Odpowiedź aplikacji (`handleServerInteraction` w web).
  void apply(UiKitServerInteraction interaction) {
    if (isClosed) return;
    final view = interaction.view;
    switch (interaction.type) {
      case UiKitInteractionType.errors:
        final id = interaction.viewId;
        if (id != null) {
          _update(id, (open) => open.copyWith(errors: interaction.errors));
        }
      case UiKitInteractionType.modalOpen:
        if (view == null) return;
        clearModals(view.appId);
        _push(view);
      case UiKitInteractionType.modalPush:
        if (view != null) _push(view);
      case UiKitInteractionType.modalClear:
        clearModals(interaction.appId);
      case UiKitInteractionType.modalUpdate ||
          UiKitInteractionType.contextualBarUpdate ||
          UiKitInteractionType.bannerUpdate:
        if (view == null) return;
        _update(view.id, (open) {
          final merged = open.view.merged(view.json);
          // Nowe pola dostają wartości początkowe; wpisane zostają.
          return open.copyWith(
            view: merged,
            values: {...uiKitInitialValues(merged.blocks), ...open.values},
          );
        });
      case UiKitInteractionType.modalClose:
        final id = interaction.viewId;
        if (id != null) dispose(id);
      case UiKitInteractionType.bannerOpen:
        if (view == null) return;
        final banner = _open(UiKitSurface.banner, view);
        final index = state.views.indexWhere((v) => v.id == view.id);
        final views = [...state.views];
        if (index < 0) {
          views.add(banner);
        } else {
          views[index] = banner;
        }
        emit(state.copyWith(views: views));
      case UiKitInteractionType.bannerClose ||
          UiKitInteractionType.contextualBarClose:
        final id = interaction.viewId;
        if (id != null) dispose(id);
      case UiKitInteractionType.contextualBarOpen:
        if (view == null) return;
        emit(
          state.copyWith(
            views: [
              ...state.views.where((v) => v.id != view.id),
              _open(UiKitSurface.contextualBar, view),
            ],
          ),
        );
        // Zamykany cubit mógł już zamknąć strumień, a odpowiedź REST przyszła później.
        if (!_barOpened.isClosed) _barOpened.add(view.id);
      case UiKitInteractionType.unknown:
        break;
    }
  }

  UiKitOpenView _open(UiKitSurface surface, UiKitView view) => UiKitOpenView(
    surface: surface,
    view: view,
    values: uiKitInitialValues(view.blocks),
  );

  void _push(UiKitView view) {
    final stack = [
      for (final modal in state.modals)
        if (modal.appId == view.appId) modal.id,
    ];
    if (stack.length >= modalStackLimit) dispose(stack.last);
    emit(
      state.copyWith(
        views: [
          ...state.views.where((v) => v.id != view.id),
          _open(UiKitSurface.modal, view),
        ],
      ),
    );
  }

  void _update(String id, UiKitOpenView Function(UiKitOpenView open) change) {
    if (state.view(id) == null) return;
    emit(
      state.copyWith(
        views: [
          for (final open in state.views)
            if (open.id == id) change(open) else open,
        ],
      ),
    );
  }

  /// Zamyka widok bez pytania aplikacji (`disposeView`).
  void dispose(String id) {
    if (isClosed || state.view(id) == null) return;
    _typing.remove(id)?.cancel();
    emit(state.copyWith(views: [...state.views.where((v) => v.id != id)]));
  }

  /// Zamyka wszystkie okna aplikacji [appId].
  void clearModals(String appId) {
    for (final modal in state.modals) {
      if (modal.appId == appId) dispose(modal.id);
    }
  }

  /// Zmiana pola formularza (bez akcji).
  void setValue(String viewId, UiKitElement element, Object? value) {
    final actionId = element.actionId;
    if (actionId == null) return;
    _update(
      viewId,
      (open) => open.copyWith(
        values: {
          ...open.values,
          actionId: (value: value, blockId: element.blockId ?? 'default'),
        },
        // Poprawiane pole traci błąd od razu (web czeka z tym na odpowiedź aplikacji);
        // aplikacja i tak sprawdzi wartość przy wysłaniu.
        errors: open.errors.containsKey(actionId)
            ? {
                for (final e in open.errors.entries)
                  if (e.key != actionId) e.key: e.value,
              }
            : null,
      ),
    );
  }

  /// Akcja na elemencie widoku (`blockAction` z kontenerem `view`). Pole z
  /// `on_character_entered` wysyła ją dopiero po [typingDelay] bez zmian. Akcja w banerze
  /// zamyka baner, jak w web.
  Future<void> action(
    String viewId,
    UiKitElement element, {
    Object? value,
    String? rid,
  }) async {
    final open = state.view(viewId);
    final actionId = element.actionId;
    if (open == null || actionId == null) return;
    final appId = element.appId ?? open.appId;
    final body = {
      'type': 'blockAction',
      'actionId': actionId,
      'container': {'type': 'view', 'id': viewId},
      'payload': {
        'blockId': element.blockId ?? '',
        'value': value ?? (element is UiKitButton ? element.value : null),
      },
      'rid': ?rid,
    };
    if (element.dispatchActionConfig.contains('on_character_entered')) {
      _typing.remove(viewId)?.cancel();
      _typing[viewId] = _clock.timer(typingDelay, () {
        _typing.remove(viewId);
        unawaited(send(appId, body));
      });
      return;
    }
    await send(appId, body);
    if (open.surface == UiKitSurface.banner) dispose(viewId);
  }

  /// Wysłanie formularza (`viewSubmit`). Pusta odpowiedź albo inne otwarcie zamyka widok;
  /// błędy pól i aktualizacja zostawiają go otwartego.
  Future<void> submit(String viewId, {String? rid}) async {
    final open = state.view(viewId);
    if (open == null || open.view.submitDisabled || state.busy) return;
    await send(open.appId, {
      'type': 'viewSubmit',
      'payload': {'view': open.payload},
      'viewId': viewId,
      'rid': ?rid,
    }, viewId: viewId);
  }

  /// Zamknięcie przez użytkownika (`viewClosed`): [cleared] dla krzyżyka, Esc i tła, fałsz
  /// dla przycisku `close` widoku. Bez `notifyOnClose` widok znika od razu.
  Future<void> closeView(
    String viewId, {
    bool cleared = true,
    String? rid,
  }) async {
    final open = state.view(viewId);
    if (open == null) return;
    if (open.view.clearOnClose) {
      for (final modal in state.modals) {
        if (modal.appId == open.appId && modal.id != viewId) dispose(modal.id);
      }
    }
    if (!open.view.notifyOnClose) {
      dispose(viewId);
      return;
    }
    await send(open.appId, {
      'type': 'viewClosed',
      'payload': {'viewId': viewId, 'view': open.payload, 'isCleared': cleared},
      'rid': ?rid,
    }, closing: viewId);
    // Baner znika po zamknięciu zawsze, także po błędzie (jak web).
    if (open.surface == UiKitSurface.banner) dispose(viewId);
  }

  /// Przycisk akcji aplikacji (`actionButton`) w nagłówku pokoju, menu wiadomości,
  /// w polu pisania albo w menu konta (bez [rid], jak w web).
  Future<void> actionButton(
    AppActionButton button, {
    String? rid,
    String? messageId,
    String? threadId,
    String? text,
  }) => send(button.appId, {
    'type': 'actionButton',
    'actionId': button.actionId,
    'rid': ?rid,
    'mid': ?messageId,
    'tmid': ?threadId,
    'payload': {'context': button.context.wire, 'message': ?text},
  });

  /// Interakcja z nowym `triggerId` (`emitInteraction`). [viewId]: wysłanie widoku,
  /// [closing]: zamknięcie widoku.
  @visibleForTesting
  Future<void> send(
    String appId,
    Json body, {
    String? viewId,
    String? closing,
  }) async {
    if (isClosed || !isValidUiKitAppId(appId)) return;
    final triggerId = _triggers.create(appId);
    _setBusy(1);
    UiKitServerInteraction? interaction;
    var answered = false;
    try {
      interaction = await _api
          .sendInteraction(appId, {...body, 'triggerId': triggerId})
          .timeout(timeout);
      answered = true;
      if (interaction != null && _triggers.consume(interaction)) {
        apply(interaction);
      }
    } on TimeoutException {
      _report(UiKitActionError.timeout);
      final id = viewId ?? closing;
      if (id != null) dispose(id);
    } on RcException {
      _report(UiKitActionError.failed);
    } finally {
      _setBusy(-1);
    }
    if (!answered) return;
    final type = interaction?.type;
    if (viewId != null &&
        type != UiKitInteractionType.errors &&
        type != UiKitInteractionType.modalUpdate &&
        type != UiKitInteractionType.modalPush &&
        type != UiKitInteractionType.contextualBarUpdate) {
      dispose(viewId);
    }
    if (closing != null && type != UiKitInteractionType.errors) {
      dispose(closing);
    }
  }

  void _report(UiKitActionError error) {
    if (!_errors.isClosed) _errors.add(error);
  }

  void _setBusy(int change) {
    _pending += change;
    if (!isClosed) emit(state.copyWith(busy: _pending > 0));
  }

  @override
  Future<void> close() async {
    for (final timer in _typing.values) {
      timer.cancel();
    }
    _typing.clear();
    await _subscription.cancel();
    await _barOpened.close();
    await _errors.close();
    return super.close();
  }
}
