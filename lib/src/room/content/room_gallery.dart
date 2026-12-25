import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/image_preview.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';

/// Strona obrazów pokoju od najnowszego (`channels|groups|im.files` z `typeGroup: image`).
typedef RoomImagesLoader = Future<FilePage> Function(int offset, int count);

/// Id pliku z adresu `/file-upload/<id>/<nazwa>`; null dla innych adresów.
String? uploadFileId(String? link) {
  final segments = Uri.tryParse(link ?? '')?.pathSegments ?? const [];
  final at = segments.indexOf('file-upload');
  return at >= 0 && at + 1 < segments.length ? segments[at + 1] : null;
}

/// Obrazy w podglądzie pełnoekranowym (MED-03), od najstarszego.
///
/// Zaczyna od obrazów otwartej wiadomości. Z [load] szuka otwartego obrazu wśród obrazów
/// pokoju na serwerze (strony od najnowszego) i od tej chwili strzałki chodzą po całym
/// pokoju; starsze strony wczytuje, gdy dojdzie się do początku. Bez [load] albo gdy obrazu
/// nie ma na serwerze (np. adres spoza serwera), zostają obrazy wiadomości.
class RoomGallery extends ChangeNotifier {
  RoomGallery({
    required List<GalleryImage> images,
    required int index,
    this.load,
    this.toImage,
    this.pageSize = 50,
    this.maxSearchPages = 20,
  }) : _images = images,
       _index = images.isEmpty ? 0 : index.clamp(0, images.length - 1);

  final RoomImagesLoader? load;

  /// Obraz z pliku pokoju (miniatura i oryginał z konta).
  final GalleryImage Function(RoomFile file)? toImage;
  final int pageSize;

  /// Najwięcej stron przeszukanych w poszukiwaniu otwartego obrazu.
  final int maxSearchPages;

  List<GalleryImage> _images;
  int _index;

  /// Pliki z serwera od najnowszego; null, dopóki otwarty obraz nie jest wśród nich.
  List<RoomFile>? _files;
  int _total = 0;
  bool _loading = false;
  bool _disposed = false;

  List<GalleryImage> get images => _images;
  int get index => _index;
  GalleryImage get current => _images[_index];

  /// Na serwerze są jeszcze starsze obrazy.
  bool get hasOlder => _files != null && _files!.length < _total;
  bool get loading => _loading;

  /// Miejsce bieżącego obrazu wśród wszystkich obrazów (1 = najstarszy) i ich liczba;
  /// po znalezieniu obrazu na serwerze liczone dla całego pokoju.
  int get position =>
      _files == null ? _index + 1 : count - _images.length + _index + 1;
  int get count => switch (_files) {
    null => _images.length,
    // Rysunki CAD serwer liczy jako obrazy; te z wczytanych stron już odpadły.
    final files => _total - files.where((f) => f.isDrawing).length,
  };

  bool get canGoBack => _index > 0 || hasOlder;
  bool get canGoForward => _index < _images.length - 1;

  /// Szuka otwartego obrazu na serwerze; błąd sieci zostawia obrazy wiadomości.
  Future<void> start() async {
    final load = this.load;
    final id = uploadFileId(current.link);
    if (load == null || toImage == null || id == null || _loading) return;
    _setLoading(true);
    final files = <RoomFile>[];
    try {
      for (var page = 0; page < maxSearchPages; page++) {
        final result = await load(files.length, pageSize);
        if (_disposed) return;
        files.addAll(result.files);
        _total = result.total;
        if (files.any((f) => f.id == id)) {
          _files = files;
          // W trakcie szukania strzałka mogła wybrać inny obraz wiadomości.
          final shown = uploadFileId(current.link);
          _publish(currentId: files.any((f) => f.id == shown) ? shown : id);
          return;
        }
        if (result.files.isEmpty || files.length >= result.total) return;
      }
    } on RcException {
      return;
    } finally {
      if (!_disposed) _setLoading(false);
    }
  }

  /// Poprzedni (starszy, -1) albo następny (nowszy, 1) obraz; na początku wczytuje
  /// starszą stronę.
  Future<void> go(int delta) async {
    final next = _index + delta;
    if (next >= 0 && next < _images.length) {
      _index = next;
      notifyListeners();
      return;
    }
    if (next < 0 && hasOlder && !_loading) {
      final files = _files!;
      final id = uploadFileId(current.link);
      _setLoading(true);
      try {
        var found = false;
        // Strona z samymi rysunkami CAD nie ma czego pokazać: następna.
        while (!found && hasOlder) {
          final result = await load!(files.length, pageSize);
          if (_disposed) return;
          files.addAll(result.files);
          _total = result.files.isEmpty ? files.length : result.total;
          found = result.files.any((f) => !f.isDrawing);
        }
        if (found) _publish(currentId: id, step: -1);
      } on RcException {
        // Zostaje bieżący obraz; kolejna strzałka spróbuje jeszcze raz.
      } finally {
        if (!_disposed) _setLoading(false);
      }
    }
  }

  /// Lista od najstarszego z plików serwera; obrazy wiadomości zostają (mają podgląd).
  void _publish({required String? currentId, int step = 0}) {
    final known = <String?, GalleryImage>{
      for (final image in _images) uploadFileId(image.link): image,
    };
    final images = [
      for (final file in _files!.reversed)
        if (!file.isDrawing) known[file.id] ?? toImage!(file),
    ];
    final at = images.indexWhere((i) => uploadFileId(i.link) == currentId);
    _images = images;
    _index = (at < 0 ? 0 : at + step).clamp(0, images.length - 1);
    notifyListeners();
  }

  void _setLoading(bool value) {
    _loading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Obraz podglądu z pliku pokoju: bez miniatury serwera, więc oryginał w obu rolach.
GalleryImage galleryImageOfFile(AccountMedia media, RoomFile file) {
  final link = file.url ?? '';
  final image = roomFileImage(media, file);
  return GalleryImage(
    title: file.name,
    image: AttachmentImage(link: link),
    thumb: image,
    full: image,
    link: link,
    mimeType: file.type,
    secret: roomFileSecretLoader(file),
  );
}
