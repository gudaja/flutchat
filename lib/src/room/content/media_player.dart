import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/room/content/kit_status.dart';
import 'package:flutchat/src/room/content/media_relay_stub.dart'
    if (dart.library.io) 'package:flutchat/src/room/content/media_relay_io.dart';
import 'package:flutchat/src/room/content/playback.dart';
import 'package:flutchat/src/room/content/playback_factory_stub.dart'
    if (dart.library.io) 'package:flutchat/src/room/content/playback_factory_io.dart';
import 'package:flutchat/src/room/content/player_options_stub.dart'
    if (dart.library.io) 'package:flutchat/src/room/content/player_options_io.dart';
import 'package:flutchat/src/room/content/shared_playback.dart';
import 'package:flutchat/src/room/content/video_frames.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart' show ServerMediaUrls;
import 'package:rc_ui/rc_ui.dart';

export 'package:flutchat/src/room/content/playback.dart';
export 'package:flutchat/src/room/content/video_frames.dart'
    show VideoFrame, VideoFrameGrabber, videoFrameGrabber;

/// Odtwarzacze dostępne na tej platformie; null: pliki dźwięku i wideo są kartami pliku.
/// Ustawia je [initMediaPlayback] (w testach atrapa).
MediaPlaybackFactory? mediaPlaybackFactory;

/// Adres i nagłówki, które naprawdę dostaje odtwarzacz. [initMediaPlayback] ustawia
/// pośrednika na 127.0.0.1 ([relayedSource], KS-13): mpv nie sprawdza certyfikatów i nie
/// zna zgód aplikacji, więc pliki HTTPS pobiera za niego klient aplikacji. Null (testy):
/// adres bez zmian.
Future<(Uri, Map<String, String>)> Function(
  Uri url,
  Map<String, String> headers,
)?
mediaSourceRelay;

/// Zwalnia adres z [mediaSourceRelay], gdy odtwarzacz znika (wpis pośrednika przestaje
/// działać). Null (testy): nic.
void Function(Uri source)? mediaSourceRelease;

/// Przygotowuje media_kit; bez biblioteki odtwarzacza (np. brak libmpv na Linuksie)
/// odtwarzacza nie ma, a dźwięk i wideo pokazują się jako pliki do pobrania.
void initMediaPlayback() {
  try {
    MediaKit.ensureInitialized();
    final create =
        isolatedPlaybackFactory(defaultTargetPlatform) ?? _KitPlayback.new;
    videoFrameGrabber = platformFrameGrabber(defaultTargetPlatform);
    mediaPlaybackFactory = sharedVideoFactory(
      create,
      stills: videoFrameGrabber != null,
    );
    mediaSourceRelay = relayedSource;
    mediaSourceRelease = releaseRelayedSource;
  } on Object catch (error) {
    debugPrint('Odtwarzacz niedostępny: ${error.runtimeType}');
  }
}

/// Odtwarzacz w izolacie głównym (Android, iOS, macOS, Windows). Nie jest [ReusablePlayback]:
/// na Androidzie `open` po `stop` na tym samym odtwarzaczu z `VideoController` zawieszał się
/// (wtyczka po `stop` odpina powierzchnię obrazu i ustawia `vid=no`), więc wspólny
/// odtwarzacz tworzy tu nowy na każdy film, jak przed klatkami.
final class _KitPlayback implements MediaPlayback {
  _KitPlayback({required bool video}) {
    unawaited(configurePlayer(_player));
    _controller = video ? VideoController(_player) : null;
    _subscriptions.addAll(bindKitStatus(_player, _status));
  }

  final _player = Player();
  VideoController? _controller;
  final _status = ValueNotifier(const PlaybackStatus());
  final _subscriptions = <StreamSubscription<Object?>>[];

  void _set(PlaybackStatus status) => _status.value = status;

  @override
  ValueListenable<PlaybackStatus> get status => _status;

  @override
  Future<void> open(
    Uri url, {
    Map<String, String> headers = const {},
    bool play = true,
  }) async {
    _set(PlaybackStatus(loading: true, rate: _status.value.rate));
    // Sama pierwsza klatka bez bufora: inaczej mpv pobierałby film, którego nikt nie
    // odtwarza (każdy film, który mignie na osi).
    _preview = !play;
    await setPlayerCache(_player, enabled: play);
    await _player.open(Media(url.toString(), httpHeaders: headers), play: play);
  }

