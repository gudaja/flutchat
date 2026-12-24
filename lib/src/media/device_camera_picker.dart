import 'package:flutchat/src/media/device_camera.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/temp_files.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rc_rest/rc_rest.dart' show safeFileName;

/// [DeviceCamera] na `image_picker`: systemowa aplikacja aparatu i systemowy wybór zdjęć.
///
/// Zdjęcia idą bez zmian (bez skalowania i ponownej kompresji, jak pliki z galerii
/// w oryginale). `requestFullMetadata: false`: na iOS bez pytania o dostęp do całej
/// biblioteki zdjęć (systemowy wybór go nie potrzebuje).
final class ImagePickerCamera implements DeviceCamera {
  ImagePickerCamera({
    ImagePicker? picker,
    this._platform,
    DateTime Function()? clock,
    Future<MediaSource> Function(String path, String name, String? mimeType)?
    adopt,
  }) : _picker = picker ?? ImagePicker(),
       _clock = clock ?? DateTime.now,
       _adopt = adopt ?? _adoptFile;

  static Future<MediaSource> _adoptFile(
    String path,
    String name,
    String? mimeType,
  ) => adoptCapturedFile(path, name: name, mimeType: mimeType);

  final ImagePicker _picker;
  final TargetPlatform? _platform;
  final DateTime Function() _clock;
  final Future<MediaSource> Function(String path, String name, String? mimeType)
  _adopt;

  TargetPlatform get _target => _platform ?? defaultTargetPlatform;

  @override
  bool get supported =>
      (_platform != null || !kIsWeb) &&
      (_target == TargetPlatform.android || _target == TargetPlatform.iOS);

  @override
  Future<List<MediaSource>> capture(CaptureKind kind) async {
    if (!supported) return const [];
    final List<XFile> files;
    try {
      files = switch (kind) {
        CaptureKind.photo => [
          ?await _picker.pickImage(
            source: ImageSource.camera,
            requestFullMetadata: false,
          ),
        ],
        CaptureKind.video => [
          ?await _picker.pickVideo(source: ImageSource.camera),
        ],
        CaptureKind.gallery => await _picker.pickMultipleMedia(
          requestFullMetadata: false,
        ),
      };
    } on PlatformException catch (error) {
      throw switch (error.code) {
        'camera_access_denied' || 'photo_access_denied' => CaptureDenied(kind),
        'no_available_camera' => const CaptureUnavailable(),
        _ => error,
      };
    }
    return _adoptAll(kind, files);
  }

  @override
  Future<List<MediaSource>> recoverLost() async {
    if (!supported || _target != TargetPlatform.android) return const [];
    final LostDataResponse response;
    try {
      response = await _picker.retrieveLostData();
    } on PlatformException catch (error) {
      debugPrint('Aparat: odzyskanie (${error.code})');
      return const [];
    }
    if (response.isEmpty) return const [];
    final files = response.files ?? [?response.file];
    final kind = response.type == RetrieveType.video
        ? CaptureKind.video
        : CaptureKind.photo;
    return _adoptAll(kind, files);
  }

  Future<List<MediaSource>> _adoptAll(
    CaptureKind kind,
    List<XFile> files,
  ) async => [
    for (final file in files)
      await _adopt(
        file.path,
        captureName(kind, file.path, _clock(), file.name),
        file.mimeType,
      ),
  ];
}

/// Nazwa pliku z aparatu jak w telefonie: `IMG_20261224_153000.jpg`, film `VID_….mp4`.
/// Plik z galerii zachowuje swoją nazwę (po oczyszczeniu z katalogów i znaków kierunku).
String captureName(
  CaptureKind kind,
  String path,
  DateTime when, [
  String? original,
]) {
  final dot = path.lastIndexOf('.');
  final slash = path.lastIndexOf(RegExp(r'[/\\]'));
  final extension = dot > slash && dot < path.length - 1
      ? path.substring(dot + 1).toLowerCase()
      : null;
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp =
      '${when.year}${two(when.month)}${two(when.day)}_'
      '${two(when.hour)}${two(when.minute)}${two(when.second)}';
  final video =
      kind == CaptureKind.video ||
      const {'mp4', 'mov', '3gp', 'webm', 'mkv'}.contains(extension);
  if (kind == CaptureKind.gallery && original != null) {
    final kept = safeFileName(original.split(RegExp(r'[/\\]')).last);
    if (kept != null) return kept;
  }
  final prefix = video ? 'VID' : 'IMG';
  return '${prefix}_$stamp.${extension ?? (video ? 'mp4' : 'jpg')}';
}

/// Aparat i galeria tego urządzenia (`image_picker`); poza Androidem i iOS nieobsługiwane.
final DeviceCamera platformCamera = ImagePickerCamera();
