// Pliki próbne to XML sklejany z kawałków: odstępy między nimi zmieniłyby treść.
// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/document_work.dart';

import '../document/document_fixtures.dart';

export '../document/document_fixtures.dart' show pngHeader, zipOf;

const pptNs =
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006" '
    'xmlns:a14="http://schemas.microsoft.com/office/drawing/2010/main" '
    'xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math"';

const _relNs =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// `a:xfrm` z położeniem i rozmiarem.
String xfrm(int x, int y, [int w = 1000, int h = 1000]) =>
    '<a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm>';

/// Odcinek `a:r` z własnościami [rPr] (atrybuty) i dziećmi [rChildren].
String run(String text, {String rPr = '', String rChildren = ''}) =>
    '<a:r><a:rPr lang="pl-PL"$rPr>$rChildren</a:rPr><a:t>$text</a:t></a:r>';

/// Akapit `a:p` z atrybutami [pAttrs] i dziećmi [pPr] własności.
String para(String content, {String pAttrs = '', String pPr = ''}) =>
    '<a:p>${pAttrs.isEmpty && pPr.isEmpty ? '' : '<a:pPr$pAttrs>$pPr</a:pPr>'}'
    '${content.startsWith('<') ? content : run(content)}</a:p>';

/// Kształt `p:sp`: symbol zastępczy [ph] (np. `type="title"`), położenie [box],
/// akapity [paras].
String shape(
  String paras, {
  String? ph,
  String? box,
  String lstStyle = '',
  String cNvPr = '',
  int id = 2,
}) =>
    '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Kształt $id"$cNvPr/><p:cNvSpPr/>'
    '<p:nvPr>${ph == null ? '' : '<p:ph $ph/>'}</p:nvPr></p:nvSpPr>'
    '<p:spPr>${box ?? ''}</p:spPr>'
    '<p:txBody><a:bodyPr/><a:lstStyle>$lstStyle</a:lstStyle>$paras</p:txBody></p:sp>';

/// Slajd próbny: kształty, ukrycie, notatki i dodatkowe relacje.
final class TestSlide {
  const TestSlide(
    this.shapes, {
    this.hidden = false,
    this.notes,
    this.rels = const {},
    this.layout = 'slideLayout1.xml',
  });

  final String shapes;
  final bool hidden;

  /// Akapity notatek prelegenta (bez notatek: null).
  final String? notes;

  /// Id → (typ relacji, cel, zewnętrzny).
  final Map<String, (String, String, bool)> rels;
  final String? layout;
}

String _rels(Map<String, (String, String, bool)> rels) {
  final out = StringBuffer(
    '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
  );
  rels.forEach((id, rel) {
    final (type, target, external) = rel;
    out.write(
      '<Relationship Id="$id" Type="${type.contains('/') ? type : '$_relNs/$type'}" '
      'Target="$target"${external ? ' TargetMode="External"' : ''}/>',
    );
  });
  out.write('</Relationships>');
  return out.toString();
}

/// Wzorzec domyślny: tytuł bez znacznika, treść z „•” i „–”, inne bez znacznika.
const defaultMaster =
    '<p:sldMaster $pptNs><p:cSld><p:spTree>'
    '<p:sp><p:nvSpPr><p:cNvPr id="2" name="T"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>'
    '<p:spPr><a:xfrm><a:off x="100" y="100"/><a:ext cx="8000" cy="1000"/></a:xfrm></p:spPr>'
    '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Kliknij, aby edytować styl wzorca tytułu</a:t></a:r></a:p></p:txBody></p:sp>'
    '<p:sp><p:nvSpPr><p:cNvPr id="3" name="B"/><p:cNvSpPr/><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>'
    '<p:spPr><a:xfrm><a:off x="100" y="2000"/><a:ext cx="8000" cy="5000"/></a:xfrm></p:spPr>'
    '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Kliknij, aby edytować style wzorca tekstu</a:t></a:r></a:p></p:txBody></p:sp>'
    '</p:spTree></p:cSld>'
    '<p:txStyles>'
    '<p:titleStyle><a:lvl1pPr><a:buNone/></a:lvl1pPr></p:titleStyle>'
    '<p:bodyStyle><a:lvl1pPr><a:buFont typeface="Arial"/><a:buChar char="•"/></a:lvl1pPr>'
    '<a:lvl2pPr><a:buFont typeface="Arial"/><a:buChar char="–"/></a:lvl2pPr></p:bodyStyle>'
    '<p:otherStyle><a:lvl1pPr><a:defRPr/></a:lvl1pPr></p:otherStyle>'
    '</p:txStyles></p:sldMaster>';

