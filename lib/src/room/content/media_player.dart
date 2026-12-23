import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/room/content/player_options_stub.dart'
    if (dart.library.io) 'package:flutchat/src/room/content/player_options_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_rest/rc_rest.dart' show ServerMediaUrls;
import 'package:rc_ui/rc_ui.dart';

/// Stan odtwarzania pliku z wiadomości.
@immutable
final class PlaybackStatus {
  const PlaybackStatus({
    this.playing = false,
    this.loading = false,
    this.failed = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.rate = 1,
  });

  final bool playing;

  /// Wczytywanie albo buforowanie.
  final bool loading;
  final bool failed;
  final Duration position;
  final Duration duration;

  /// Prędkość odtwarzania (1 = zwykła).
  final double rate;

  PlaybackStatus copyWith({
    bool? playing,
    bool? loading,
    bool? failed,
    Duration? position,
    Duration? duration,
    double? rate,
  }) => PlaybackStatus(
    playing: playing ?? this.playing,
    loading: loading ?? this.loading,
    failed: failed ?? this.failed,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    rate: rate ?? this.rate,
  );

  @override
  bool operator ==(Object other) =>
      other is PlaybackStatus &&
      other.playing == playing &&
      other.loading == loading &&
      other.failed == failed &&
      other.position == position &&
      other.duration == duration &&
      other.rate == rate;

  @override
  int get hashCode =>
      Object.hash(playing, loading, failed, position, duration, rate);
}

/// Odtwarzacz jednego pliku (w aplikacji media_kit, w testach atrapa).
abstract interface class MediaPlayback {
  ValueListenable<PlaybackStatus> get status;

  /// Otwiera [url] z nagłówkami [headers]; z [play] zaczyna odtwarzać, bez niego
  /// zatrzymuje się na pierwszej klatce.
  Future<void> open(Uri url, {Map<String, String> headers, bool play});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);

  /// Obraz wideo (tylko odtwarzacz utworzony z `video: true`).
  Widget video(BuildContext context);
  Future<void> dispose();
}

typedef MediaPlaybackFactory = MediaPlayback Function({required bool video});

/// Odtwarzacze dostępne na tej platformie; null: pliki dźwięku i wideo są kartami pliku.
/// Ustawia je [initMediaPlayback] (w testach atrapa).
MediaPlaybackFactory? mediaPlaybackFactory;

/// Przygotowuje media_kit; bez biblioteki odtwarzacza (np. brak libmpv na Linuksie)
/// odtwarzacza nie ma, a dźwięk i wideo pokazują się jako pliki do pobrania.
void initMediaPlayback() {
  try {
    MediaKit.ensureInitialized();
    mediaPlaybackFactory = _KitPlayback.new;
  } on Object catch (error) {
    debugPrint('Odtwarzacz niedostępny: ${error.runtimeType}');
  }
}

final class _KitPlayback implements MediaPlayback {
  _KitPlayback({required bool video}) {
    unawaited(configurePlayer(_player));
    _controller = video ? VideoController(_player) : null;
    final stream = _player.stream;
    _subscriptions.addAll([
      stream.playing.listen((v) => _set(_status.value.copyWith(playing: v))),
      stream.buffering.listen((v) => _set(_status.value.copyWith(loading: v))),
      stream.position.listen((v) => _set(_status.value.copyWith(position: v))),
      // Plik z długością się wczytał: wcześniejszy błąd nie był końcem (np. brak
      // urządzenia dźwięku, a mpv gra dalej bez dźwięku).
      stream.duration.listen(
        (v) => _set(
          _status.value.copyWith(
            duration: v,
            failed: v > Duration.zero ? false : null,
          ),
        ),
      ),
      stream.rate.listen((v) => _set(_status.value.copyWith(rate: v))),
      stream.error.listen((_) {
        if (_status.value.duration == Duration.zero) {
          _set(_status.value.copyWith(failed: true, loading: false));
        }
      }),
      stream.completed.listen((done) {
        // Po końcu od początku, gotowy do ponownego odtworzenia.
        if (done) {
          unawaited(_player.pause().then((_) => _player.seek(Duration.zero)));
        }
      }),
    ]);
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
    _set(_status.value.copyWith(loading: true, failed: false));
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
/// odtwarzacz. Dane logowania idą w nagłówku (w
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

  /// Czy na tej platformie są odtwarzacze.
  static bool get available => mediaPlaybackFactory != null;

  @override
  State<MessageMediaPlayer> createState() => _MessageMediaPlayerState();
}

class _MessageMediaPlayerState extends State<MessageMediaPlayer> {
  /// Odtwarzacz, który właśnie gra: następny go wstrzymuje.
  static _MessageMediaPlayerState? _current;

