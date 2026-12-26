import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/downloads/download_log.dart';
import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/dialog_titles.dart';
import 'package:flutchat/src/media/file_media_source.dart';
import 'package:flutchat/src/media/file_opener.dart';
import 'package:flutchat/src/media/temp_files.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_rest/rc_rest.dart' show safeFileName;
import 'package:rc_ui/rc_ui.dart';
import 'package:url_launcher/url_launcher.dart';

// Ikony w jednym miejscu: później może je zastąpić font ikon Rocket.Chat.
abstract final class _Icons {
  static const download = RcIcons.download;
  static const cancel = RcIcons.cross;
  static const open = RcIcons.squareArrowUpRight;
  static const folder = RcIcons.folder;
}

/// Rozszerzenia programów i skryptów: system by je uruchomił, więc po pobraniu nie ma
/// „Otwórz”, tylko folder i ostrzeżenie.
final _programExtensions = {
  ...'apk app appimage application appref-ms appx bat bin chm cmd com command cpl deb'
      .split(' '),
  ...'desktop dll dmg exe hta inf jar jnlp js jse ksh lnk msc msi msix msp pif pkg pl'
      .split(' '),
  ...'ps1 psm1 py rb reg rpm run scf scpt scr sh terminal tool url vb vbe vbs workflow'
      .split(' '),
  ...'ws wsf wsh zsh'.split(' '),
  // Windows: skrypty PowerShell, Pythona i COM, skróty ustawień i wyszukiwania, dodatki
  // Excela, instalatory aktualizacji i pakietów.
  ...'ade adp appinstaller diagcab gadget ins isp library-ms mde msh msh1 msh2'
      .split(' '),
  ...'msh1xml msh2xml mshxml mst msu ps1xml ps2 ps2xml psc1 psc2 psd1 pyc pyo'
      .split(' '),
  ...'pyw pyz pyzw sct searchconnector-ms settingcontent-ms shb shs wsc xbap xll'
      .split(' '),
  // macOS (skrót do pliku, pakiety instalatora, dodatki systemu), Android (pakiety
  // dzielone) i Linux (instalacja z Flathub i Snap Store).
  ...'action fileloc inetloc mpkg osax prefpane apkm apks xapk flatpak flatpakref'
      .split(' '),
  ...'flatpakrepo snap'.split(' '),
};

/// Czy plik o nazwie [fileName] system by uruchomił zamiast otworzyć. Sprawdza też nazwę
/// po oczyszczeniu ([safeFileName]), bo pod nią plik trafia na dysk: „x.js” z niewidocznym
/// znakiem kierunku albo sterującym w rozszerzeniu zapisuje się jako „x.js”.
bool isProgramFile(String fileName) =>
    _hasProgramExtension(fileName) ||
    _hasProgramExtension(safeFileName(fileName) ?? '');

bool _hasProgramExtension(String fileName) {
  // Windows pomija końcowe kropki i spacje: „a.exe.” zapisuje się jako „a.exe”.
  final name = fileName.replaceFirst(RegExp(r'[. ]+$'), '');
  final dot = name.lastIndexOf('.');
  return dot >= 0 &&
      _programExtensions.contains(name.substring(dot + 1).toLowerCase());
}

enum DownloadPhase { idle, downloading, done, failed }

/// Pobieranie jednego pliku z wiadomości: okno zapisu systemu, potem treść strumieniem,
/// z postępem i przerwaniem. Każde pobranie, którego treść poszła (po wyborze miejsca),
/// trafia na listę pobrań konta (`AccountMedia.downloads`, SYS-09). Na web przeglądarka pobiera plik z linku (z tokenem w adresie,
/// jak oryginał), bez postępu.
///
/// Trwa do końca albo do przerwania przyciskiem: kafelek przewinięty poza ekran, inny obraz
/// w podglądzie i zamknięty podgląd go nie przerywają. Widżety biorą je przez
/// [FileDownload.of], więc kafelek i podgląd tego samego pliku pokazują ten sam postęp,
/// także po powrocie.
final class FileDownload extends ChangeNotifier implements DownloadHandle {
  FileDownload({
    required this.media,
    required this.link,
    required this.fileName,
    this.mimeType,
    this.size,
    this.secret,
    this.secretJson,
    this.opener = const PlatformFileOpener(),
  });

