import 'dart:async';

import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Uprawnienia konta z `permissions.listAll`, pobierane przy każdym wejściu połączenia
/// w stan [RealtimeStatus.connected] (także pierwszym), i na bieżąco zmieniane zdarzeniami
/// `permissions-changed` (NAP-30).
///
/// Zdarzenie niesie pełną listę ról jednego uprawnienia, więc stosujemy je bez pobierania
/// całości. Zmiany z czasu przerwy zdarzeniami nie przychodzą, dlatego po każdym połączeniu
/// dane pobieramy od nowa. Zdarzenia, które przyszły w trakcie pobierania, nakładamy na
/// jego wynik. Błąd pobrania zostawia poprzedni stan; bez danych obowiązuje
/// [Permissions.unknown].
///
/// Z `me` (dane konta na bieżąco) stan ma też aktualne role globalne konta
/// ([Permissions.userRoles]): rola nadana albo odebrana na serwerze od razu zmienia akcje.
///
/// Z pamięcią `cache` (baza konta) stan startowy to role zapamiętane przy poprzednim
/// pobraniu, a każde udane pobranie i każda zmiana je zastępuje.
class PermissionsCubit extends Cubit<Permissions> {
  PermissionsCubit({
    required this._rest,
    required RcRealtime realtime,
    this._cache,
    this._me,
  }) : super(
         switch (_cache?.cachedPermissions) {
           final roles? => Permissions(roles),
           null => Permissions.unknown,
         }.withUserRoles(_me == null ? null : {..._me.value.roles}),
       ) {
    _me?.addListener(_onMe);
    _subscriptions.addAll([
      realtime.statusChanges.listen((status) {
        if (status == RealtimeStatus.connected) unawaited(refresh());
      }),
      realtime.events.listen((event) {
        if (event is PermissionChanged) _onChanged(event);
      }),
    ]);
  }

  final RcRestApi _rest;
  final PermissionsCache? _cache;
  final ValueListenable<Me>? _me;
  final _subscriptions = <StreamSubscription<Object?>>[];
  Future<void>? _inFlight;
  bool _again = false;

  /// Zmiany, które przyszły w trakcie bieżącego pobierania.
  final _pending = <PermissionChanged>[];

  /// Pobiera uprawnienia. Wywołanie w trakcie pobierania powtórzy je po jego końcu.
  Future<void> refresh() {
    if (_inFlight case final running?) {
      _again = true;
      return running;
    }
    return _inFlight = _run().whenComplete(() => _inFlight = null);
  }

  Future<void> _run() async {
    do {
      _again = false;
      _pending.clear();
      try {
        final roles = await _rest.permissions();
        if (isClosed) return;
        var next = Permissions(roles, userRoles: state.userRoles);
        // Wynik mógł powstać przed zdarzeniem; zdarzenie niesie stan po zmianie.
        for (final change in _pending) {
          next = next.withPermission(change.id, change.roles);
        }
        _emitAndCache(next);
      } on RcException catch (error) {
        // Zostają poprzednie; kolejna próba przy następnym połączeniu.
        debugPrint('Uprawnienia: ${error.runtimeType}');
      }
    } while (_again && !isClosed);
    _pending.clear();
  }

  void _onChanged(PermissionChanged change) {
    if (isClosed) return;
    if (_inFlight != null) _pending.add(change);
    // Bez danych z serwera jedno uprawnienie nie zastąpi całości: przyjdą z pobraniem.
    if (!state.loaded) return;
    _emitAndCache(state.withPermission(change.id, change.roles));
  }

  void _onMe() {
    if (isClosed) return;
    final roles = {..._me!.value.roles};
    if (!setEquals(roles, state.userRoles)) emit(state.withUserRoles(roles));
  }

  void _emitAndCache(Permissions next) {
    emit(next);
    _cache?.cachePermissions(next.roles);
  }

  @override
  Future<void> close() async {
    _me?.removeListener(_onMe);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
