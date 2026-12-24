import 'package:flutchat/src/media/media_source.dart';

/// Skąd wziąć zdjęcie albo film (MED-10, MED-08).
enum CaptureKind {
  /// Zdjęcie systemową aplikacją aparatu.
  photo,

  /// Film systemową aplikacją aparatu (z dźwiękiem).
  video,

  /// Zdjęcia i filmy z galerii (systemowy wybór, kilka naraz).
  gallery,
}

/// Użytkownik albo system nie pozwolił na aparat lub zdjęcia (iOS: ustawienia prywatności).
final class CaptureDenied implements Exception {
  const CaptureDenied(this.kind);

  final CaptureKind kind;
}

/// Na urządzeniu nie ma aplikacji aparatu (np. emulator bez aparatu, tablet bez kamery).
final class CaptureUnavailable implements Exception {
  const CaptureUnavailable();
}

/// Aparat i galeria telefonu za własnym interfejsem; implementację (`image_picker`) podaje
/// aplikacja, testy podają atrapę. Wynik to pliki do okna wysyłki: leżą we własnym
/// katalogu tymczasowym i trzeba je usunąć (`discardCapturedFile`) po wysłaniu albo
/// rezygnacji.
abstract interface class DeviceCamera {
  /// Aparat i galeria są na tej platformie (Android, iOS). Na komputerach i w przeglądarce
  /// zostaje okno wyboru plików.
  bool get supported;

  /// Zdjęcie, film albo pliki z galerii; pusta lista, gdy użytkownik zrezygnował. Rzuca
  /// [CaptureDenied] i [CaptureUnavailable].
  Future<List<MediaSource>> capture(CaptureKind kind);

  /// Android potrafi zamknąć aplikację, gdy działa aparat: po ponownym starcie zdjęcie
  /// albo film czeka u systemu. Pusta lista, gdy nic nie czeka (i poza Androidem).
  Future<List<MediaSource>> recoverLost();
}

/// [DeviceCamera] platform bez aparatu (komputery, przeglądarka).
final class NoDeviceCamera implements DeviceCamera {
  const NoDeviceCamera();

  @override
  bool get supported => false;

  @override
  Future<List<MediaSource>> capture(CaptureKind kind) async => const [];

  @override
  Future<List<MediaSource>> recoverLost() async => const [];
}
