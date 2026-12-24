import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/preview/pdf/pdf_document_view.dart';
import 'package:flutchat/src/preview/pdf/pdf_engine.dart';
import 'package:flutchat/src/preview/pdf/pdf_thumbnail.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:rc_ui/rc_ui.dart';

/// Największy dokument PDF w podglądzie. Na web PDFium (WASM) dostaje kopię bajtów w osobnym
/// wątku, więc limit jest mniejszy.
const maxPdfPreviewBytes = kIsWeb ? 32 << 20 : 64 << 20;

/// Czy [bytes] to PDF: sygnatura `%PDF-` w pierwszych 1024 bajtach (tak czytają PDF Acrobat
/// i PDFium, przed nagłówkiem bywają śmieci z poczty albo serwera).
bool looksLikePdf(Uint8List bytes) {
  const magic = [0x25, 0x50, 0x44, 0x46, 0x2D]; // %PDF-
  final end = (bytes.length < 1024 ? bytes.length : 1024) - magic.length;
  outer:
  for (var i = 0; i <= end; i++) {
    for (var j = 0; j < magic.length; j++) {
      if (bytes[i + j] != magic[j]) continue outer;
    }
    return true;
  }
  return false;
}

/// Podgląd PDF (MED-14): rozszerzenie `.pdf` albo typ `application/pdf` przy pliku bez
/// rozszerzenia, a po pobraniu sygnatura `%PDF-`. Plik `.pdf` z inną treścią dostaje
/// komunikat ekranu podglądu zamiast próby otwarcia.
final class PdfPreviewFormat extends PreviewFormat {
  const PdfPreviewFormat();

  @override
  bool matches(String extension, String? mimeType) =>
      extension == 'pdf' ||
      (extension.isEmpty &&
          (mimeType == 'application/pdf' || mimeType == 'application/x-pdf'));

  @override
  int get maxBytes => maxPdfPreviewBytes;

  @override
  bool accepts(Uint8List bytes) => looksLikePdf(bytes);

  @override
  Widget build(BuildContext context, PreviewContent content) =>
      PdfPreview(bytes: content.bytes, onLink: content.onLink);
}

/// Otwiera dokument z bajtów w pamięci (nic nie trafia na dysk) i pokazuje go w
/// [PdfDocumentView]. Dokument z hasłem: pytanie o hasło, komunikat po złym haśle,
/// anulowanie. Hasło żyje tylko w polu i w jednym wywołaniu PDFium, nie jest nigdzie
/// zapisywane ani wypisywane.
class PdfPreview extends StatefulWidget {
  const PdfPreview({required this.bytes, this.onLink, super.key});

  final Uint8List bytes;

  /// Link z dokumentu (po potwierdzeniu), ta sama droga co w wiadomościach.
  final void Function(String url, String? label)? onLink;

  @override
  State<PdfPreview> createState() => _PdfPreviewState();
}

enum _Stage { opening, password, locked, failed, ready }

/// Kolejne dokumenty muszą mieć różne nazwy: pdfrx łączy odwołania o tej samej nazwie.
int _documents = 0;

/// Dokumenty otwarte przez podgląd i jeszcze niezwolnione (testy zamykania).
@visibleForTesting
int get openPdfDocuments => _alive;
int _alive = 0;

/// Zwalnia dokument z PDFium (pamięć natywna) i odlicza go z [openPdfDocuments].
Future<void> _release(PdfDocument document) async {
  _alive--;
  await document.dispose();
}

class _PdfPreviewState extends State<PdfPreview> {
  _Stage _stage = _Stage.opening;
  PdfDocument? _document;

  /// Trwające pytanie PDFium o hasło (null w odpowiedzi: anulowanie).
  Completer<String?>? _request;
  bool _wrongPassword = false;
  final _password = TextEditingController();
  final _passwordFocus = FocusNode(debugLabel: 'PdfPreview.password');
  final _unlockFocus = FocusNode(debugLabel: 'PdfPreview.unlock');

