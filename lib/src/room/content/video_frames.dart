import 'dart:async';
import 'dart:math' as math;

import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/media_cache.dart';
import 'package:flutter/foundation.dart';

/// Nieruchoma klatka filmu (obraz PNG albo JPEG) i jego długość: podgląd filmu na osi bez
/// żywego odtwarzacza. Pusty [image]: obrazu nie dało się zrobić, ale długość jest znana.
@immutable
final class VideoFrame {
  const VideoFrame({required this.image, required this.duration});

  final Uint8List image;
  final Duration duration;
}

/// Plik, z którego [VideoFrameGrabber] robi klatkę: adres dla odtwarzacza (lokalny pośrednik
/// albo plik) z nagłówkami i zwolnienie po zrobieniu klatki.
typedef VideoFrameSource = ({
  Uri url,
  Map<String, String> headers,
  void Function()? release,
});

/// Robi klatkę z pliku. W aplikacji jeden wspólny odtwarzacz mpv bez wyjścia obrazu i bez
/// tekstury (`kit_frame_grabber.dart`), w testach atrapa.
abstract interface class VideoFrameGrabber {
  /// Pierwsza klatka [url] albo null, gdy się nie da (kodek, uszkodzony plik). Błąd, gdy
  /// może się udać później (np. limit czasu): taki plik nie jest pamiętany jako bez klatki.
  /// Wywołania przychodzą po kolei ([VideoFrames]).
  Future<VideoFrame?> grab(Uri url, Map<String, String> headers);
}

/// Wspólny chwytacz klatek tej platformy; null (web, brak libmpv, testy): podglądem filmu jest
/// żywy odtwarzacz zatrzymany na pierwszej klatce, jak wcześniej. Ustawia go
/// `initMediaPlayback`.
VideoFrameGrabber? videoFrameGrabber;

/// Prośba o klatkę; [cancel], gdy kafelek zniknął z ekranu: prośba czekająca w kolejce jest
/// wtedy pomijana.
final class VideoFrameRequest {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

/// Klatki filmów jednego konta: w pamięci (z limitem bajtów, najdawniej używane wypadają)
/// i w pamięci podręcznej konta na dysku ([MediaCache], z jej limitem; znika przy
/// wylogowaniu razem z resztą plików konta). Klatki, których nie wolno zapisać jawnie (film
/// szyfrowany end-to-end), są tylko w pamięci.
///
/// Klatki robi jeden chwytacz po kolei, dla wszystkich kont ([_queues]): prośba kafelka, który
/// zniknął, zanim przyszła jego kolej, nie otwiera pliku. Pliki bez klatki są pamiętane przez
/// [retryFailedAfter] (sieć albo serwer mogły zawieść chwilowo).
final class VideoFrames {
  VideoFrames(
    this._cache, {
    this.maxMemoryBytes = 8 * 1024 * 1024,
    this.maxFailures = 500,
    this.retryFailedAfter = const Duration(minutes: 10),
    this._grabber,
  });

  static final _byAccount = Expando<VideoFrames>('klatki filmów');

  /// Klatki konta [media]; znikają z pamięci razem z nim (wylogowanie, zamknięcie konta).
  static VideoFrames of(AccountMedia media) =>
      _byAccount[media] ??= VideoFrames(media.cache);

  final MediaCache _cache;
  final int maxMemoryBytes;

  /// Tyle plików bez klatki pamięta, żeby nie próbować ich znowu przy każdym pokazaniu.
  final int maxFailures;
  final Duration retryFailedAfter;

  /// Null: [videoFrameGrabber].
  final VideoFrameGrabber? _grabber;

  final _memory = <String, VideoFrame>{};
  int _memoryBytes = 0;

  /// Pliki bez klatki i kiedy się nie udało.
  final _failed = <String, DateTime>{};

  /// Kolejka każdego chwytacza: jedna klatka naraz (w aplikacji jeden chwytacz).
  static final _queues = Expando<_FrameQueue>('kolejka klatek');

  /// Bajty klatek w pamięci.
  @visibleForTesting
  int get memoryBytes => _memoryBytes;

  static const _prefix = 'video-frame:';
  static const _durationParam = 'duration-ms=';

  /// Klatka z pamięci (bez czekania, np. przy ponownym wejściu do pokoju).
  VideoFrame? peek(String key) {
    final frame = _memory.remove(key);
    if (frame != null) _memory[key] = frame;
    return frame;
  }

  /// Czy chwytacz robi teraz klatkę albo ma prośby w kolejce.
  bool get busy => switch (_grabber ?? videoFrameGrabber) {
    final grabber? => _queues[grabber]?.busy ?? false,
    null => false,
  };

  /// Czy z pliku [key] nie dało się zrobić klatki (niedawno).
  bool hasFailed(String key) => switch (_failed[key]) {
    final at? => DateTime.now().difference(at) < retryFailedAfter,
    null => false,
  };

