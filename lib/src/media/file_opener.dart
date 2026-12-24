import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart' show OpenResult, ResultType;
import 'package:url_launcher/url_launcher.dart';

/// Wynik otwarcia pliku w innej aplikacji.
enum OpenOutcome {
  opened,

  /// Żadna aplikacja nie otwiera tego typu pliku: zostaje „Zapisz jako”.
  noApp,
  failed,
}

/// Otwieranie zapisanego pliku w aplikacji systemu (MED-06) za własnym interfejsem;
/// testy podają atrapę.
abstract interface class FileOpener {
  /// Czy pobrany plik da się otworzyć w innej aplikacji prosto z katalogu podręcznego
  /// (Android, iOS). Na komputerze plik najpierw trafia tam, gdzie wskaże użytkownik.
  bool get opensFromCache;

  Future<OpenOutcome> open(String path, {String? mimeType});
}

/// [FileOpener] systemu.
///
/// * Android i iOS: natywna część `open_filex` (jej kanał `open_file`). Na Androidzie adres
///   `content://` z dostawcy plików aplikacji (tylko katalog `flutchat-open` w pamięci
///   podręcznej) z prawem tylko do odczytu; na iOS okno „Otwórz w…”.
/// * Komputery: `url_launcher` z adresem `file://` (Linux: portal albo `xdg-open`,
///   Windows: ShellExecute, macOS: NSWorkspace).
///
/// `OpenFilex.open` z Darta nie wołamy: o gałęzi decyduje tam prawdziwy system
/// (`Platform.isAndroid`), a na komputerach uruchamia `cmd /c start <ścieżka>` (Windows,
/// `&` i `|` w nazwie pliku od innego użytkownika to dla `cmd` polecenia) albo
/// `xdg-open`. Kanał to dokładnie to, co `OpenFilex.open` robi na telefonie.
final class PlatformFileOpener implements FileOpener {
  const PlatformFileOpener({this._platform});

  final TargetPlatform? _platform;

  static const _channel = MethodChannel('open_file');

  bool get _mobile =>
      !kIsWeb &&
      switch (_platform ?? defaultTargetPlatform) {
        TargetPlatform.android || TargetPlatform.iOS => true,
        _ => false,
      };

  @override
  bool get opensFromCache => _mobile;

  @override
  Future<OpenOutcome> open(String path, {String? mimeType}) async {
    try {
      if (_mobile) {
        final raw = await _channel.invokeMethod<String>('open_file', {
          'file_path': path,
          'type': mimeType,
          'uti': null,
        });
        final result = OpenResult.fromJson(
          jsonDecode(raw ?? '{"type":-4,"message":""}') as Map<String, dynamic>,
        );
        return switch (result.type) {
          ResultType.done => OpenOutcome.opened,
          ResultType.noAppToOpen => OpenOutcome.noApp,
          _ => OpenOutcome.failed,
        };
      }
      return await launchUrl(Uri.file(path))
          ? OpenOutcome.opened
          : OpenOutcome.failed;
    } on Object catch (error) {
      debugPrint('Otwieranie pliku: ${error.runtimeType}');
      return OpenOutcome.failed;
    }
  }
}