/// Układ domyślny: tytuł bez położenia (z wzorca), treść z własnym położeniem.
const defaultLayout =
    '<p:sldLayout $pptNs><p:cSld><p:spTree>'
    '<p:sp><p:nvSpPr><p:cNvPr id="2" name="T"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>'
    '<p:spPr/><p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Kliknij, aby dodać tytuł</a:t></a:r></a:p></p:txBody></p:sp>'
    '<p:sp><p:nvSpPr><p:cNvPr id="3" name="B"/><p:cNvSpPr/><p:nvPr><p:ph idx="1"/></p:nvPr></p:nvSpPr>'
    '<p:spPr><a:xfrm><a:off x="100" y="1800"/><a:ext cx="8000" cy="5000"/></a:xfrm></p:spPr>'
    '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Kliknij, aby dodać tekst</a:t></a:r></a:p></p:txBody></p:sp>'
    '</p:spTree></p:cSld></p:sldLayout>';

/// Prezentacja pptx ze slajdami [slides] (pliki `slide1.xml`, … w tej kolejności),
/// a w `presentation.xml` w kolejności [order] (numery plików od 1).
Uint8List pptxOf(
  List<TestSlide> slides, {
  List<int>? order,
  String master = defaultMaster,
  String layout = defaultLayout,
  Map<String, (String, String, bool)> layoutRels = const {
    'rId1': ('slideMaster', '../slideMasters/slideMaster1.xml', false),
  },
  Map<String, Object> extra = const {},
  bool macros = false,
}) {
  final presRels = <String, (String, String, bool)>{
    'rIdM': ('slideMaster', 'slideMasters/slideMaster1.xml', false),
    if (macros)
      'rIdV': (
        'http://schemas.microsoft.com/office/2006/relationships/vbaProject',
        'vbaProject.bin',
        false,
      ),
  };
  final ids = StringBuffer();
  final sequence = order ?? [for (var i = 1; i <= slides.length; i++) i];
  for (var i = 1; i <= slides.length; i++) {
    presRels['rIdS$i'] = ('slide', 'slides/slide$i.xml', false);
  }
  var id = 256;
  for (final n in sequence) {
    ids.write('<p:sldId id="${id++}" r:id="rIdS$n"/>');
  }
  final parts = <String, Object>{
    '[Content_Types].xml': '<Types/>',
    '_rels/.rels': _rels({
      'rId1': ('officeDocument', 'ppt/presentation.xml', false),
    }),
    'ppt/presentation.xml':
        '<p:presentation $pptNs><p:sldMasterIdLst><p:sldMasterId r:id="rIdM"/></p:sldMasterIdLst>'
        '<p:sldIdLst>$ids</p:sldIdLst><p:sldSz cx="9144000" cy="6858000"/></p:presentation>',
    'ppt/_rels/presentation.xml.rels': _rels(presRels),
    'ppt/slideMasters/slideMaster1.xml': master,
    'ppt/slideLayouts/slideLayout1.xml': layout,
    'ppt/slideLayouts/_rels/slideLayout1.xml.rels': _rels(layoutRels),
  };
  for (var i = 0; i < slides.length; i++) {
    final s = slides[i];
    final n = i + 1;
    final rels = <String, (String, String, bool)>{
      if (s.layout != null)
        'rIdL': ('slideLayout', '../slideLayouts/${s.layout}', false),
      if (s.notes != null)
        'rIdN': ('notesSlide', '../notesSlides/notesSlide$n.xml', false),
      ...s.rels,
    };
    parts['ppt/slides/slide$n.xml'] =
        '<p:sld $pptNs${s.hidden ? ' show="0"' : ''}><p:cSld><p:spTree>'
        '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>'
        '${s.shapes}</p:spTree></p:cSld></p:sld>';
    parts['ppt/slides/_rels/slide$n.xml.rels'] = _rels(rels);
    if (s.notes != null) {
      parts['ppt/notesSlides/notesSlide$n.xml'] =
          '<p:notes $pptNs><p:cSld><p:spTree>'
          '${shape(para('Obraz slajdu'), ph: 'type="sldImg"')}'
          '${shape(s.notes!, ph: 'type="body" idx="1"', id: 3)}'
          '${shape(para('$n'), ph: 'type="sldNum" idx="5"', id: 4)}'
          '</p:spTree></p:cSld></p:notes>';
    }
  }
  parts.addAll(extra);
  return zipOf(parts);
}

