import 'dart:async';

import 'package:flutchat/src/preview/document/document_model.dart';
import 'package:flutchat/src/preview/document/docx_reader.dart';
import 'package:flutchat/src/preview/document/epub_reader.dart';
import 'package:flutchat/src/preview/document/odt_reader.dart';
import 'package:flutchat/src/preview/document/rtf_reader.dart';
import 'package:flutchat/src/preview/presentation/odp_reader.dart';
import 'package:flutchat/src/preview/presentation/pptx_reader.dart';
import 'package:flutter/foundation.dart';

/// Rodzaj dokumentu (pptx i odp to prezentacje, MED-18).
enum DocFileKind {
  docx,
  odt,
  rtf,
  epub,
  pptx,
  odp;

  bool get isPresentation => this == pptx || this == odp;
}

/// Rodzaj dokumentu po rozszerzeniu albo (bez rozszerzenia) typie z serwera.
DocFileKind? docFileKind(String extension, String? mimeType) {
  switch (extension) {
    case 'docx' || 'docm' || 'dotx' || 'dotm':
      return DocFileKind.docx;
    case 'odt' || 'ott' || 'fodt':
      return extension == 'fodt' ? null : DocFileKind.odt;
    case 'rtf':
      return DocFileKind.rtf;
    case 'epub':
      return DocFileKind.epub;
  }
  if (extension.isNotEmpty) return null;
  return switch (mimeType) {
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document' ||
    'application/vnd.ms-word.document.macroenabled.12' => DocFileKind.docx,
    'application/vnd.oasis.opendocument.text' => DocFileKind.odt,
    'application/rtf' || 'text/rtf' => DocFileKind.rtf,
    'application/epub+zip' => DocFileKind.epub,
    _ => null,
  };
}

/// Rodzaj prezentacji po rozszerzeniu albo (bez rozszerzenia) typie z serwera.
DocFileKind? presentationFileKind(String extension, String? mimeType) {
  switch (extension) {
    case 'pptx' || 'ppsx' || 'pptm' || 'ppsm' || 'potx' || 'potm':
      return DocFileKind.pptx;
    case 'odp' || 'otp':
      return DocFileKind.odp;
  }
  if (extension.isNotEmpty) return null;
  return switch (mimeType) {
    'application/vnd.openxmlformats-officedocument.presentationml.presentation' ||
    'application/vnd.openxmlformats-officedocument.presentationml.slideshow' ||
    'application/vnd.ms-powerpoint.presentation.macroenabled.12' =>
      DocFileKind.pptx,
    'application/vnd.oasis.opendocument.presentation' => DocFileKind.odp,
    _ => null,
  };
}

/// Kroki odczytu: czytnik zwraca null, gdy chce oddać wątek, a na końcu dokument.
typedef DocSteps = Iterable<DocDocument?>;

/// Kroki czytnika dokumentu rodzaju [kind].
DocSteps documentSteps(Uint8List bytes, DocFileKind kind) => switch (kind) {
  DocFileKind.docx => docxSteps(bytes),
  DocFileKind.odt => odtSteps(bytes),
  DocFileKind.rtf => rtfSteps(bytes),
  DocFileKind.epub => epubSteps(bytes),
  DocFileKind.pptx => pptxSteps(bytes),
  DocFileKind.odp => odpSteps(bytes),
};

/// Odczyt od początku do końca w bieżącym wątku; błąd czytnika to uszkodzony plik.
DocDocument readDocument(Uint8List bytes, DocFileKind kind) {
  DocDocument? last;
  try {
    for (final step in documentSteps(bytes, kind)) {
      if (step != null) last = step;
    }
  } on Object catch (error) {
    debugPrint('Podgląd dokumentu: ${error.runtimeType}');
    return last ?? DocDocument.failed(DocProblem.corrupted);
  }
  return last ?? DocDocument.failed(DocProblem.corrupted);
}

DocDocument _read(({Uint8List bytes, DocFileKind kind}) job) =>
    readDocument(job.bytes, job.kind);

/// Odczyt w osobnym wątku; na web (bez wątków) w kawałkach po kilka milisekund, między
/// którymi interfejs rysuje klatki.
abstract final class DocumentWork {
  /// Uruchamianie pracy w tle; testy widżetów podają wykonanie od razu.
  @visibleForTesting
  static ComputeImpl runner = compute;

  /// Kawałki zamiast wątku (web); testy mogą to wymusić.
  @visibleForTesting
  static bool chunked = kIsWeb;

  static Future<DocDocument> open(Uint8List bytes, DocFileKind kind) {
    if (chunked) return _chunks(bytes, kind);
    return runner(_read, (bytes: bytes, kind: kind));
  }

  static Future<DocDocument> _chunks(Uint8List bytes, DocFileKind kind) async {
    DocDocument? last;
    final watch = Stopwatch()..start();
    try {
      for (final step in documentSteps(bytes, kind)) {
        if (step != null) last = step;
        if (watch.elapsedMilliseconds >= 8) {
          await Future<void>.delayed(Duration.zero);
          watch.reset();
        }
      }
    } on Object catch (error) {
      debugPrint('Podgląd dokumentu: ${error.runtimeType}');
    }
    return last ?? DocDocument.failed(DocProblem.corrupted);
  }
}