  /// Klatka pliku [key] (klucz pamięci podręcznej adresu, bez tokenu): z pamięci, z dysku,
  /// a na końcu z chwytacza, gdy przyjdzie kolej ([source] daje wtedy adres pliku). Null,
  /// gdy się nie dało albo [request] przerwano. Bez [persist] klatka nie trafia na dysk
  /// i nie jest z niego czytana.
  Future<VideoFrame?> load(
    String key, {
    required Future<VideoFrameSource?> Function() source,
    bool persist = true,
    VideoFrameRequest? request,
  }) async {
    if (peek(key) case final known?) return known;
    if (hasFailed(key)) return null;
    if (persist) {
      final cached = _decode(await _cache.read('$_prefix$key'));
      if (cached != null) {
        _remember(key, cached);
        return cached;
      }
    }
    final grabber = _grabber ?? videoFrameGrabber;
    if (grabber == null || (request?.isCancelled ?? false)) return null;
    final queue = _queues[grabber] ??= _FrameQueue();
    return queue.run(() async {
      if (request?.isCancelled ?? false) return null;
      try {
        return await _grab(key, grabber, source, persist);
      } on Object catch (error) {
        debugPrint('Klatka filmu: ${error.runtimeType}');
        return null;
      }
    });
  }

  Future<VideoFrame?> _grab(
    String key,
    VideoFrameGrabber grabber,
    Future<VideoFrameSource?> Function() source,
    bool persist,
  ) async {
    // Ten sam plik mógł przyjść wcześniej w kolejce (np. przekazana wiadomość).
    if (peek(key) case final known?) return known;
    if (hasFailed(key)) return null;
    final file = await source();
    if (file == null) return null;
    final VideoFrame? frame;
    try {
      frame = await grabber.grab(file.url, file.headers);
    } finally {
      file.release?.call();
    }
    if (frame == null ||
        (frame.image.isEmpty && frame.duration <= Duration.zero)) {
      _failed.remove(key);
      _failed[key] = DateTime.now();
      if (_failed.length > maxFailures) _failed.remove(_failed.keys.first);
      return null;
    }
    _failed.remove(key);
    _remember(key, frame);
    // Sama długość tylko w pamięci: po ponownym uruchomieniu chwytacz spróbuje jeszcze raz.
    if (persist && frame.image.isNotEmpty) {
      unawaited(
        _cache.write(
          '$_prefix$key',
          CachedMedia(
            frame.image,
            contentType:
                '${_imageType(frame.image)};'
                '$_durationParam${frame.duration.inMilliseconds}',
          ),
        ),
      );
    }
    return frame;
  }

  /// Bajty klatki w pamięci; klatka bez obrazu też coś kosztuje, więc też wypada.
  static int _cost(VideoFrame frame) => math.max(frame.image.length, 64);

  void _remember(String key, VideoFrame frame) {
    if (_cost(frame) > maxMemoryBytes) return;
    if (_memory.remove(key) case final old?) _memoryBytes -= _cost(old);
    _memory[key] = frame;
    _memoryBytes += _cost(frame);
    while (_memoryBytes > maxMemoryBytes && _memory.isNotEmpty) {
      final oldest = _memory.keys.first;
      _memoryBytes -= _cost(_memory.remove(oldest)!);
    }
  }

  static const _png = [0x89, 0x50, 0x4E, 0x47];
  static const _jpeg = [0xFF, 0xD8, 0xFF];

  static bool _starts(Uint8List bytes, List<int> magic) =>
      bytes.length > magic.length &&
      listEquals(bytes.sublist(0, magic.length), magic);

  static String _imageType(Uint8List image) =>
      _starts(image, _png) ? 'image/png' : 'image/jpeg';

  static VideoFrame? _decode(CachedMedia? cached) {
    if (cached == null || cached.isNoPhoto) return null;
    // Plik uszkodzony (inny początek niż PNG albo JPEG): klatka powstaje od nowa.
    if (!_starts(cached.bytes, _png) && !_starts(cached.bytes, _jpeg)) {
      return null;
    }
    final type = cached.contentType ?? '';
    final at = type.indexOf(_durationParam);
    final millis = at < 0
        ? null
        : int.tryParse(type.substring(at + _durationParam.length));
    return VideoFrame(
      image: cached.bytes,
      duration: Duration(milliseconds: millis ?? 0),
    );
  }
}

/// Zadania po kolei, jedno naraz.
final class _FrameQueue {
  final _pending = <(Future<VideoFrame?> Function(), Completer<VideoFrame?>)>[];
  bool _running = false;

  bool get busy => _running || _pending.isNotEmpty;

  Future<VideoFrame?> run(Future<VideoFrame?> Function() job) {
    final done = Completer<VideoFrame?>();
    _pending.add((job, done));
    if (!_running) unawaited(_drain());
    return done.future;
  }

  Future<void> _drain() async {
    _running = true;
    try {
      while (_pending.isNotEmpty) {
        final (job, done) = _pending.removeAt(0);
        done.complete(await job());
      }
    } finally {
      _running = false;
    }
  }
}