  /// Otwarty tylko po pierwszą klatkę, bez bufora.
  bool _preview = false;

  @override
  Future<void> play() async {
    if (_preview) {
      _preview = false;
      await setPlayerCache(_player, enabled: true);
    }
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setRate(double rate) => _player.setRate(rate);

  @override
  Widget video(BuildContext context) => switch (_controller) {
    final controller? => Video(
      controller: controller,
      // Własne sterowanie pod obrazem.
      controls: null,
      fill: RcColors.of(context).fontPureBlack,
    ),
    null => const SizedBox.shrink(),
  };

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _status.dispose();
    await _player.dispose();
  }
}

/// Odtwarzacze z [create]; z podglądem z klatek ([stills]) wideo idzie przez jeden wspólny
/// odtwarzacz ([SharedVideoPlayback]). Bez klatek (przeglądarka) każdy film ma własny
/// odtwarzacz, bo żywe odtwarzacze są też podglądem.
@visibleForTesting
MediaPlaybackFactory sharedVideoFactory(
  MediaPlaybackFactory create, {
  required bool stills,
}) {
  if (!stills) return create;
  final shared = SharedVideoPlayback(() => create(video: true));
  return ({required video}) => video ? shared.lease() : create(video: false);
}

/// Prędkości jak w odtwarzaczu oryginału; przycisk przechodzi po nich w kółko.
const playbackRates = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

/// Następna prędkość po [rate].
double nextPlaybackRate(double rate) {
  final i = playbackRates.indexWhere((r) => r > rate + 0.001);
  return i < 0 ? playbackRates.first : playbackRates[i];
}

