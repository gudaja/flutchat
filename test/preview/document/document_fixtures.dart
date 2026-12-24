// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutchat/src/preview/document/document_model.dart';

/// Zip z części (nazwa → treść: tekst albo bajty).
Uint8List zipOf(Map<String, Object> parts, {bool store = false}) {
  final archive = Archive();
  parts.forEach((name, content) {
    final bytes = content is String
        ? utf8.encode(content)
        : content as List<int>;
    final file = ArchiveFile.bytes(name, bytes);
    if (store) file.compression = CompressionType.none;
    archive.add(file);
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

const _w =
    'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture" '
    'xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006" '
    'xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape" '
    'xmlns:v="urn:schemas-microsoft-com:vml" '
    'xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"';

const _relNs =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// Plik docx z treścią `w:body` [body] i opcjonalnymi częściami.
Uint8List docxOf(
  String body, {
  String? styles,
  String? numbering,
  String? footnotes,
  String? endnotes,
  Map<String, String> rels = const {},
  Map<String, String> externalRels = const {},
  Map<String, List<int>> media = const {},
  bool macros = false,
  String? title,
}) {
  final relXml = StringBuffer(
    '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
  );
  var n = 100;
  if (styles != null) {
    relXml.write(
      '<Relationship Id="rId${n++}" Type="$_relNs/styles" Target="styles.xml"/>',
    );
  }
  if (numbering != null) {
    relXml.write(
      '<Relationship Id="rId${n++}" Type="$_relNs/numbering" Target="numbering.xml"/>',
    );
  }
  if (footnotes != null) {
    relXml.write(
      '<Relationship Id="rId${n++}" Type="$_relNs/footnotes" Target="footnotes.xml"/>',
    );
  }
  if (endnotes != null) {
    relXml.write(
      '<Relationship Id="rId${n++}" Type="$_relNs/endnotes" Target="endnotes.xml"/>',
    );
  }
  rels.forEach((id, target) {
    relXml.write(
      '<Relationship Id="$id" Type="$_relNs/image" Target="$target"/>',
    );
  });
  externalRels.forEach((id, target) {
    relXml.write(
      '<Relationship Id="$id" Type="$_relNs/hyperlink" Target="${_attr(target)}" TargetMode="External"/>',
    );
  });
  if (macros) {
    relXml.write(
      '<Relationship Id="rId${n++}" Type="http://schemas.microsoft.com/office/2006/relationships/vbaProject" Target="vbaProject.bin"/>',
    );
  }
  relXml.write('</Relationships>');
  return zipOf({
    '[Content_Types].xml': '<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>',
    '_rels/.rels':
        '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$_relNs/officeDocument" Target="word/document.xml"/>'
        '${title == null ? '' : '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'}'
        '</Relationships>',
    'word/document.xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document $_w><w:body>$body<w:sectPr/></w:body></w:document>',
    'word/_rels/document.xml.rels': relXml.toString(),
    if (styles != null)
      'word/styles.xml':
          '<?xml version="1.0"?><w:styles $_w>$styles</w:styles>',
    if (numbering != null)
      'word/numbering.xml':
          '<?xml version="1.0"?><w:numbering $_w>$numbering</w:numbering>',
    if (footnotes != null)
      'word/footnotes.xml':
          '<?xml version="1.0"?><w:footnotes $_w>'
          '<w:footnote w:type="separator" w:id="-1"><w:p><w:r><w:separator/></w:r></w:p></w:footnote>'
          '$footnotes</w:footnotes>',
    if (endnotes != null)
      'word/endnotes.xml':
          '<?xml version="1.0"?><w:endnotes $_w>$endnotes</w:endnotes>',
    if (macros) 'word/vbaProject.bin': [0xD0, 0xCF, 0x11, 0xE0, 0, 0],
    if (title != null)
      'docProps/core.xml':
          '<?xml version="1.0"?><cp:coreProperties xmlns:cp="x" xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>$title</dc:title></cp:coreProperties>',
    for (final e in media.entries) 'word/${e.key}': e.value,
  });
}

String _attr(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('"', '&quot;')
    .replaceAll('<', '&lt;');

/// Akapit docx z tekstem i opcjonalnymi własnościami.
String wp(String text, {String pPr = '', String rPr = ''}) =>
    '<w:p>${pPr.isEmpty ? '' : '<w:pPr>$pPr</w:pPr>'}'
    '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}'
    '<w:t xml:space="preserve">$text</w:t></w:r></w:p>';

const _office =
    'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
    'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" '
    'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
    'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" '
    'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" '
    'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" '
    'xmlns:xlink="http://www.w3.org/1999/xlink" '
    'xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" '
    'xmlns:dc="http://purl.org/dc/elements/1.1/"';

/// Plik odt z treścią `office:text` [text] i stylami automatycznymi [autoStyles].
Uint8List odtOf(
  String text, {
  String autoStyles = '',
  String styles = '',
  Map<String, List<int>> media = const {},
  bool encrypted = false,
  String? title,
}) => zipOf({
  'mimetype': 'application/vnd.oasis.opendocument.text',
  'META-INF/manifest.xml':
      '<?xml version="1.0"?><manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0">'
      '<manifest:file-entry manifest:full-path="content.xml">'
      '${encrypted ? '<manifest:encryption-data manifest:checksum="x"/>' : ''}'
      '</manifest:file-entry></manifest:manifest>',
  'content.xml':
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<office:document-content $_office>'
      '<office:automatic-styles>$autoStyles</office:automatic-styles>'
      '<office:body><office:text>$text</office:text></office:body>'
      '</office:document-content>',
  'styles.xml':
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<office:document-styles $_office><office:styles>$styles</office:styles>'
      '</office:document-styles>',
  if (title != null)
    'meta.xml':
        '<?xml version="1.0"?><office:document-meta $_office><office:meta><dc:title>$title</dc:title></office:meta></office:document-meta>',
  for (final e in media.entries) e.key: e.value,
});

/// Najmniejszy poprawny nagłówek PNG o rozmiarze [width] × [height] (do rozpoznania
/// formatu i rozmiaru; obraz nie musi się dekodować).
Uint8List pngHeader(int width, int height) {
  final b = BytesBuilder()
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    ..add(const [0, 0, 0, 13])
    ..add('IHDR'.codeUnits);
  final size = ByteData(8)
    ..setUint32(0, width)
    ..setUint32(4, height);
  b
    ..add(size.buffer.asUint8List())
    ..add(const [8, 6, 0, 0, 0, 0, 0, 0, 0]);
  return b.toBytes();
}

/// Akapity dokumentu (bez tabel i przypisów) jako tekst.
List<String> paragraphTexts(DocDocument d) => [
  for (final b in d.blocks)
    if (b is DocParagraph) b.text,
];

/// Akapity bloków dokumentu po kolei, także z komórek i przypisów.
List<DocParagraph> allParagraphs(DocDocument d) => [
  for (final b in d.blocks)
    ...switch (b) {
      final DocParagraph p => [p],
      final DocTable t => [
        for (final r in t.rows)
          for (final c in r.cells) ...c.blocks.whereType<DocParagraph>(),
      ],
      final DocNote n => n.blocks,
      _ => const <DocParagraph>[],
    },
];
