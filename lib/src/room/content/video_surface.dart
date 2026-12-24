import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:rc_ui/rc_ui.dart';

/// Tekstura z obrazem filmu i jej rozmiar w pikselach.
@immutable
final class VideoTexture {
  const VideoTexture({
    required this.id,
    required this.width,
    required this.height,
  });

  final int id;
  final double width;
  final double height;

  @override
  bool operator ==(Object other) =>
      other is VideoTexture &&
      other.id == id &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(id, width, height);
}

/// Tekstury obrazu dla odtwarzaczy, których rdzeń mpv żyje w innym izolacie.
abstract interface class VideoSurfaces {
  /// Tekstura dla rdzenia mpv o uchwycie [handle]. Wywołanie natywne czeka na rdzeń, więc
  /// tylko gdy rdzeń odpowiada.
  Future<VideoSurface> create(int handle);
}

abstract interface class VideoSurface {
  /// Null, dopóki wtyczka nie zgłosi tekstury.
  ValueListenable<VideoTexture?> get texture;

  /// Rozmiar obrazu filmu (dopasowuje teksturę).
  Future<void> setSize(int width, int height);

  /// Zwalnia teksturę. Wywołanie natywne czeka na rdzeń mpv: tylko gdy rdzeń odpowiada.
  Future<void> dispose();
}

/// Tekstury z natywnej wtyczki media_kit_video (Linux) bez jej `VideoController`, który
/// wymaga odtwarzacza w izolacie głównym. Kanał i polecenia jak w `NativeVideoController`.
///
/// Tekstura od początku ma stały rozmiar: bez niego wtyczka przy każdej klatce pyta rdzeń mpv
/// o rozmiar obrazu (`mpv_get_property` na wątku rysowania), co przy rdzeniu, który utknął,
/// zatrzymałoby rysowanie.
final class KitVideoSurfaces implements VideoSurfaces {
  KitVideoSurfaces._() {
    _channel.setMethodCallHandler(_onCall);
  }

  static final instance = KitVideoSurfaces._();

  static const _channel = MethodChannel('com.alexmercerind/media_kit_video');

  /// Rozmiar tekstury przed pierwszą klatką (16:9).
  static const _initialSize = (320, 180);

  /// Największa tekstura; większy film jest zmniejszany z zachowaniem proporcji.
  static const _maxSize = (1920, 1080);

  final _surfaces = <int, _KitSurface>{};

  Future<void> _onCall(MethodCall call) async {
    if (call.method != 'VideoOutput.Resize') return;
    final args = call.arguments as Map<Object?, Object?>;
    final rect = args['rect']! as Map<Object?, Object?>;
    _surfaces[args['handle']! as int]?._texture.value = VideoTexture(
      id: args['id']! as int,
      width: (rect['width']! as num).toDouble(),
      height: (rect['height']! as num).toDouble(),
    );
  }

  @override
  Future<VideoSurface> create(int handle) async {
    final surface = _surfaces[handle] = _KitSurface(this, handle);
    await _channel.invokeMethod<void>('VideoOutputManager.Create', {
      'handle': '$handle',
      'configuration': {
        'width': '${_initialSize.$1}',
        'height': '${_initialSize.$2}',
        'enableHardwareAcceleration': true,
      },
    });
    return surface;
  }
}

/// Rozmiar tekstury dla filmu [width]×[height]: najwyżej [max], te same proporcje.
@visibleForTesting
(int, int) textureSize(int width, int height, (int, int) max) {
  final scale = math.min(1, math.min(max.$1 / width, max.$2 / height));
  return (
    math.max(1, (width * scale).round()),
    math.max(1, (height * scale).round()),
  );
}

final class _KitSurface implements VideoSurface {
  _KitSurface(this._owner, this._handle);

  final KitVideoSurfaces _owner;
  final int _handle;
  final _texture = ValueNotifier<VideoTexture?>(null);
  (int, int)? _size;

  @override
  ValueListenable<VideoTexture?> get texture => _texture;

  @override
  Future<void> setSize(int width, int height) async {
    if (width <= 0 || height <= 0) return;
    final size = textureSize(width, height, KitVideoSurfaces._maxSize);
    if (size == _size) return;
    _size = size;
    await KitVideoSurfaces._channel.invokeMethod<void>(
      'VideoOutputManager.SetSize',
      {'handle': '$_handle', 'width': '${size.$1}', 'height': '${size.$2}'},
    );
  }

  @override
  Future<void> dispose() async {
    _owner._surfaces.remove(_handle);
    await KitVideoSurfaces._channel.invokeMethod<void>(
      'VideoOutputManager.Dispose',
      {'handle': '$_handle'},
    );
  }
}

/// Obraz z [surface] wpasowany w dostępne miejsce, na czarnym tle.
class VideoSurfaceView extends StatelessWidget {
  const VideoSurfaceView({
    required this.surface,
    this.quarterTurns = 0,
    super.key,
  });

  final VideoSurface? surface;

  /// Obrót obrazu z metadanych filmu (zgodnie z ruchem wskazówek zegara).
  final int quarterTurns;

  @override
  Widget build(BuildContext context) {
    final fill = RcColors.of(context).fontPureBlack;
    final surface = this.surface;
    if (surface == null) return ColoredBox(color: fill);
    return ColoredBox(
      color: fill,
      child: ValueListenableBuilder(
        valueListenable: surface.texture,
        builder: (context, texture, _) => texture == null
            ? const SizedBox.expand()
            : Center(
                child: FittedBox(
                  child: RotatedBox(
                    quarterTurns: quarterTurns,
                    child: SizedBox(
                      width: texture.width,
                      height: texture.height,
                      child: Texture(textureId: texture.id),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
