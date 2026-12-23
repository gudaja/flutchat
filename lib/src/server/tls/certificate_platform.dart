/// Zaufanie do certyfikatów na poziomie gniazd: poza przeglądarką przez `HttpOverrides`,
/// w przeglądarce nic (certyfikatami zarządza przeglądarka).
library;

export 'certificate_platform_stub.dart'
    if (dart.library.io) 'certificate_platform_io.dart';