  /// Numer otwarcia: wynik starszego (np. po zmianie bajtów) jest odrzucany.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  @override
  void didUpdateWidget(PdfPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) unawaited(_open());
  }

  @override
  void dispose() {
    _generation++;
    _answer(null);
    _password.clear();
    _password.dispose();
    _passwordFocus.dispose();
    _unlockFocus.dispose();
    // Plik mógł właśnie trafić do pamięci podręcznej: karty sprawdzą miniatury jeszcze raz.
    pdfThumbnailSources.value++;
    // Widok (dziecko) jest już zamknięty: dokument można zwolnić.
    if (_document case final document?) unawaited(_release(document));
    super.dispose();
  }

  Future<void> _open() async {
    final generation = ++_generation;
    _answer(null);
    final old = _document;
    setState(() {
      _stage = _Stage.opening;
      _document = null;
      _wrongPassword = false;
    });
    if (old != null) unawaited(_release(old));
    var asked = 0;
    try {
      await ensurePdfEngine();
      if (generation != _generation) return;
      final document = await PdfDocument.openData(
        widget.bytes,
        sourceName: 'flutchat-pdf-${++_documents}',
        // Cały plik w pamięci PDFium. Powyżej domyślnego 1 MB pdfrx czyta plik kawałkami
        // (zwykle po 512 B) przez wywołanie zwrotne do tego izolatu, a wątek PDFium czeka
        // na każdą odpowiedź. Izolat interfejsu, który rysuje klatki, odpowiada mniej więcej
        // raz na klatkę: podręcznik 10 MB to ok. 7300 odczytów przy samym otwarciu (ponad
        // minuta), a każda strona, tekst i szukanie dokładają następne. W teście widżetu
        // odpowiedź czeka w kolejce mikrozadań udawanego czasu, więc otwarcie stoi.
        maxSizeToCacheOnMemory: widget.bytes.length,
        // Pierwsza próba bez hasła; każde kolejne pytanie znaczy, że poprzednie było złe.
        passwordProvider: () => _ask(generation, wrong: asked++ > 0),
      );
      _alive++;
      if (!mounted || generation != _generation) {
        unawaited(_release(document));
        return;
      }
      setState(() {
        _document = document;
        _stage = _Stage.ready;
      });
    } on PdfPasswordException {
      if (mounted && generation == _generation) {
        setState(() => _stage = _Stage.locked);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_unlockFocus.context != null) _unlockFocus.requestFocus();
        });
      }
    } on Object catch (error) {
      // Bez treści błędu: może zawierać fragmenty dokumentu.
      debugPrint('Podgląd PDF: ${error.runtimeType}');
      if (mounted && generation == _generation) {
        setState(() => _stage = _Stage.failed);
      }
    }
  }

  Future<String?> _ask(int generation, {required bool wrong}) {
    if (!mounted || generation != _generation) return Future.value();
    final request = _request = Completer<String?>();
    setState(() {
      _stage = _Stage.password;
      _wrongPassword = wrong;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_passwordFocus.context != null) _passwordFocus.requestFocus();
    });
    return request.future;
  }

  void _answer(String? password) {
    final request = _request;
    _request = null;
    if (request != null && !request.isCompleted) request.complete(password);
  }

  void _submit() {
    final password = _password.text;
    if (password.isEmpty) return;
    _password.clear();
    setState(() => _stage = _Stage.opening);
    _answer(password);
  }

  void _cancel() {
    _password.clear();
    _answer(null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    switch (_stage) {
      case _Stage.opening:
        return Center(child: RcLoadingIndicator(label: l10n.previewPdfOpening));
      case _Stage.password:
        return _passwordForm(context);
      case _Stage.locked:
        return _PdfNotice(
          text: l10n.previewPdfLocked,
          action: RcButton(
            focusNode: _unlockFocus,
            onPressed: () => unawaited(_open()),
            child: Text(l10n.previewPdfEnterPassword),
          ),
        );
      case _Stage.failed:
        return _PdfNotice(text: l10n.previewPdfFailed, danger: true);
      case _Stage.ready:
        return PdfDocumentView(document: _document!, onLink: widget.onLink);
    }
  }

  Widget _passwordForm(BuildContext context) {
    final l10n = context.l10n;
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(m.spacing(24)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: m.spacing(400)),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _cancel,
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: m.spacing(16),
              children: [
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(
                    l10n.previewPdfPasswordTitle,
                    textAlign: TextAlign.center,
                    style: t.p2b.copyWith(color: c.fontTitlesLabels),
                  ),
                ),
                RcPasswordField(
                  controller: _password,
                  focusNode: _passwordFocus,
                  label: l10n.previewPdfPassword,
                  showLabel: l10n.loginShowPassword,
                  hideLabel: l10n.loginHidePassword,
                  // Hasło do pliku, nie do konta: bez podpowiedzi menedżera haseł.
                  autofillHints: null,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                ),
                if (_wrongPassword)
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      l10n.previewPdfPasswordWrong,
                      style: t.c1.copyWith(color: c.fontDanger),
                    ),
                  ),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: m.spacing(8),
                  runSpacing: m.spacing(8),
                  children: [
                    RcButton(
                      variant: RcButtonVariant.secondary,
                      onPressed: _cancel,
                      child: Text(l10n.cancel),
                    ),
                    ListenableBuilder(
                      listenable: _password,
                      builder: (context, _) => RcButton(
                        onPressed: _password.text.isEmpty ? null : _submit,
                        child: Text(l10n.previewPdfPasswordOpen),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Komunikat zamiast dokumentu (region na żywo) z opcjonalnym przyciskiem.
class _PdfNotice extends StatelessWidget {
  const _PdfNotice({required this.text, this.action, this.danger = false});

  final String text;
  final Widget? action;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    final t = RcTypography.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(m.spacing(24)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: m.spacing(480)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: m.spacing(16),
            children: [
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: t.p2.copyWith(
                    color: danger ? c.fontDanger : c.fontDefault,
                  ),
                ),
              ),
              ?action,
            ],
          ),
        ),
      ),
    );
  }
}
