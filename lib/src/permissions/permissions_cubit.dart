import 'dart:async';

import 'package:flutchat/src/permissions/permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

/// Uprawnienia konta z `permissions.listAll`, pobierane przy każdym wejściu połączenia
/// w stan [RealtimeStatus.connected] (także pierwszym).
///
/// Zmiany z czasu przerwy nie przychodzą zdarzeniami, dlatego po każdym połączeniu dane
/// pobieramy od nowa. Błąd pobrania zostawia poprzedni stan; bez danych obowiązuje
/// [Permissions.unknown].
///
/// Z pamięcią `cache` (baza konta) stan startowy to role zapamiętane przy poprzednim
/// pobraniu, a każde udane pobranie je zastępuje.
class PermissionsCubit extends Cubit<Permissions> {
  PermissionsCubit({
    required this._rest,
    required RcRealtime realtime,
    this._cache,
  }) : super(switch (_cache?.cachedPermissions) {
         final roles? => Permissions(roles),
         null => Permissions.unknown,
       }) {
    _status = realtime.statusChanges.listen((status) {
      if (status == RealtimeStatus.connected) unawaited(refresh());
    });
  }

  final RcRestApi _rest;
  final PermissionsCache? _cache;
  late final StreamSubscription<RealtimeStatus> _status;
  Future<void>? _inFlight;
  bool _again = false;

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
      try {
        final roles = await _rest.permissions();
        if (isClosed) return;
        emit(Permissions(roles));
        _cache?.cachePermissions(roles);
      } on RcException catch (error) {
        // Zostają poprzednie; kolejna próba przy następnym połączeniu.
        debugPrint('Uprawnienia: ${error.runtimeType}');
      }
    } while (_again && !isClosed);
  }

  @override
  Future<void> close() async {
    await _status.cancel();
    return super.close();
  }
}
