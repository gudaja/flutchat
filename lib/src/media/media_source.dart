import 'dart:async';
import 'dart:typed_data';

/// Plik do wysłania, niezależny od tego, skąd pochodzi (wybór, upuszczenie, schowek, aparat).
///
/// Treść czyta się strumieniem; [openRead] daje ją od początku przy każdym wywołaniu (ponowna
/// wysyłka czyta plik jeszcze raz), więc pliku nie trzeba trzymać w pamięci.
abstract interface class MediaSource {
  /// Nazwa z rozszerzeniem, np. `zdjęcie.jpg`.
  String get name;

  /// Dokładny rozmiar w bajtach.
  int get length;

  /// Typ MIME, jeśli źródło go zna; inaczej typ wynika z rozszerzenia [name].
  String? get mimeType;

  Stream<List<int>> openRead();
}

/// Plik z dysku: przerwaną zamknięciem aplikacji wysyłkę da się wznowić z [path].
abstract interface class DiskMediaSource implements MediaSource {
  String get path;
}

/// Plik w pamięci (web, schowek, zrzut ekranu).
final class BytesMediaSource implements MediaSource {
  BytesMediaSource(this.name, Uint8List bytes, {this.mimeType})
    : _bytes = bytes;

  @override
  final String name;

  @override
  final String? mimeType;

  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  /// Kawałkami, żeby postęp wysyłki był płynny.
  @override
  Stream<List<int>> openRead() async* {
    const chunk = 64 * 1024;
    for (var start = 0; start < _bytes.length; start += chunk) {
      final end = start + chunk < _bytes.length ? start + chunk : _bytes.length;
      yield Uint8List.sublistView(_bytes, start, end);
    }
  }
}

/// Rodzaj plików do wyboru.
enum MediaPickKind { any, images, media }

/// Wybór plików i odczyt schowka za własnym interfejsem; implementację (np. `file_picker`,
/// `pasteboard`) podaje aplikacja, testy podają atrapę. Upuszczanie plików obsługuje widżet
/// ekranu i przekazuje wynik jako listę [MediaSource] (np. do `UploadsCubit.add`).
abstract interface class MediaPicker {
  /// Pusta lista, gdy użytkownik zrezygnował.
  Future<List<MediaSource>> pick({
    MediaPickKind kind = MediaPickKind.any,
    bool multiple = true,
  });

  /// Pliki albo obraz ze schowka; pusta lista, gdy ich tam nie ma.
  Future<List<MediaSource>> paste();
}
