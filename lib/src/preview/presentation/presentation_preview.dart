import 'package:flutchat/src/preview/document/document_preview.dart';
import 'package:flutchat/src/preview/document/document_work.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:material_ui/material_ui.dart';

/// Prezentacje (MED-18): pptx, ppsx, pptm i odp jako treść slajdów po kolei, w widoku
/// dokumentu z przejściem między slajdami.
final class PresentationPreviewFormat extends PreviewFormat {
  const PresentationPreviewFormat();

  @override
  bool matches(String extension, String? mimeType) =>
      presentationFileKind(extension, mimeType) != null;

  @override
  int get maxBytes => maxDocumentPreviewBytes;

  @override
  Widget build(BuildContext context, PreviewContent content) =>
      DocumentPreview(content: content);
}