  /// Wspólne pobieranie [link] na koncie [media].
  factory FileDownload.of(
    AccountMedia media,
    String link, {
    required String fileName,
    String? mimeType,
    int? size,
    E2eSecretLoader? secret,
    Json? secretJson,
    FileOpener opener = const PlatformFileOpener(),
  }) {
    final shared = _shared[media] ??= {};
    if (shared[link]?.target case final existing?) return existing;
    final created = FileDownload(
      media: media,
      link: link,
      fileName: fileName,
      mimeType: mimeType,
      size: size,
      secret: secret,
      secretJson: secretJson,
      opener: opener,
    );
    shared
      ..removeWhere((_, ref) => ref.target == null)
      ..[link] = WeakReference(created);
    return created;
  }

  /// Słabe odwołania: nieużywane pobieranie znika z ostatnim widżetem, a trwające trzyma
  /// przy życiu jego [start].
  static final _shared = Expando<Map<String, WeakReference<FileDownload>>>();

  final AccountMedia media;

  /// `title_link` (albo inny adres pliku) z załącznika.
  final String link;
  final String fileName;
  final String? mimeType;

  /// Rozmiar z wiadomości: postęp, gdy serwer nie poda długości odpowiedzi.
  final int? size;

  /// Klucz pliku szyfrowanego end-to-end: zapisany plik jest odszyfrowany, a na web nie idzie
  /// przez przeglądarkę (pobrałaby szyfrogram).
  final E2eSecretLoader? secret;

  /// Źródło [secret] (`encryption` i `hashes`) zapisywane we wpisie listy pobrań, żeby
  /// ponowić pobranie po restarcie.
  final Json? secretJson;

  /// Następne pobranie zastępuje ten wpis listy pobrań (ponowienie z listy).
  String? retryOf;

  /// Wpis listy pobrań trwającego pobrania.
  String? _record;

  /// Otwieranie zapisanego pliku w innej aplikacji (MED-06).
  final FileOpener opener;

  /// Ostatnie otwarcie: żadna aplikacja nie otwiera tego pliku (zostaje „Zapisz jako”).
  bool noApp = false;

  /// Ostatnie pobranie przerwał błąd odszyfrowania (plik uszkodzony albo podmieniony).
  bool corrupted = false;

  DownloadPhase phase = DownloadPhase.idle;

  /// Gdzie zapisano plik; null przed zapisem i na web (plik u przeglądarki).
  Uri? savedTo;

  /// Ostatnie otwarcie pliku albo folderu się nie udało.
  bool openFailed = false;
  int received = 0;
  int? total;
  RcCancelToken? _cancel;

  /// Postęp 0–1; null, gdy serwer nie podał rozmiaru.
  double? get progress {
    final all = total;
    return all == null || all <= 0 ? null : (received / all).clamp(0, 1);
  }

  bool get available => media.urls.file(link) != null;

  /// Program według nazwy załącznika albo zapisanego pliku (w oknie zapisu można ją
  /// zmienić).
  bool get isProgram =>
      isProgramFile(fileName) ||
      isProgramFile(safeFileName(fileName) ?? '') ||
      isProgramFile(savedTo?.pathSegments.lastOrNull ?? '');

  /// Telefon: plik pobiera się do pamięci podręcznej aplikacji i otwiera w innej aplikacji
  /// (bez okna zapisu). Programów nie: tylko „Zapisz jako”.
  bool get opensHere => opener.opensFromCache && !isProgram && available;

  /// Zapisany plik można otworzyć w programie systemu (program tylko z folderu).
  ///
  /// Na Androidzie `file_picker` zwraca samą ścieżkę z adresu dokumentu (bez schematu
  /// i dostawcy): takiego miejsca nie da się otworzyć, więc przycisku nie ma.
  bool get canOpen =>
      phase == DownloadPhase.done &&
      (savedTo?.hasScheme ?? false) &&
      !isProgram;

  /// Folder pliku w menedżerze plików: tylko na komputerze, gdzie zapis daje ścieżkę.
  bool get canShowFolder =>
      phase == DownloadPhase.done &&
      savedTo?.scheme == 'file' &&
      !kIsWeb &&
      const {
        TargetPlatform.linux,
        TargetPlatform.macOS,
        TargetPlatform.windows,
      }.contains(defaultTargetPlatform);

  Future<void> open() async {
    if (!canOpen) return;
    final saved = savedTo!;
    if (saved.scheme == 'file') return _openFile(saved.toFilePath());
    await _launch(saved);
  }

  /// Telefon: pobranie do pamięci podręcznej i otwarcie albo samo otwarcie już pobranego.
  Future<void> openHere() async {
    if (!opensHere) return;
    if (canOpen) return open();
    await start(here: true);
  }

