import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutchat/src/settings/media_auto_download.dart';
import 'package:flutchat/src/settings/settings_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Rodzaj sieci z listy połączeń `connectivity_plus`: Wi‑Fi albo kabel wygrywa (np. obok
/// VPN), potem sieć komórkowa; bez informacji jak Wi‑Fi.
MediaNetwork mediaNetworkOf(Iterable<ConnectivityResult> results) {
  if (results.any(_unmetered.contains)) return MediaNetwork.unmetered;
  if (results.any(_metered.contains)) return MediaNetwork.metered;
  return MediaNetwork.unmetered;
}

const _unmetered = {ConnectivityResult.wifi, ConnectivityResult.ethernet};
const _metered = {
  ConnectivityResult.mobile,
  ConnectivityResult.satellite,
  ConnectivityResult.bluetooth,
};

/// Dane do decyzji [MediaAutoDownload.decide] dla całej aplikacji: ustawienie urządzenia,
/// rodzaj sieci i pliki odblokowane dotknięciem.
///
/// Sieć: w przeglądarce nieznana (bez wiarygodnej informacji, jak w kliencie web); poza nią
/// z `connectivity_plus`, ale dopiero przy ustawieniu „tylko Wi‑Fi”, bo inne jej nie
/// potrzebują. Do pierwszej odpowiedzi systemu i bez usługi sieci: jak Wi‑Fi.
class MediaAutoDownloadScope extends StatefulWidget {
  const MediaAutoDownloadScope({
    required this.child,
    this.settings,
    this.network,
    super.key,
  });

  final Widget child;

  /// Ustawienie urządzenia; domyślnie z [SettingsCubit].
  final MediaAutoDownloadSettings? settings;

  /// Rodzaj sieci (np. w testach); domyślnie z systemu.
  final Stream<MediaNetwork>? network;

  /// Czy pobrać plik [kind] o rozmiarze [size] bez dotknięcia. Bez zakresu (np. w testach
  /// pojedynczych widżetów): ustawienie domyślne i Wi‑Fi.
  static bool allows(
    BuildContext context, {
    required MediaKind kind,
    required UserPreferences preferences,
    int? size,
  }) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_MediaAutoDownloadData>();
    final network = scope?.network ?? MediaNetwork.unmetered;
    return MediaAutoDownload.decide(
      kind: kind,
      device: scope?.settings ?? const MediaAutoDownloadSettings(),
      preferences: preferences,
      network: network,
      // Układ okna liczy się tylko przy nieznanej sieci (zasada klienta web).
      mobileLayout:
          network == MediaNetwork.unknown && RcRoomListPane.usesDrawer(context),
      size: size,
    );
  }

  /// Plik [media] odblokowany dotknięciem: zostaje odblokowany do końca działania
  /// aplikacji, także po przewinięciu wiadomości poza ekran i z powrotem.
  static void approve(BuildContext context, Object media) => context
      .getInheritedWidgetOfExactType<_MediaAutoDownloadData>()
      ?.approved
      .add(media);

  static bool approved(BuildContext context, Object media) =>
      context
          .getInheritedWidgetOfExactType<_MediaAutoDownloadData>()
          ?.approved
          .contains(media) ??
      false;

  @override
  State<MediaAutoDownloadScope> createState() => _MediaAutoDownloadScopeState();
}

class _MediaAutoDownloadScopeState extends State<MediaAutoDownloadScope> {
  late MediaNetwork _network = kIsWeb && widget.network == null
      ? MediaNetwork.unknown
      : MediaNetwork.unmetered;
  StreamSubscription<Object?>? _subscription;
  final _approved = <Object>{};

  @override
  void initState() {
    super.initState();
    if (widget.network case final network?) {
      _subscription = network.listen(_set);
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  void _set(MediaNetwork network) {
    if (mounted && network != _network) setState(() => _network = network);
  }

  void _watchSystem() {
    if (_subscription != null || kIsWeb) return;
    try {
      final connectivity = Connectivity();
      _subscription = connectivity.onConnectivityChanged.listen(
        (results) => _set(mediaNetworkOf(results)),
        // Brak usługi sieci w systemie (np. bez NetworkManagera): zostaje jak Wi‑Fi.
        onError: (Object _) {},
      );
      unawaited(
        connectivity.checkConnectivity().then(
          (results) => _set(mediaNetworkOf(results)),
          onError: (Object _) {},
        ),
      );
    } on Object {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        widget.settings ??
        context.select<SettingsCubit, MediaAutoDownloadSettings>(
          (cubit) => cubit.state.mediaAutoDownload,
        );
    if (settings.mode == MediaAutoDownloadMode.unmetered) _watchSystem();
    return _MediaAutoDownloadData(
      settings: settings,
      network: _network,
      approved: _approved,
      child: widget.child,
    );
  }
}

class _MediaAutoDownloadData extends InheritedWidget {
  const _MediaAutoDownloadData({
    required this.settings,
    required this.network,
    required this.approved,
    required super.child,
  });

  final MediaAutoDownloadSettings settings;
  final MediaNetwork network;
  final Set<Object> approved;

  @override
  bool updateShouldNotify(_MediaAutoDownloadData oldWidget) =>
      oldWidget.settings != settings || oldWidget.network != network;
}
