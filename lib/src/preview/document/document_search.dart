import 'dart:async';
import 'dart:typed_data';

import 'package:flutchat/src/preview/document/document_model.dart';

/// Najwięcej trafień szukania, jak w podglądzie tekstu i tabel.
const maxDocumentMatches = 10000;

/// Najdłuższy tekst „Kopiuj cały tekst”.
const maxDocumentCopyChars = 8 << 20;

/// Trafienie: blok, akapit w bloku (kolejność z [blockTexts]), początek i długość.
typedef DocMatch = ({int block, int paragraph, int start, int length});

/// Trafienia w kolejności dokumentu.
final class DocMatches {
  DocMatches(this._data, {required this.truncated});

  static final empty = DocMatches(Int32List(0), truncated: false);

  final Int32List _data;
  final bool truncated;

  int get length => _data.length ~/ 4;
  bool get isEmpty => _data.isEmpty;

  DocMatch operator [](int i) => (
    block: _data[i * 4],
    paragraph: _data[i * 4 + 1],
    start: _data[i * 4 + 2],
    length: _data[i * 4 + 3],
  );

  /// Numery trafień w bloku [block] (od pierwszego do ostatniego).
  (int, int) rangeOf(int block) {
    var lo = 0;
    var hi = length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_data[mid * 4] < block) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    var end = lo;
    while (end < length && _data[end * 4] == block) {
      end++;
    }
    return (lo, end);
  }
}

/// Teksty dokumentu do szukania: małymi literami, każdy akapit osobno.
final class DocTextIndex {
  DocTextIndex._(this.texts, this.blocks, this.paragraphs);

  factory DocTextIndex.of(DocDocument document) {
    final texts = <String>[];
    final blocks = <int>[];
    final paragraphs = <int>[];
    for (var b = 0; b < document.blocks.length; b++) {
      final list = blockTexts(document.blocks[b]);
      for (var p = 0; p < list.length; p++) {
        texts.add(list[p].toLowerCase());
        blocks.add(b);
        paragraphs.add(p);
      }
    }
    return DocTextIndex._(
      texts,
      Int32List.fromList(blocks),
      Int32List.fromList(paragraphs),
    );
  }

  final List<String> texts;
  final Int32List blocks;
  final Int32List paragraphs;
}

/// Szuka [query] (bez względu na wielkość liter) w kawałkach: co [slice] akapitów oddaje
/// wątek, żeby interfejs rysował klatki (także na web). [cancelled] przerywa pracę, gdy
/// użytkownik pisze dalej.
Future<DocMatches> searchDocument(
  DocTextIndex index,
  String query, {
  bool Function()? cancelled,
  int slice = 4000,
}) async {
  final needle = query.toLowerCase();
  if (needle.isEmpty) return DocMatches.empty;
  final out = <int>[];
  var truncated = false;
  final watch = Stopwatch()..start();
  outer:
  for (var i = 0; i < index.texts.length; i++) {
    if (i % slice == 0 && watch.elapsedMilliseconds > 8) {
      await Future<void>.delayed(Duration.zero);
      watch.reset();
      if (cancelled?.call() ?? false) return DocMatches.empty;
    }
    final text = index.texts[i];
    var from = 0;
    while (true) {
      final at = text.indexOf(needle, from);
      if (at < 0) break;
      if (out.length >= maxDocumentMatches * 4) {
        truncated = true;
        break outer;
      }
      out.addAll([index.blocks[i], index.paragraphs[i], at, needle.length]);
      from = at + needle.length;
    }
  }
  return DocMatches(Int32List.fromList(out), truncated: truncated);
}

/// Cały tekst dokumentu (akapity w osobnych wierszach, komórki rozdzielone tabulatorem);
/// null, gdy jest dłuższy niż [maxDocumentCopyChars].
String? documentPlainText(DocDocument document) {
  final out = StringBuffer();
  for (final block in document.blocks) {
    switch (block) {
      case DocParagraph():
        final label = block.listLabel;
        if (label != null && label.isNotEmpty) out.write('$label ');
        out.writeln(block.text);
      case DocTable():
        for (final row in block.rows) {
          out.writeln(
            row.cells
                .map(
                  (c) => c.blocks
                      .whereType<DocParagraph>()
                      .map((p) => p.text.replaceAll(RegExp(r'[\t\n]'), ' '))
                      .join(' '),
                )
                .join('\t'),
          );
        }
      case DocNote():
        out.writeln(
          '${block.label} ${block.blocks.map((p) => p.text).join('\n')}',
        );
      case DocImage():
        if (block.alt.isNotEmpty) out.writeln(block.alt);
      case DocPageBreak():
        out.writeln();
      case DocSlide():
        out
          ..writeln()
          ..writeln('— ${block.number} —');
      case DocSpeakerNotes():
        for (final p in block.blocks) {
          out.writeln('> ${p.text}');
        }
      case DocFrame():
        if (block.title.isNotEmpty) out.writeln(block.title);
    }
    if (out.length > maxDocumentCopyChars) return null;
  }
  return out.toString().trimRight();
}