  Future<void> _openFile(String path) async {
    final outcome = await opener.open(path, mimeType: mimeType);
    final failed = outcome == OpenOutcome.failed;
    final missing = outcome == OpenOutcome.noApp;
    if (openFailed != failed || noApp != missing) {
      openFailed = failed;
      noApp = missing;
      notifyListeners();
    }
  }

  Future<void> showInFolder() async {
    if (canShowFolder) await _launch(savedTo!.resolve('.'));
  }

  Future<void> _launch(Uri uri) async {
    bool opened;
    try {
      opened = await launchUrl(uri);
    } on Object {
      opened = false;
    }
    if (openFailed != !opened) {
      openFailed = !opened;
      notifyListeners();
    }
  }

  void _set(DownloadPhase value) {
    phase = value;
    notifyListeners();
  }

  /// Pobiera plik: przez okno zapisu albo z [here] do pamięci podręcznej aplikacji
  /// i od razu otwiera ([opensHere]).
  Future<void> start({bool here = false}) async {
    final url = media.urls.file(link);
    if (url == null || phase == DownloadPhase.downloading) return;
    final secret = this.secret;
    if (kIsWeb && secret == null) {
      await launchUrl(media.urls.withCredentials(url, media.session));
      return;
    }
    if (here && !opensHere) return;
    final cancel = _cancel = RcCancelToken();
    corrupted = false;
    openFailed = false;
    noApp = false;
    try {
      final key = await secret?.call();
      // Skrót sprawdza strumień na końcu; błąd usuwa nowy plik (`saveFileFromStream`).
      final body = key == null
          ? _body(url, cancel, here: here)
          : decryptFileStream(_body(url, cancel, here: here), key);
      final saved = savedTo = here ? await _saveHere(body) : await _save(body);
      // Na web okno zapisu nie zwraca miejsca: plik idzie do pobranych przeglądarki.
      final done = saved != null || kIsWeb;
      _set(done ? DownloadPhase.done : DownloadPhase.idle);
      _log(
        (log, id) => done ? log.finished(id, savedTo: saved) : log.discard(id),
      );
      if (here && saved != null) await _openFile(saved.toFilePath());
    } on RcCancelledException {
      _set(DownloadPhase.idle);
      _log((log, id) => log.cancelled(id));
    } on E2eException {
      corrupted = true;
      _set(DownloadPhase.failed);
      _log((log, id) => log.failed(id, corrupted: true));
    } on Object {
      final cancelled = cancel.isCancelled;
      _set(cancelled ? DownloadPhase.idle : DownloadPhase.failed);
      _log((log, id) => cancelled ? log.cancelled(id) : log.failed(id));
    }
  }

  /// Kończy wpis listy pobrań trwającego pobrania.
  void _log(void Function(DownloadLog log, String id) end) {
    final id = _record;
    _record = null;
    if (id != null) end(media.downloads, id);
  }

  @override
  void cancel() => _cancel?.cancel();

  /// Treść pobierana dopiero, gdy okno zapisu po nią sięgnie (po wyborze miejsca).
  Stream<Uint8List> _body(
    Uri url,
    RcCancelToken cancel, {
    required bool here,
  }) async* {
    received = 0;
    total = null;
    _set(DownloadPhase.downloading);
    final log = media.downloads;
    final id = _record = log.started(
      handle: this,
      link: link,
      name: fileName,
      mimeType: mimeType,
      size: size,
      here: here,
      secret: secretJson,
      replaces: retryOf,
    );
    retryOf = null;
    final response = await media.client.open(url, cancel: cancel);
    total = response.length ?? size;
    log.progress(id, 0, total);
    await for (final chunk in response.body.takeWhile(
      (_) => !cancel.isCancelled,
    )) {
      received += chunk.length;
      log.progress(id, received, total);
      notifyListeners();
      yield chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    }
    if (cancel.isCancelled) {
      throw RcCancelledException('GET ${url.path}: przerwano');
    }
  }

  /// Do pamięci podręcznej aplikacji pod oczyszczoną nazwą (bez katalogów i znaków
  /// kierunku tekstu). Plik z pokoju szyfrowanego leży tam odszyfrowany do wylogowania albo
  /// następnego uruchomienia (`deleteOpenedFiles`, `sweepOpenedFiles`).
  Future<Uri> _saveHere(Stream<Uint8List> data) async {
    final path = await createOpenTarget(safeFileName(fileName) ?? 'file');
    await saveStreamToFile(data, path);
    return Uri.file(path);
  }