  MediaPlayback? _playback;

  /// Trwające otwieranie pliku (np. pierwsza klatka), na które czeka „Odtwórz”.
  Future<void>? _opening;

  /// Odszyfrowany plik w odtwarzaczu; usuwany razem z nim.
  DecryptedMedia? _decrypted;

  Timer? _preload;

  /// Przycisk pełnego ekranu: po kliknięciu myszą fokus wraca na niego, a nie na inną
  /// wiadomość, więc oś nie przewija się po zamknięciu pełnego ekranu.
  final _screenButton = FocusNode();

  /// Krok przewijania strzałkami.
  static const _seekStep = Duration(seconds: 5);

  /// Tyle kafelek musi stać na ekranie, zanim wideo wczyta pierwszą klatkę: szybkie
  /// przewijanie nie otwiera odtwarzacza dla każdego mijanego filmu.
  static const _preloadDelay = Duration(milliseconds: 300);

  @override
  void initState() {
    super.initState();
    if (widget.video && widget.secret == null) {
      _preload = Timer(_preloadDelay, _firstFrame);
    }
  }

  void _firstFrame() {
    if (!mounted || _playback != null) return;
    if (Scrollable.recommendDeferredLoadingForContext(context)) {
      _preload = Timer(_preloadDelay, _firstFrame);
      return;
    }
    unawaited(_open(play: false));
  }

  @override
  void dispose() {
    _preload?.cancel();
    _screenButton.dispose();
    if (_current == this) _current = null;
    final playback = _playback;
    final decrypted = _decrypted;
    unawaited(() async {
      await playback?.dispose();
      await decrypted?.dispose();
    }());
    super.dispose();
  }

  Future<void> _toggle() async {
    _preload?.cancel();
    final existing = _playback;
    if (existing != null && existing.status.value.playing) {
      await existing.pause();
      return;
    }
    final previous = _current;
    if (previous != null && previous != this) {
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
    final playback = create(video: widget.video);
    setState(() => _playback = playback);
    final (Uri, Map<String, String>) source;
    if (widget.secret case final secret?) {
      final decrypted = await _decrypt(url, secret);
      if (decrypted == null) {
        if (mounted) setState(() => _playback = null);
        unawaited(playback.dispose());
        return;
      }
      if (!mounted) {
        unawaited(decrypted.dispose());
        return;
      }
      _decrypted = decrypted;
      source = (decrypted.uri, const <String, String>{});
    } else {
      source = await _source(url);
    }
    if (!mounted) return;
    await playback.open(source.$1, headers: source.$2, play: play);
  }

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
    final playback = _playback;
    if (playback == null) return;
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

  /// Błąd odszyfrowania pliku do odtworzenia.
  String? _error;

  /// Plik szyfrowany pobiera się i odszyfrowuje przed odtworzeniem.
  bool _decrypting = false;

  /// Adres i nagłówki dla odtwarzacza. Poza przeglądarką odtwarzacz sam idzie za
  /// przekierowaniami i wysyła nagłówki do każdego hosta (np. podpisany adres S3), więc
  /// przekierowania przechodzi wcześniej klient plików konta, a ciasteczko sesji dostaje
  /// tylko serwer docelowy. Plik niedostępny: bez ciasteczka (odtwarzacz pokaże błąd).
  Future<(Uri, Map<String, String>)> _source(Uri url) async {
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
      return (
        target,
        {
          if (urls.isTrusted(target))
            'Cookie': 'rc_uid=${session.userId}; rc_token=${session.authToken}',
        },
      );
    } on RcException {
      return (url, const <String, String>{});
    }
  }

  @override
  Widget build(BuildContext context) {
    final playback = _playback;
    final error = _error;
    Widget controls = playback == null || _decrypting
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
            liveRegion: true,
            child: Text(
              error,
              style: t.c1.copyWith(color: RcColors.of(context).fontDanger),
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
                      child: playback == null
                          ? ColoredBox(
                              color: c.surfaceNeutral,
                              child: Center(
                                child: Icon(
                                  RcIcons.video,
                                  size: m.filePreviewIcon,
                                  color: c.fontSecondaryInfo,
                                ),
                              ),
                            )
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
    final durationText = Text(playbackTimeText(status.duration), style: time);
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
