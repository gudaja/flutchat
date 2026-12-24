import 'dart:io';

import 'package:flutchat/src/media/temp_files_io.dart';

/// Katalog podręczny pdfrx: podkatalog plików do otwarcia z numerem procesu, więc znika przy
/// następnym starcie (`sweepOpenedFiles`). Podgląd go nie używa i nie tworzy (patrz
/// `ensurePdfEngine`).
String? pdfCacheDirectory() =>
    '${openFilesRoot()}${Platform.pathSeparator}$pid-pdfrx';