  Future<Uri?> _save(Stream<Uint8List> data) async {
    final mime = mimeType ?? 'application/octet-stream';
    if (FilePicker.supportsSaveFileFromStream) {
      return FilePicker.saveFileFromStream(
        dialogTitle: DialogTitles.save,
        fileName: fileName,
        data: data,
        mimeType: mime,
      );
    }
    // Bez zapisu strumieniem okno potrzebuje od razu całej treści.
    final bytes = BytesBuilder(copy: false);
    await data.forEach(bytes.add);
    return FilePicker.saveFile(
      dialogTitle: DialogTitles.save,
      fileName: fileName,
      bytes: bytes.takeBytes(),
      mimeType: mime,
    );
  }
}

/// Stan pobierania jednym wierszem; null, gdy nic się nie dzieje.
String? downloadStatusText(AppLocalizations l10n, FileDownload download) =>
    switch (download.phase) {
      DownloadPhase.idle => null,
      DownloadPhase.downloading => switch (download.progress) {
        final p? => l10n.contentDownloadProgress((p * 100).floor()),
        null => l10n.contentDownloading,
      },
      DownloadPhase.done when download.noApp => l10n.contentFileNoApp,
      DownloadPhase.done when download.openFailed => l10n.contentFileOpenFailed,
      DownloadPhase.done when download.isProgram =>
        l10n.contentDownloadDoneProgram,
      DownloadPhase.done => l10n.contentDownloadDone,
      DownloadPhase.failed when download.corrupted => l10n.e2eFileCorrupted,
      DownloadPhase.failed => l10n.contentDownloadFailed,
    };

/// Przycisk pobrania, w trakcie pobierania przerwania, po zapisie otwarcia pliku i jego
/// folderu (o ile system na to pozwala).
class DownloadButton extends StatelessWidget {
  const DownloadButton({
    required this.download,
    this.size = RcIconButtonSize.normal,
    super.key,
  });

  final FileDownload download;
  final RcIconButtonSize size;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: download,
      builder: (context, _) {
        if (download.phase == DownloadPhase.downloading) {
          return RcIconButton(
            icon: _Icons.cancel,
            semanticLabel: l10n.contentDownloadCancel,
            size: size,
            onPressed: download.cancel,
          );
        }
        // Telefon: „Otwórz plik” (pobranie do pamięci aplikacji i inna aplikacja) obok
        // „Pobierz” (okno zapisu systemu, także gdy żadna aplikacja pliku nie otwiera).
        if (download.opener.opensFromCache) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (download.opensHere)
                RcIconButton(
                  icon: _Icons.open,
                  semanticLabel: l10n.contentFileOpen,
                  size: size,
                  onPressed: () => unawaited(download.openHere()),
                ),
              RcIconButton(
                icon: _Icons.download,
                semanticLabel: l10n.contentDownload,
                size: size,
                onPressed: download.available ? download.start : null,
              ),
            ],
          );
        }
        if (download.canOpen || download.canShowFolder) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (download.canOpen)
                RcIconButton(
                  icon: _Icons.open,
                  semanticLabel: l10n.contentFileOpen,
                  size: size,
                  onPressed: () => unawaited(download.open()),
                ),
              if (download.canShowFolder)
                RcIconButton(
                  icon: _Icons.folder,
                  semanticLabel: l10n.contentFileShowInFolder,
                  size: size,
                  onPressed: () => unawaited(download.showInFolder()),
                ),
            ],
          );
        }
        return RcIconButton(
          icon: _Icons.download,
          semanticLabel: l10n.contentDownload,
          size: size,
          onPressed: download.available ? download.start : null,
        );
      },
    );
  }
}

/// Pasek postępu pobierania (na dole karty pliku); bez pobierania nie zajmuje miejsca.
class DownloadProgressBar extends StatelessWidget {
  const DownloadProgressBar({required this.download, super.key});

  final FileDownload download;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final m = RcMetrics.of(context);
    return ListenableBuilder(
      listenable: download,
      builder: (context, _) {
        if (download.phase != DownloadPhase.downloading) {
          return const SizedBox.shrink();
        }
        return SizedBox(
          height: m.borderMedium,
          child: ColoredBox(
            color: c.strokeExtraLight,
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              // Bez rozmiaru pliku pasek jest pełny: widać, że coś trwa.
              widthFactor: download.progress ?? 1,
              child: ColoredBox(color: c.primary.background),
            ),
          ),
        );
      },
    );
  }
}
