import 'dart:async';

import 'package:flutchat/src/preview/text/markdown_document.dart';
import 'package:flutchat/src/preview/text/text_charset.dart';
import 'package:flutchat/src/preview/text/text_rows.dart';
import 'package:flutchat/src/room/content/code_highlight.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/md.dart';

/// Rozpoznany plik tekstowy: kodowanie, BOM, czy to w ogóle tekst i wiersze ekranu.
typedef TextAnalysis = ({
  TextCharset charset,
  int bom,
  bool isText,
  TextRows rows,
});

/// Prace nad dużym tekstem w osobnym wątku (`compute`; na web w tym samym, dlatego limit
/// rozmiaru jest tam mniejszy). Wątek dostaje kopię bajtów tylko na czas pracy.
abstract final class TextWork {
  /// Uruchamianie pracy w tle. Testy widżetów podają wykonanie od razu: prawdziwy wątek nie
  /// kończy się w udawanym czasie testu.
  @visibleForTesting
  static ComputeImpl runner = compute;

  /// Kodowanie ([charset] albo rozpoznane), sprawdzenie, czy to tekst, i wiersze ekranu.
  static Future<TextAnalysis> analyze(
    Uint8List bytes, {
    required int columns,
    TextCharset? charset,
    bool withChars = false,
  }) => runner(_analyze, (
    bytes: bytes,
    columns: columns,
    charset: charset,
    withChars: withChars,
  ));

  /// Wiersze ekranu po zmianie szerokości (zawijanie) albo kodowania.
  static Future<TextRows> layout(
    Uint8List bytes,
    TextCharset charset, {
    required int begin,
    required int columns,
    bool withChars = false,
  }) => runner(_layout, (
    bytes: bytes,
    charset: charset,
    begin: begin,
    columns: columns,
    withChars: withChars,
  ));

  static Future<TextMatches> search(
    Uint8List bytes,
    TextCharset charset,
    TextRows rows,
    String query,
  ) => runner(_search, (
    bytes: bytes,
    charset: charset,
    rows: rows,
    query: query,
  ));

  /// Bloki dokumentu Markdown ([markdownDocumentBlocks]).
  static Future<List<MdBlock>> markdown(Uint8List bytes) =>
      runner(markdownDocumentBlocks, bytes);

  /// Przedziały kolorowania składni całego tekstu (od [begin]).
  static Future<Int32List?> highlight(
    Uint8List bytes,
    TextCharset charset, {
    required int begin,
    required String language,
  }) => runner(_highlight, (
    bytes: bytes,
    charset: charset,
    begin: begin,
    language: language,
  ));
}

TextAnalysis _analyze(
  ({Uint8List bytes, int columns, TextCharset? charset, bool withChars}) job,
) {
  final bytes = job.bytes;
  final detected = detectCharset(bytes);
  final charset = job.charset ?? detected.charset;
  // BOM liczy się tylko dla kodowania, które go oznacza.
  final bom = charset == detected.charset ? detected.bom : 0;
  final sampleEnd = bytes.length < charsetSampleBytes
      ? bytes.length
      : charsetSampleBytes;
  // Kodowanie wybrane ręcznie: tekst pokazuje się zawsze (znaki sterujące jako U+FFFD).
  final isText =
      job.charset != null || looksLikeText(bytes, bom, sampleEnd, charset);
  return (
    charset: charset,
    bom: bom,
    isText: isText,
    rows: isText
        ? buildRows(
            bytes,
            charset,
            job.columns,
            begin: bom,
            withChars: job.withChars,
          )
        : buildRows(Uint8List(0), charset, job.columns),
  );
}

TextRows _layout(
  ({
    Uint8List bytes,
    TextCharset charset,
    int begin,
    int columns,
    bool withChars,
  })
  job,
) => buildRows(
  job.bytes,
  job.charset,
  job.columns,
  begin: job.begin,
  withChars: job.withChars,
);

TextMatches _search(
  ({Uint8List bytes, TextCharset charset, TextRows rows, String query}) job,
) => searchRows(job.bytes, job.charset, job.rows, job.query);

Future<Int32List?> _highlight(
  ({Uint8List bytes, TextCharset charset, int begin, String language}) job,
) => CodeHighlighting.runs(
  decodeText(job.bytes, job.begin, job.bytes.length, job.charset),
  job.language,
);
