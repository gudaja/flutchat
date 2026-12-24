// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Archiwum zip z części [parts] (napisy w UTF-8 albo bajty).
Uint8List zipOf(Map<String, Object> parts, {bool store = false}) {
  final archive = Archive();
  parts.forEach((name, content) {
    final bytes = content is String
        ? utf8.encode(content)
        : Uint8List.fromList(content as List<int>);
    final file = ArchiveFile.bytes(name, bytes);
    if (store) file.compression = CompressionType.none;
    archive.add(file);
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

const _ns =
    'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';

const _relType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// Arkusz pliku xlsx: wiersze `sheetData`, elementy po nich (np. scalenia), stan
/// (`hidden`) i powiązania arkusza (linki).
final class XSheet {
  const XSheet(this.name, this.rows, {this.tail = '', this.state, this.rels});

  final String name;
  final String rows;
  final String tail;
  final String? state;
  final String? rels;
}

/// Plik xlsx z części napisanych ręcznie; [styles] to pełny `styles.xml`.
Uint8List xlsxOf({
  required List<XSheet> sheets,
  List<String> shared = const [],
  String? sharedXml,
  String? styles,
  bool date1904 = false,
  int activeTab = 0,
  Map<String, Object> extra = const {},
}) {
  final parts = <String, Object>{
    '[Content_Types].xml': '<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>',
    '_rels/.rels':
        '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$_relType/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml':
        '<?xml version="1.0" encoding="UTF-8"?><workbook $_ns>'
        '<workbookPr${date1904 ? ' date1904="1"' : ''}/>'
        '<bookViews><workbookView activeTab="$activeTab"/></bookViews><sheets>'
        '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${sheets[i].name}" sheetId="${i + 1}"${sheets[i].state == null ? '' : ' state="${sheets[i].state}"'} r:id="rIdS${i + 1}"/>'].join()}'
        '</sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 0; i < sheets.length; i++) '<Relationship Id="rIdS${i + 1}" Type="$_relType/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
        '<Relationship Id="rIdStyles" Type="$_relType/styles" Target="styles.xml"/>'
        '<Relationship Id="rIdShared" Type="$_relType/sharedStrings" Target="/xl/sharedStrings.xml"/>'
        '</Relationships>',
    'xl/sharedStrings.xml':
        sharedXml ??
        '<?xml version="1.0" encoding="UTF-8"?><sst $_ns count="${shared.length}">'
            '${[for (final s in shared) '<si><t xml:space="preserve">${const HtmlEscape(HtmlEscapeMode.element).convert(s)}</t></si>'].join()}</sst>',
    'xl/styles.xml':
        styles ??
        '<?xml version="1.0" encoding="UTF-8"?><styleSheet $_ns><cellXfs count="1"><xf numFmtId="0"/></cellXfs></styleSheet>',
    for (var i = 0; i < sheets.length; i++) ...{
      'xl/worksheets/sheet${i + 1}.xml':
          '<?xml version="1.0" encoding="UTF-8"?><worksheet $_ns><sheetData>${sheets[i].rows}</sheetData>${sheets[i].tail}</worksheet>',
      if (sheets[i].rels != null)
        'xl/worksheets/_rels/sheet${i + 1}.xml.rels':
            '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${sheets[i].rels}</Relationships>',
    },
    ...extra,
  };
  return zipOf(parts);
}

/// Style xlsx: własne formaty [numFmts] (id → kod) i style komórek [xfs] (numery formatów).
String xlsxStyles(Map<int, String> numFmts, List<int> xfs) =>
    '<?xml version="1.0" encoding="UTF-8"?><styleSheet $_ns>'
    '<numFmts count="${numFmts.length}">'
    '${numFmts.entries.map((e) => '<numFmt numFmtId="${e.key}" formatCode="${const HtmlEscape(HtmlEscapeMode.attribute).convert(e.value)}"/>').join()}'
    '</numFmts><cellXfs count="${xfs.length}">'
    '${xfs.map((id) => '<xf numFmtId="$id" applyNumberFormat="1"/>').join()}'
    '</cellXfs></styleSheet>';

const _odsNs =
    'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
    'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" '
    'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
    'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" '
    'xmlns:number="urn:oasis:names:tc:opendocument:xmlns:datastyle:1.0" '
    'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" '
    'xmlns:xlink="http://www.w3.org/1999/xlink" '
    'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" '
    'xmlns:calcext="urn:org:documentfoundation:names:experimental:calc:xmlns:calcext:1.0"';

/// Arkusz ods: [styles] to style automatyczne, [body] zawartość `office:spreadsheet`.
Uint8List odsOf({
  required String body,
  String styles = '',
  String? manifest,
}) => zipOf({
  'mimetype': 'application/vnd.oasis.opendocument.spreadsheet',
  'META-INF/manifest.xml':
      manifest ??
      '<?xml version="1.0" encoding="UTF-8"?><manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0">'
          '<manifest:file-entry manifest:full-path="/" manifest:media-type="application/vnd.oasis.opendocument.spreadsheet"/>'
          '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/></manifest:manifest>',
  'styles.xml':
      '<?xml version="1.0" encoding="UTF-8"?><office:document-styles $_odsNs><office:styles/></office:document-styles>',
  'content.xml':
      '<?xml version="1.0" encoding="UTF-8"?><office:document-content $_odsNs>'
      '<office:automatic-styles>$styles</office:automatic-styles>'
      '<office:body><office:spreadsheet>$body</office:spreadsheet></office:body>'
      '</office:document-content>',
});
