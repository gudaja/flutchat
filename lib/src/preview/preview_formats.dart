import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/preview/archive/archive_preview.dart';
import 'package:flutchat/src/preview/document/document_preview.dart';
import 'package:flutchat/src/preview/drawing/drawing_preview.dart';
import 'package:flutchat/src/preview/drawing/dwg_preview.dart';
import 'package:flutchat/src/preview/model/model_preview.dart';
import 'package:flutchat/src/preview/pdf/pdf_preview.dart';
import 'package:flutchat/src/preview/presentation/presentation_preview.dart';
import 'package:flutchat/src/preview/table/table_preview.dart';
import 'package:flutchat/src/preview/text/markdown_preview.dart';
import 'package:flutchat/src/preview/text/text_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Pobrany plik do pokazania i to, czego podgląd potrzebuje od aplikacji.
@immutable
final class PreviewContent {
  const PreviewContent({
    required this.bytes,
    required this.fileName,
    this.mimeType,
    this.media,
    this.onLink,
  });

  final Uint8List bytes;
  final String fileName;

  /// Typ podany przez serwer: tylko wskazówka.
  final String? mimeType;

  /// Konto pliku (np. obrazy w Markdown na żądanie); null poza kontem.
  final AccountMedia? media;

  /// Link z treści (ta sama droga co w wiadomościach); null: linki nie są aktywne.
  final void Function(String url, String? label)? onLink;
}

/// Podgląd jednego rodzaju plików (MED-12). Następny format (PDF, tabele, …) to nowa klasa
/// dopisana do [previewFormats]: rozpoznanie po nazwie i typie przed pobraniem
/// ([matches]), limit rozmiaru ([maxBytes]), sprawdzenie treści po pobraniu ([accepts])
/// i widżet ([build]).
abstract base class PreviewFormat {
  const PreviewFormat();

  /// Czy plik z rozszerzeniem [extension] (małe litery, bez kropki; pusty, gdy go nie ma)
  /// i typem z serwera [mimeType] może mieć ten podgląd. Typ z serwera sam nie wystarcza
  /// do odrzucenia rozszerzenia, a treść sprawdza [accepts].
  bool matches(String extension, String? mimeType);

  /// Największy plik, który podgląd pokaże (w bajtach).
  int get maxBytes;

  /// Czy pobrana treść pasuje do formatu (np. `.txt`, który jest obrazem, nie pasuje).
  bool accepts(Uint8List bytes) => true;

  Widget build(BuildContext context, PreviewContent content);
}

/// Formaty w kolejności sprawdzania.
final List<PreviewFormat> previewFormats = [
  const PdfPreviewFormat(),
  const ModelPreviewFormat(),
  const TablePreviewFormat(),
  const DxfPreviewFormat(),
  const DwgPreviewFormat(),
  const DocumentPreviewFormat(),
  const PresentationPreviewFormat(),
  // Po formatach, które same są zipem (docx, xlsx, odt, epub, 3mf, pptx): rozpoznanie
  // po rozszerzeniu, więc te zachowują swoje podglądy.
  const ArchivePreviewFormat(),
  const MarkdownPreviewFormat(),
  const TextPreviewFormat(),
];

/// Rozszerzenie pliku małymi literami (bez kropki); pusty napis, gdy go nie ma.
String fileExtension(String name) {
  final base = name.split(RegExp(r'[/\\]')).last.trim();
  final dot = base.lastIndexOf('.');
  return dot <= 0 || dot == base.length - 1
      ? ''
      : base.substring(dot + 1).toLowerCase();
}

/// Podgląd pliku [name]; null, gdy żadnego formatu nie umiemy pokazać.
PreviewFormat? previewFormatFor(String name, String? mimeType) {
  final extension = fileExtension(name);
  final mime = mimeType?.toLowerCase().split(';').first.trim();
  for (final format in previewFormats) {
    if (format.matches(extension, mime)) return format;
  }
  return null;
}

/// Znane formaty binarne po pierwszych bajtach (obrazy, PDF, archiwa, programy, bazy).
/// Plik z takim początkiem nie jest tekstem, niezależnie od rozszerzenia.
String? binarySignature(Uint8List bytes) {
  bool starts(List<int> magic, [int at = 0]) {
    if (bytes.length < at + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[at + i] != magic[i]) return false;
    }
    return true;
  }

  if (starts(const [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (starts(const [0xFF, 0xD8, 0xFF])) return 'jpeg';
  if (starts('GIF8'.codeUnits)) return 'gif';
  if (starts('%PDF-'.codeUnits)) return 'pdf';
  if (starts(const [0x50, 0x4B, 0x03, 0x04])) return 'zip';
  if (starts(const [0x1F, 0x8B])) return 'gzip';
  if (starts(const [0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C])) return '7z';
  if (starts('Rar!'.codeUnits)) return 'rar';
  if (starts(const [0x7F, 0x45, 0x4C, 0x46])) return 'elf';
  if (starts('RIFF'.codeUnits) && starts('WEBP'.codeUnits, 8)) return 'webp';
  if (starts('ftyp'.codeUnits, 4)) return 'mp4';
  if (starts('OggS'.codeUnits)) return 'ogg';
  if (starts('SQLite format 3'.codeUnits)) return 'sqlite';
  return null;
}
