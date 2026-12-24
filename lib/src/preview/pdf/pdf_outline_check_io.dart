import 'dart:async';
import 'dart:ffi';

import 'package:pdfium_dart/pdfium_dart.dart' as pdfium;
import 'package:pdfrx/pdfrx.dart';

/// Najwięcej pozycji spisu treści i najgłębsze zagnieżdżenie, które wczytujemy.
const maxPdfOutlineNodes = 20000;
const maxPdfOutlineDepth = 64;

pdfium.PDFium? _bindings;

/// Czy spis treści [document] można wczytać przez `loadOutline` pdfrx.
///
/// pdfrx (i PDFium, zob. `FPDFBookmark_GetNextSibling`) nie wykrywa cykli: spis, w którym
/// pozycja wskazuje wcześniejszą jako następną albo jako dziecko, kręci wątek PDFium bez
/// końca i zajmuje pamięć (setki MB na sekundę), aż system zamknie aplikację. Tu idziemy
/// po samych uchwytach pozycji (bez tytułów i celów) i odrzucamy spis z pozycją odwiedzoną
/// drugi raz, z więcej niż [maxPdfOutlineNodes] pozycjami albo głębszy niż
/// [maxPdfOutlineDepth]. PDFium ma cały plik w pamięci (`maxSizeToCacheOnMemory`), więc
/// przejście nie czyta danych przez wywołania zwrotne do wątku PDFium.
///
/// `useNativeDocumentHandle` wstrzymuje wątek PDFium na czas przejścia i wznawia go po
/// nim. Wznowienie musi przyjść zawsze, więc całość idzie w strefie głównej: w strefie,
/// której kolejka stoi (udawany czas testu widżetu po jego końcu), wątek PDFium zostałby
/// wstrzymany na zawsze dla całego procesu i żaden dokument by się już nie otworzył.
Future<bool> pdfOutlineIsSafe(PdfDocument document) =>
    Zone.root.run(() => document.useNativeDocumentHandle(_check));

bool _check(int handle) {
  final lib = _bindings ??= pdfium.getPdfium(
    modulePath: Pdfrx.pdfiumModulePath,
  );
  final doc = pdfium.FPDF_DOCUMENT.fromAddress(handle);
  final seen = <int>{};
  final pending = [(lib.FPDFBookmark_GetFirstChild(doc, nullptr), 1)];
  while (pending.isNotEmpty) {
    var (bookmark, depth) = pending.removeLast();
    if (bookmark != nullptr && depth > maxPdfOutlineDepth) return false;
    while (bookmark != nullptr) {
      if (!seen.add(bookmark.address) || seen.length > maxPdfOutlineNodes) {
        return false;
      }
      pending.add((lib.FPDFBookmark_GetFirstChild(doc, bookmark), depth + 1));
      bookmark = lib.FPDFBookmark_GetNextSibling(doc, bookmark);
    }
  }
  return true;
}