/// Czas `m:ss` (od godziny `g:mm:ss`).
String playbackTimeText(Duration time) {
  final seconds = time.inSeconds;
  String two(int v) => v.toString().padLeft(2, '0');
  final h = seconds ~/ 3600;
  final m = seconds ~/ 60 % 60;
  final s = seconds % 60;
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// Odtwarzacz dźwięku albo wideo z wiadomości (MED-04, MED-05): odtwórz i wstrzymaj, pasek
/// przewijania, czas i prędkość, wideo także na pełnym ekranie. Klawisze, gdy fokus jest
/// w odtwarzaczu: K odtwarza i wstrzymuje, strzałki w bok przewijają, F to pełny ekran.
/// Dźwięk zaczyna się pobierać dopiero po pierwszym „Odtwórz”, a wideo (poza szyfrowanym)
/// pokazuje pierwszą klatkę, gdy kafelek zatrzyma się na ekranie; naraz gra tylko jeden
/// odtwarzacz.
///
/// Gdzie jest [videoFrameGrabber] (poza przeglądarką), pierwsza klatka to nieruchomy obraz
/// z [VideoFrames] z długością filmu, a odtwarzacz z teksturą obrazu powstaje dopiero po
/// „Odtwórz” (albo przewinięciu, prędkości, pełnym ekranie), najwyżej jeden naraz: kolejny
/// zwalnia poprzedni, a jego kafelek wraca do klatki. Każdy odtwarzacz z teksturą zostawiał
/// pamięć natywną (f37), a kafelek z klatką żadnej. Bez klatki (brak libmpv, kodek, sieć)
/// kafelek pokazuje zaślepkę jak przed jej wczytaniem. Film szyfrowany end-to-end dostaje
/// klatkę dopiero z pliku odszyfrowanego do odtworzenia i tylko w pamięci.
///
/// Dane logowania idą w nagłówku (w
/// przeglądarce, która nagłówków nie przyjmie, w adresie) i tylko do serwera, także po
/// przekierowaniu.
class MessageMediaPlayer extends StatefulWidget {
  const MessageMediaPlayer({
    required this.media,
    required this.link,
    required this.title,
    required this.video,
    this.factory,
    this.secret,
    this.mimeType,
    this.firstFrame = true,
    super.key,
  });

  final AccountMedia media;
  final String link;
  final String title;
  final bool video;

  /// Klucz pliku szyfrowanego end-to-end: odtwarzacz dostaje plik odszyfrowany (adres na
  /// serwerze to szyfrogram), typ z [mimeType].
  final E2eSecretLoader? secret;
  final String? mimeType;

  /// Odtwarzacz; domyślnie [mediaPlaybackFactory].
  final MediaPlaybackFactory? factory;

  /// Czy wideo wczytuje pierwszą klatkę bez dotknięcia (MED-11); bez tego czeka na
  /// „Odtwórz”.
  final bool firstFrame;

  /// Czy na tej platformie są odtwarzacze.
  static bool get available => mediaPlaybackFactory != null;

  @override
  State<MessageMediaPlayer> createState() => _MessageMediaPlayerState();
}

class _MessageMediaPlayerState extends State<MessageMediaPlayer> {
  /// Odtwarzacz, który właśnie gra: następny go wstrzymuje.
  static _MessageMediaPlayerState? _current;

  /// Kafelek z żywym odtwarzaczem wideo w trybie klatek ([_stills]): następny go zwalnia.
  static _MessageMediaPlayerState? _live;

  /// Podgląd filmu z nieruchomej klatki zamiast żywego odtwarzacza.
  late final bool _stills = widget.video && videoFrameGrabber != null;

  /// Klatka filmu, dopóki nie ma odtwarzacza.
  VideoFrame? _frame;
  VideoFrameRequest? _frameRequest;

  /// Prędkość wybrana przed utworzeniem odtwarzacza albo ta, z którą film stanął, gdy inny
  /// wziął wspólny odtwarzacz.
  double _rate = 1;

  /// Miejsce, w którym film stanął, gdy inny wziął wspólny odtwarzacz (albo wybrane paskiem
  /// pod klatką): kolejne otwarcie zaczyna tu.
  Duration _resumeAt = Duration.zero;

  MediaPlayback? _playback;

  /// Trwające otwieranie pliku (np. pierwsza klatka), na które czeka „Odtwórz”.
  Future<void>? _opening;

  /// Odszyfrowany plik w odtwarzaczu; usuwany razem z nim.
  DecryptedMedia? _decrypted;

  /// Adres z [mediaSourceRelay]; zwalniany razem z odtwarzaczem.
  Uri? _relayedSource;

  Timer? _preload;

  /// Przycisk pełnego ekranu: po kliknięciu myszą fokus wraca na niego, a nie na inną
  /// wiadomość, więc oś nie przewija się po zamknięciu pełnego ekranu.
  final _screenButton = FocusNode();

  /// Krok przewijania strzałkami.
  static const _seekStep = Duration(seconds: 5);

  /// Tyle kafelek musi stać na ekranie, zanim wideo wczyta pierwszą klatkę: szybkie
  /// przewijanie nie otwiera odtwarzacza dla każdego mijanego filmu.
  static const _preloadDelay = Duration(milliseconds: 300);

  /// Klucz klatki: adres pliku bez tokenu.
  String? get _frameKey => switch (widget.media.urls.file(widget.link)) {
    final url? => ServerMediaUrls.cacheKey(url),
    null => null,
  };

  VideoFrames get _frames => VideoFrames.of(widget.media);

  @override
  void initState() {
    super.initState();
    if (_stills) {
      if (_frameKey case final key?) _frame = _frames.peek(key);
      if (_frame != null) return;
    }
    if (widget.video && widget.secret == null && widget.firstFrame) {
      _preload = Timer(_preloadDelay, _firstFrame);
    }
  }

  @override
  void didUpdateWidget(MessageMediaPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Zgoda cofnięta (np. sieć komórkowa): prośba czekająca w kolejce nie pobiera pliku.
    if (oldWidget.firstFrame && !widget.firstFrame) {
      _preload?.cancel();
      _frameRequest?.cancel();
    }
    // Zgoda przyszła później (np. po przejściu na Wi‑Fi).
    if (widget.video &&
        widget.secret == null &&
        widget.firstFrame &&
        !oldWidget.firstFrame &&
        !(_preload?.isActive ?? false) &&
        _playback == null &&
        _frame == null) {
      _preload = Timer(_preloadDelay, _firstFrame);
    }
  }

  void _firstFrame() {
    if (!mounted || _playback != null || !widget.firstFrame) return;
    if (Scrollable.recommendDeferredLoadingForContext(context)) {
      _preload = Timer(_preloadDelay, _firstFrame);
      return;
    }
    if (!_stills) {
      unawaited(_open(play: false));
      return;
    }
    final key = _frameKey;
    final url = widget.media.urls.file(widget.link);
    if (key == null || url == null || _frame != null) return;
    final request = _frameRequest = VideoFrameRequest();
    unawaited(
      _frames
          .load(
            key,
            request: request,
            source: () async {
              if (!mounted) return null;
              try {
                final (source, headers) = await _source(url, frame: true);
                return (
                  url: source,
                  headers: headers,
                  release: source.isScheme('file')
                      ? null
                      : () => mediaSourceRelease?.call(source),
                );
              } on Object catch (error) {
                debugPrint('Klatka filmu: ${error.runtimeType}');
                return null;
              }
            },
          )
          .then(_showFrame),
    );
  }

  void _showFrame(VideoFrame? frame) {
    if (frame != null && mounted && _frame == null) {
      setState(() => _frame = frame);
    }
  }

  @override
  void dispose() {
    _preload?.cancel();
    _frameRequest?.cancel();
    _screenButton.dispose();
    if (_current == this) _current = null;
    if (_live == this) _live = null;
    if (_relayedSource case final source?) mediaSourceRelease?.call(source);
    unawaited(_closePlayback(_playback, _decrypted));
    super.dispose();
  }

  /// Zwalnia odtwarzacz i odszyfrowany plik. Film szyfrowany bez klatki dostaje ją wcześniej
  /// z odszyfrowanego pliku, tylko w pamięci (na dysk nie trafia nic jawnego poza plikiem
  /// tymczasowym odtwarzacza, który zaraz znika). Tylko gdy chwytacz jest wolny: klatka
  /// innego filmu trwa do kilkudziesięciu sekund, a jawny plik nie może tyle czekać.
  Future<void> _closePlayback(
    MediaPlayback? playback,
    DecryptedMedia? decrypted,
  ) async {
    await playback?.dispose();
    if (decrypted == null) return;
    try {
      final key = _frameKey;
      if (_stills && _frame == null && key != null && !_frames.busy) {
        _showFrame(
          await _frames.load(
            key,
            persist: false,
            source: () async => (
              url: decrypted.uri,
              headers: const <String, String>{},
              release: null,
            ),
          ),
        );
      }
    } finally {
      await decrypted.dispose();
    }
  }

  /// Kolejny odtwarzacz wideo zwalnia ten: kafelek wraca do klatki.
  void _release() {
    if (_live == this) _live = null;
    if (_current == this) _current = null;
    final playback = _playback;
    final decrypted = _decrypted;
    // Ponowne „Odtwórz” wraca w to samo miejsce, z tą samą prędkością.
    if (playback?.status.value case final status?
        when status.duration > Duration.zero) {
      _rate = status.rate;
      _resumeAt = status.position < status.duration
          ? status.position
          : Duration.zero;
    }
    if (_relayedSource case final source?) mediaSourceRelease?.call(source);
    _relayedSource = null;
    _decrypted = null;
    _opening = null;
    if (mounted) setState(() => _playback = null);
    unawaited(_closePlayback(playback, decrypted));
  }

  Future<void> _toggle() async {
    _preload?.cancel();
    final existing = _playback;
    if (existing != null && existing.status.value.playing) {
      await existing.pause();
      return;
    }
    final previous = _current;
    // Poprzedni film z klatką i tak zwolni otwarcie tego ([_live]).
    final released = _stills && existing == null && previous == _live;
    if (previous != null && previous != this && !released) {
      unawaited(previous._playback?.pause());
    }
    _current = this;
    if (existing != null) {
      await _opening;
      await existing.play();
      return;
    }
    await _open(play: true);
  }

  Future<void> _open({required bool play}) =>
      _opening = _openPlayback(play: play);

  Future<void> _openPlayback({required bool play}) async {
    final create = widget.factory ?? mediaPlaybackFactory;
    final url = widget.media.urls.file(widget.link);
    if (create == null || url == null) return;
    if (_stills) {
      final live = _live;
      if (live != null && live != this) live._release();
      _live = this;
    }
    final playback = create(video: widget.video);
    setState(() {
      _playback = playback;
      if (_relayFailed) {
        _relayFailed = false;
        _error = null;
      }
    });
    // Kafelek zniknął albo inny film wziął odtwarzacz ([_release]), gdy plik się
    // przygotowywał: plik i adres nie mają już właściciela.
    bool gone() => !mounted || _playback != playback;
    final (Uri, Map<String, String>) source;
    if (widget.secret case final secret?) {
      final decrypted = await _decrypt(url, secret);
      if (decrypted == null) {
        if (gone()) return;
        setState(() => _playback = null);
        unawaited(playback.dispose());
        return;
      }
      if (gone()) {
        unawaited(decrypted.dispose());
        return;
      }
      _decrypted = decrypted;
      source = (decrypted.uri, const <String, String>{});
    } else {
      try {
        source = await _source(url);
      } on Object catch (error) {
        if (gone()) return;
        // Lokalny pośrednik nie wstał: bez niego odtwarzacz łączyłby się z serwerem sam,
        // z pominięciem zasad certyfikatów, więc pliku nie otwieramy.
        debugPrint('Pośrednik odtwarzacza: ${error.runtimeType}');
        unawaited(playback.dispose());
        setState(() {
          _playback = null;
          _relayFailed = true;
          _error = context.l10n.mediaRelayFailed;
        });
        return;
      }
      if (gone()) {
        mediaSourceRelease?.call(source.$1);
        return;
      }
      _relayedSource = source.$1;
    }
    await playback.open(source.$1, headers: source.$2, play: play);
    if (_rate != 1) await playback.setRate(_rate);
    if (_resumeAt > Duration.zero) await _seekWhenLoaded(playback, _resumeAt);
  }

  /// Odtwarzacz otwarty (do pełnego ekranu albo przewinięcia z klatki), gdy jeszcze go nie
  /// ma.
  Future<MediaPlayback?> _ensurePlayback() async {
    if (_playback == null) await _open(play: false);
    await _opening;
    return mounted ? _playback : null;
  }

  /// Przewinięcie paskiem pod klatką: odtwarzacz zatrzymany w tym miejscu.
  Future<void> _seekFromFrame(Duration position) async {
    _resumeAt = position;
    await _ensurePlayback();
  }

  /// Przewija [playback], gdy plik się wczyta (wcześniej mpv nie przewija).
  Future<void> _seekWhenLoaded(
    MediaPlayback playback,
    Duration position,
  ) async {
    final status = playback.status;
    if (status.value.duration <= Duration.zero && !status.value.failed) {
      final loaded = Completer<void>();
      void check() {
        final value = status.value;
        if ((value.duration > Duration.zero || value.failed) &&
            !loaded.isCompleted) {
          loaded.complete();
        }
      }

      status.addListener(check);
      try {
        await loaded.future.timeout(_loadTimeout, onTimeout: () {});
      } finally {
        status.removeListener(check);
      }
    }
    if (!mounted || _playback != playback) return;
    await playback.seek(position);
  }

  /// Tyle przewinięcie z klatki czeka na wczytanie pliku.
  static const _loadTimeout = Duration(seconds: 10);

  Future<void> _seekBy(Duration step) async {
    final playback = _playback;
    if (playback == null) return;
    final status = playback.status.value;
    if (status.duration <= Duration.zero) return;
    final target = status.position + step;
    await playback.seek(
      target < Duration.zero
          ? Duration.zero
          : target > status.duration
          ? status.duration
          : target,
    );
  }

  Future<void> _fullScreen() async {
    final playback = _stills ? await _ensurePlayback() : _playback;
    if (playback == null || !mounted) return;
    final focus = FocusManager.instance.primaryFocus?.context;
    if (focus?.findAncestorStateOfType<_MessageMediaPlayerState>() != this) {
      _screenButton.requestFocus();
    }
    setWindowFullScreen(fullScreen: true);
    try {
      await Navigator.of(context, rootNavigator: true).push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => _FullScreenVideo(
            playback: playback,
            title: widget.title,
            onToggle: _toggle,
            onSeekBy: _seekBy,
          ),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        ),
      );
    } finally {
      setWindowFullScreen(fullScreen: false);
    }
  }

  /// Klawisze odtwarzacza, gdy fokus jest w nim (strzałki suwaka obsługuje suwak).
  Map<ShortcutActivator, VoidCallback> get _keys => {
    const SingleActivator(LogicalKeyboardKey.keyK): () => unawaited(_toggle()),
    const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
        unawaited(_seekBy(-_seekStep)),
    const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
        unawaited(_seekBy(_seekStep)),
    if (widget.video)
      const SingleActivator(LogicalKeyboardKey.keyF): () =>
          unawaited(_fullScreen()),
  };

  /// Pobiera i odszyfrowuje plik; błąd pokazuje pod odtwarzaczem i zwraca null.
  Future<DecryptedMedia?> _decrypt(Uri url, E2eSecretLoader secret) async {
    setState(() {
      _error = null;
      _decrypting = true;
    });
    try {
      // Bez klucza pliku (załącznik bez `encryption`) nie ma czego odszyfrować.
      final key = await secret();
      if (key != null) {
        return await openDecryptedMedia(
          widget.media,
          url,
          key,
          mimeType: widget.mimeType,
        );
      }
      if (mounted) setState(() => _error = context.l10n.e2eFileUnavailable);
      return null;
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _error =
              e2eFileErrorText(context.l10n, error) ??
              context.l10n.e2eFileUnavailable,
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _decrypting = false);
    }
  }

  /// Błąd odszyfrowania pliku albo startu pośrednika odtwarzacza.
  String? _error;

  /// Pośrednik odtwarzacza nie wstał: pod błędem przycisk „Spróbuj ponownie”.
  bool _relayFailed = false;

  /// Plik szyfrowany pobiera się i odszyfrowuje przed odtworzeniem.
  bool _decrypting = false;

  /// Adres i nagłówki dla odtwarzacza. Poza przeglądarką odtwarzacz sam idzie za
  /// przekierowaniami i wysyła nagłówki do każdego hosta (np. podpisany adres S3), więc
  /// przekierowania przechodzi wcześniej klient plików konta, a ciasteczko sesji dostaje
  /// tylko serwer docelowy. Plik niedostępny: bez ciasteczka (odtwarzacz pokaże błąd), a dla
  /// klatki (`frame` w [_source]) przy błędzie, który może minąć, wyjątek: brak sieci nie
  /// może zostać zapamiętany jako plik bez klatki.
  static Future<(Uri, Map<String, String>)> _relayed(
    Uri url,
    Map<String, String> headers,
  ) async => await mediaSourceRelay?.call(url, headers) ?? (url, headers);

  Future<(Uri, Map<String, String>)> _source(
    Uri url, {
    bool frame = false,
  }) async {
    final media = widget.media;
    final urls = media.urls;
    final session = media.session;
    if (kIsWeb) {
      return (urls.withCredentials(url, session), const <String, String>{});
    }
    // Kopia z archiwum (ARC-03): plik mógł już zniknąć z serwera.
    if (media.kept?.path(ServerMediaUrls.cacheKey(url)) case final path?) {
      return (Uri.file(path), const <String, String>{});
    }
    // Potrzebny tylko adres po przekierowaniach: przerwanie zamyka połączenie (samo
    // anulowanie subskrypcji treści w dio pobierałoby dalej cały plik).
    final cancel = RcCancelToken();
    try {
      final response = await media.client.open(url, cancel: cancel);
      cancel.cancel();
      final target = response.url ?? url;
      return await _relayed(target, {
        if (urls.isTrusted(target))
          'Cookie': 'rc_uid=${session.userId}; rc_token=${session.authToken}',
      });
    } on RcException catch (error) {
      // Brak sieci, limit żądań, sesja albo błąd serwera mogą minąć: klatka później.
      final gone = error is RcApiException && (error.statusCode ?? 0) < 500;
      if (frame && !gone) rethrow;
      return _relayed(url, const <String, String>{});
    }
  }

  @override
  Widget build(BuildContext context) {
    final playback = _playback;
    final error = _error;
    final frame = playback == null ? _frame : null;
    Widget controls = frame != null
        ? _Controls(
            status: PlaybackStatus(
              loading: _decrypting,
              position: _resumeAt,
              duration: frame.duration,
              rate: _rate,
            ),
            title: widget.title,
            onToggle: _toggle,
            onSeek: _seekFromFrame,
            onRate: () async => setState(() => _rate = nextPlaybackRate(_rate)),
            onFullScreen: _fullScreen,
            fullScreenFocus: _screenButton,
          )
        : playback == null || _decrypting
        ? _Controls(
            status: PlaybackStatus(loading: _decrypting),
            title: widget.title,
            onToggle: _toggle,
          )
        : ValueListenableBuilder(
            valueListenable: playback.status,
            builder: (context, status, _) => _Controls(
              status: status,
              title: widget.title,
              onToggle: _toggle,
              onSeek: playback.seek,
              onRate: () => playback.setRate(nextPlaybackRate(status.rate)),
              onFullScreen: widget.video ? _fullScreen : null,
              fullScreenFocus: _screenButton,
            ),
          );
    if (error != null) {
      final t = RcTypography.of(context);
      controls = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          controls,
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              error,
              style: t.c1.copyWith(color: RcColors.of(context).fontDanger),
            ),
          ),
          if (_relayFailed)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RcButton(
                variant: RcButtonVariant.secondary,
                size: RcButtonSize.small,
                onPressed: () => unawaited(_toggle()),
                child: Text(context.l10n.retry),
              ),
            ),
        ],
      );
    }
    if (!widget.video) {
      return _Keys(
        bindings: _keys,
        child: _Frame(child: controls),
      );
    }
    final m = RcMetrics.of(context);
    final c = RcColors.of(context);
    final placeholder = ColoredBox(
      color: c.surfaceNeutral,
      child: Center(
        child: Icon(
          RcIcons.video,
          size: m.filePreviewIcon,
          color: c.fontSecondaryInfo,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, m.attachmentImageMaxWidth);
        return _Keys(
          bindings: _keys,
          child: SizedBox(
            width: width,
            child: _Frame(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: m.spacing(4),
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(m.radiusMedium),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: frame != null && frame.image.isNotEmpty
                          ? ColoredBox(
                              color: c.fontPureBlack,
                              child: Image.memory(
                                frame.image,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                                excludeFromSemantics: true,
                                // Uszkodzona klatka z pamięci podręcznej.
                                errorBuilder: (context, _, _) => placeholder,
                              ),
                            )
                          : playback == null
                          ? placeholder
                          : ExcludeSemantics(child: playback.video(context)),
                    ),
                  ),
                  controls,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Film na cały ekran (także okno aplikacji na komputerze): obraz i sterowanie pod nim.
/// Spacja i K odtwarzają i wstrzymują, strzałki w bok przewijają, F i Esc wracają.
class _FullScreenVideo extends StatelessWidget {
  const _FullScreenVideo({
    required this.playback,
    required this.title,
    required this.onToggle,
    required this.onSeekBy,
  });

  final MediaPlayback playback;
  final String title;
  final Future<void> Function() onToggle;
  final Future<void> Function(Duration step) onSeekBy;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    void close() => Navigator.of(context).pop();
    const step = _MessageMediaPlayerState._seekStep;
    return _Keys(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () =>
            unawaited(onToggle()),
        const SingleActivator(LogicalKeyboardKey.keyK): () =>
            unawaited(onToggle()),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            unawaited(onSeekBy(-step)),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            unawaited(onSeekBy(step)),
        const SingleActivator(LogicalKeyboardKey.keyF): close,
        const SingleActivator(LogicalKeyboardKey.escape): close,
      },
      child: Focus(
        autofocus: true,
        // Suwak potrzebuje `Material` (trasa jest poza ekranem pokoju).
        child: Material(
          color: c.fontPureBlack,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Semantics(
                    label: title,
                    child: ExcludeSemantics(child: playback.video(context)),
                  ),
                ),
                ColoredBox(
                  color: c.surfaceLight,
                  child: Padding(
                    padding: EdgeInsets.all(m.spacing(4)),
                    child: ValueListenableBuilder(
                      valueListenable: playback.status,
                      builder: (context, status, _) => _Controls(
                        status: status,
                        title: title,
                        onToggle: onToggle,
                        onSeek: playback.seek,
                        onRate: () =>
                            playback.setRate(nextPlaybackRate(status.rate)),
                        onExitFullScreen: close,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return Container(
      constraints: BoxConstraints(maxWidth: m.attachmentImageMaxWidth),
      padding: EdgeInsets.all(m.spacing(4)),
      decoration: BoxDecoration(
        color: c.surfaceTint,
        borderRadius: BorderRadius.circular(m.radiusMedium),
        border: Border.all(color: c.strokeExtraLight, width: m.borderDefault),
      ),
      child: child,
    );
  }
}

/// Wiersz sterowania: przycisk, czas, pasek, długość i prędkość (`AudioPlayer` fuselage).
class _Controls extends StatelessWidget {
  const _Controls({
    required this.status,
    required this.title,
    required this.onToggle,
    this.onSeek,
    this.onRate,
    this.onFullScreen,
    this.onExitFullScreen,
    this.fullScreenFocus,
  });

  final PlaybackStatus status;
  final String title;
  final Future<void> Function() onToggle;
  final Future<void> Function(Duration position)? onSeek;
  final Future<void> Function()? onRate;
  final Future<void> Function()? onFullScreen;
  final VoidCallback? onExitFullScreen;
  final FocusNode? fullScreenFocus;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    final time = t.c1.copyWith(
      color: c.fontSecondaryInfo,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final total = status.duration.inMilliseconds;
    final position = math.min(status.position.inMilliseconds, total);
    final seek = onSeek;
    final rate = NumberFormat('0.##', l10n.localeName).format(status.rate);
    if (status.failed) {
      return Padding(
        padding: EdgeInsets.all(m.spacing(4)),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            l10n.mediaFailed,
            style: t.c1.copyWith(color: c.fontDanger),
          ),
        ),
      );
    }
    final button = RcIconButton(
      icon: status.playing ? RcIcons.pause : RcIcons.play,
      semanticLabel: status.playing
          ? l10n.mediaPause(title)
          : l10n.mediaPlay(title),
      onPressed: () => unawaited(onToggle()),
    );
    final slider = Expanded(
      child: SliderTheme(
        data: SliderThemeData(
          activeTrackColor: c.strokeHighlight,
          inactiveTrackColor: c.strokeLight,
          thumbColor: c.strokeHighlight,
          overlayColor: c.surfaceHover,
          trackHeight: m.borderLarge,
        ),
        child: Semantics(
          label: l10n.mediaPosition,
          child: Slider(
            value: total <= 0 ? 0 : position.toDouble(),
            max: total <= 0 ? 1 : total.toDouble(),
            semanticFormatterCallback: (_) =>
                '${playbackTimeText(status.position)} / '
                '${playbackTimeText(status.duration)}',
            onChanged: seek == null || total <= 0
                ? null
                : (value) =>
                      unawaited(seek(Duration(milliseconds: value.round()))),
          ),
        ),
      ),
    );
    final speed = Semantics(
      button: true,
      label: l10n.mediaSpeed('${rate}x'),
      excludeSemantics: true,
      child: RcButton(
        variant: RcButtonVariant.secondary,
        size: RcButtonSize.small,
        onPressed: onRate == null ? null : () => unawaited(onRate!()),
        child: Text('${rate}x'),
      ),
    );
    final fullScreen = onFullScreen;
    final exit = onExitFullScreen;
    final screen = exit != null
        ? RcIconButton(
            icon: RcIcons.arrowCollapse,
            semanticLabel: l10n.mediaExitFullScreen,
            onPressed: exit,
          )
        : fullScreen != null
        ? RcIconButton(
            icon: RcIcons.arrowExpand,
            semanticLabel: l10n.mediaFullScreen,
            focusNode: fullScreenFocus,
            onPressed: () => unawaited(fullScreen()),
          )
        : null;
    final positionText = Text(playbackTimeText(status.position), style: time);
    // Film krótszy niż sekunda nie ma długości 0:00 (jak plik bez metadanych).
    final duration = status.duration > Duration.zero
        ? Duration(seconds: math.max(1, status.duration.inSeconds))
        : Duration.zero;
    final durationText = Text(playbackTimeText(duration), style: time);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Wąsko albo w dużym tekście: czasy i prędkość pod paskiem (jeden wiersz potrzebuje
        // mniej więcej połowy szerokości obrazu w wiadomości).
        final wide =
            MediaQuery.textScalerOf(context)
                .scale(m.attachmentImageMaxWidth / 2) <=
            constraints.maxWidth;
        if (wide) {
          return Row(
            spacing: m.spacing(4),
            children: [
              button,
              positionText,
              slider,
              durationText,
              speed,
              ?screen,
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(spacing: m.spacing(4), children: [button, slider]),
            Row(
              spacing: m.spacing(4),
              children: [
                positionText,
                Text('/', style: time),
                durationText,
                const Spacer(),
                speed,
                ?screen,
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Skróty klawiszowe dla fokusu w [child], bez własnego węzła czytnika ekranu
/// (`CallbackShortcuts` dokłada węzeł, który scala sterowanie w jedną etykietę).
class _Keys extends StatelessWidget {
  const _Keys({required this.bindings, required this.child});

  final Map<ShortcutActivator, VoidCallback> bindings;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: (node, event) {
      for (final MapEntry(key: activator, value: action) in bindings.entries) {
        if (activator.accepts(event, HardwareKeyboard.instance)) {
          action();
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    },
    child: child,
  );
}
