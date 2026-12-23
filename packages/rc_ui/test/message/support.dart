// Wspólne pomoce testów treści wiadomości.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Etykiety testowe; w aplikacji przychodzą z tłumaczeń.
const testLabels = RcMessageBodyLabels(
  copyCode: 'etykieta-kopiuj',
  spoiler: 'etykieta-spoiler',
);

/// Czas w UTC, niezależnie od strefy maszyny testowej.
String testTime(MdTimestamp t) =>
    '${t.format.code}:${t.time.toUtc().toIso8601String()}';

RcMessageBodyOptions testOptions({
  ValueChanged<String>? onLinkTap,
  ValueChanged<MdUserMention>? onUserMentionTap,
  ValueChanged<MdChannelMention>? onChannelMentionTap,
  RcEmojiResolver? emojiResolver,
  String? myUsername,
  String? myUserId,
  RcCodeHighlighter codeHighlighter = rcPlainCodeHighlighter,
  ValueChanged<String>? onCodeCopied,
}) => RcMessageBodyOptions(
  labels: testLabels,
  onLinkTap: onLinkTap == null ? null : (url, _) => onLinkTap(url),
  onUserMentionTap: onUserMentionTap,
  onChannelMentionTap: onChannelMentionTap,
  emojiResolver: emojiResolver,
  myUsername: myUsername,
  myUserId: myUserId,
  formatTimestamp: testTime,
  codeHighlighter: codeHighlighter,
  onCodeCopied: onCodeCopied,
);

/// Aplikacja z motywem i treścią w kolumnie o szerokości [width].
Widget messageApp(Widget child, {RcThemeBundle? theme, double width = 600}) {
  final bundle = theme ?? RcThemes.light();
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildThemeData(bundle),
    themeAnimationDuration: Duration.zero,
    home: Builder(
      builder: (context) => ColoredBox(
        color: RcColors.of(context).surfaceRoom,
        child: Align(
          alignment: Alignment.topLeft,
          child: SingleChildScrollView(
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    ),
  );
}

/// Ustawia widok testu: DPR 1, okno [size], skala tekstu [textScale].
void useView(
  WidgetTester tester, {
  Size size = const Size(1000, 800),
  double textScale = 1,
}) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Wiadomość z akapitem z podanych węzłów.
List<MdBlock> para(List<MdInline> inlines) => [MdParagraph(inlines)];

/// Wszystkie węzły drzewa w kolejności.
List<MdNode> allNodes(List<MdNode> roots) => [
  for (final n in roots) ...[n, ...allNodes(n.childNodes)],
];

/// Wiadomości z fixture `test/fixtures/md` (te z polem `_id`).
List<(String, Message)> loadFixtureMessages() {
  final files =
      Directory('../../test/fixtures/md')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return [
    for (final f in files)
      if ((jsonDecode(f.readAsStringSync()) as Json)['message']
          case final Json raw when raw.containsKey('_id'))
        (f.uri.pathSegments.last, Message.fromJson(raw)),
  ];
}

final _privateUse = RegExp(
  '[\uE000-\uF8FF]|[\u{F0000}-\u{FFFFD}]',
  unicode: true,
);

/// Tekst, który da się zaznaczyć w poddrzewie [finder], w kolejności
/// czytania; [WidgetSpan] dostaje tekst swojego poddrzewa.
///
/// Pomija akapity spoza zaznaczania (znaczniki list, ikony).
String selectableText(WidgetTester tester, Finder finder) {
  final out = StringBuffer();
  void visit(RenderObject node) {
    if (node is RenderParagraph) {
      if (node.registrar != null) out.write(_paragraphText(node));
      return;
    }
    node.visitChildren(visit);
  }

  visit(tester.renderObject(finder));
  return out.toString();
}

String _paragraphText(RenderParagraph p) {
  final children = <RenderObject>[];
  p.visitChildren(children.add);
  var i = 0;
  final out = StringBuffer();
  for (final rune in p.text.toPlainText(includeSemanticsLabels: false).runes) {
    if (rune == 0xFFFC) {
      if (i < children.length) {
        final inner = StringBuffer();
        void visit(RenderObject node) {
          if (node is RenderParagraph) {
            inner.write(_paragraphText(node));
            return;
          }
          node.visitChildren(visit);
        }

        visit(children[i++]);
        out.write(inner);
      }
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString().replaceAll(_privateUse, '');
}

/// Kolor piksela w punkcie [global] obrazu [RenderRepaintBoundary] [finder].
Future<Color> pixelAt(WidgetTester tester, Finder finder, Offset global) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(finder);
  final local = boundary.globalToLocal(global);
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = (await image.toByteData())!;
    final i = (local.dy.floor() * image.width + local.dx.floor()) * 4;
    final color = Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
    image.dispose();
    return color;
  }))!;
}

/// Tekst do porównania z drzewem: bez odstępów, ze zwiniętą maską spoilera.
String normalizeText(String s) =>
    s.replaceAll(RegExp(r'\s+'), '').replaceAll(RegExp('•+'), '•');
