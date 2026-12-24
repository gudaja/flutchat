import 'dart:async';

import 'package:flutchat/src/preview/pdf/pdf_cache_dir_stub.dart'
    if (dart.library.io) 'package:flutchat/src/preview/pdf/pdf_cache_dir_io.dart';
import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

Future<void>? _ready;

/// Uruchamia PDFium raz na proces, przed pierwszym dokumentem.
///
/// Podgląd otwiera dokumenty tylko z bajtów w pamięci (`PdfDocument.openData`), bez
/// `openUri`, `saveTo` i menedżera czcionek, więc pdfrx nic nie zapisuje na dysk i z niczym
/// się nie łączy (raport f47, punkt 3 i 4). Mimo to:
/// - katalog podręczny wskazuje nasz katalog tymczasowy zamiast `path_provider`, a pamięć
///   HTTP ma zerowy limit;
/// - klient HTTP pdfrx rzuca wyjątek, więc przypadkowe użycie adresu nie wyjdzie do sieci;
/// - na web moduł PDFium (WASM) pochodzi z zasobów aplikacji (`assets/packages/pdfrx/`),
///   domyślnie i bez CDN.
Future<void> ensurePdfEngine() => _ready ??= _start();

Future<void> _start() async {
  try {
    if (!kIsWeb) Pdfrx.cacheDirectoryPath ??= pdfCacheDirectory();
    Pdfrx.diskCachePolicy = const PdfDiskCachePolicy(
      maxBytes: 0,
      maxEntries: 0,
    );
    Pdfrx.createHttpClient = () =>
        throw UnsupportedError('Podgląd PDF nie łączy się z siecią');
    await pdfrxFlutterInitialize();
  } on Object {
    // Następna próba zacznie od nowa (np. brak biblioteki na tej platformie).
    _ready = null;
    rethrow;
  }
}