/// Odczyt prezentacji do końca (w bieżącym wątku).
DocDocument readPptx(Uint8List bytes) => readDocument(bytes, DocFileKind.pptx);
DocDocument readOdp(Uint8List bytes) => readDocument(bytes, DocFileKind.odp);

/// Bloki jako krótkie napisy do porównań: `#1` (slajd), `H:tytuł`, `• tekst`, `T:…`.
List<String> describe(DocDocument d) => [
  for (final b in d.blocks)
    switch (b) {
      final DocSlide s =>
        '#${s.number}${s.hidden ? ' ukryty' : ''}${s.titled ? '' : ' bez tytułu'}',
      final DocParagraph p when p.heading > 0 => 'H:${p.text}',
      final DocParagraph p =>
        '${'  ' * (p.isListItem ? p.listLevel : p.indent)}'
            '${p.listLabel == null || p.listLabel!.isEmpty ? '' : '${p.listLabel} '}'
            '${p.text}',
      final DocTable t =>
        'T:${t.rows.map((r) => r.cells.map((c) => c.blocks.whereType<DocParagraph>().map((p) => p.text).join('/')).join('|')).join(';')}',
      final DocImage i =>
        'IMG:${i.alt}${i.issue == null ? '' : ' (${i.issue!.name})'}',
      final DocSpeakerNotes n => 'N:${n.blocks.map((p) => p.text).join('/')}',
      final DocFrame f =>
        'F:${f.kind.name}:${f.title}${f.hasData ? ' +dane' : ''}',
      DocPageBreak() => '---',
      final DocNote n => 'P:${n.label}',
    },
];

const odpNs =
    'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
    'xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0" '
    'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
    'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" '
    'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" '
    'xmlns:fo="urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0" '
    'xmlns:xlink="http://www.w3.org/1999/xlink" '
    'xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" '
    'xmlns:chart="urn:oasis:names:tc:opendocument:xmlns:chart:1.0" '
    'xmlns:presentation="urn:oasis:names:tc:opendocument:xmlns:presentation:1.0"';

/// Ramka odp z klasą [cls] (pusta: pole tekstowe), położeniem w cm i treścią.
String odpFrame(
  String inner, {
  String cls = '',
  double? x,
  double? y,
  double w = 10,
  double h = 2,
  String extra = '',
  bool textBox = true,
}) =>
    '<draw:frame${cls.isEmpty ? '' : ' presentation:class="$cls"'}'
    '${x == null ? '' : ' svg:x="${x}cm"'}${y == null ? '' : ' svg:y="${y}cm"'}'
    ' svg:width="${w}cm" svg:height="${h}cm"$extra>'
    '${textBox ? '<draw:text-box>$inner</draw:text-box>' : inner}</draw:frame>';

/// Prezentacja odp: strony [pages] (treść `draw:page`, z atrybutami w [pageAttrs]).
Uint8List odpOf(
  List<String> pages, {
  List<String> pageAttrs = const [],
  String autoStyles = '',
  String styles = '',
  Map<String, Object> extra = const {},
  String? manifest,
}) {
  final body = StringBuffer();
  for (var i = 0; i < pages.length; i++) {
    final attrs = i < pageAttrs.length ? pageAttrs[i] : '';
    body.write(
      '<draw:page draw:name="page${i + 1}" draw:master-page-name="Default"$attrs>${pages[i]}</draw:page>',
    );
  }
  return zipOf({
    'mimetype': 'application/vnd.oasis.opendocument.presentation',
    'META-INF/manifest.xml': manifest ?? '<manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0"/>',
    'styles.xml':
        '<office:document-styles $odpNs><office:styles>$styles</office:styles></office:document-styles>',
    'content.xml':
        '<office:document-content $odpNs><office:automatic-styles>$autoStyles</office:automatic-styles>'
        '<office:body><office:presentation>$body</office:presentation></office:body></office:document-content>',
    ...extra,
  });
}
