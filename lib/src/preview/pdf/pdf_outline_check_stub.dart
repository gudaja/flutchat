import 'package:pdfrx/pdfrx.dart';

/// Na web PDFium działa w osobnym wątku przeglądarki bez dostępu do uchwytów, więc spisu
/// treści nie da się sprawdzić przed `loadOutline`, a pdfrx nie wykrywa w nim cykli (zob.
/// `pdf_outline_check_io.dart`). Spis z cyklem zawiesiłby kartę, dlatego na web spisu nie
/// wczytujemy.
Future<bool> pdfOutlineIsSafe(PdfDocument document) async => false;
