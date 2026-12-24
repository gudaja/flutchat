import 'dart:async';

import 'package:flutchat/src/e2ee/screens/e2ee_media.dart';
import 'package:flutchat/src/media/account_media.dart';
import 'package:flutchat/src/media/media_loader.dart';
import 'package:flutchat/src/preview/local_file.dart';
import 'package:flutchat/src/preview/preview_formats.dart';
import 'package:flutter/foundation.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Plik do podglądu: z wiadomości, listy plików pokoju albo zapisanego pobrania.
@immutable
final class PreviewFile {
  const PreviewFile({
    required this.name,
    this.media,
    this.link,
    this.size,
    this.mimeType,
    this.secret,
    this.localPath,
  });

  final String name;

  /// Konto pliku; null dla samego pliku na dysku (konto już zamknięte).
  final AccountMedia? media;

  /// Adres pliku na serwerze (`title_link`, `RoomFile.url`).
  final String? link;

  /// Rozmiar z serwera; null, gdy nieznany.
  final int? size;
  final String? mimeType;

  /// Klucz pliku z pokoju szyfrowanego: treść odszyfrowana tylko w pamięci.
  final E2eSecretLoader? secret;

  /// Zapisana kopia na dysku (menedżer pobrań); gdy jej nie ma, plik idzie z serwera.
  final String? localPath;
}

enum PreviewPhase { loading, ready, failed, cancelled, tooLarge }

enum PreviewProblem { network, forbidden, missing, corrupted, other }

/// Wczytanie pliku do podglądu na żądanie (użytkownik otworzył podgląd): najpierw zapisana
/// kopia, potem pamięć podręczna konta i kopie archiwum (ARC-03, przez `MediaLoader`),
/// na końcu serwer, z postępem i przerwaniem. Plik z pokoju szyfrowanego: na dysku tylko
/// szyfrogram, treść odszyfrowana w pamięci.
final class PreviewLoad extends ChangeNotifier {
  PreviewLoad(this.file, this.format);

  final PreviewFile file;
  final PreviewFormat format;

  PreviewPhase phase = PreviewPhase.loading;
  PreviewProblem? problem;
  int received = 0;
  int? total;
  Uint8List? bytes;

  /// Treść pasuje do formatu ([PreviewFormat.accepts]); inaczej podgląd pokazuje komunikat.
  bool accepted = true;
  RcCancelToken? _cancel;

  /// Serwer podał rozmiar ponad limit: pobieranie przerwane, to nie decyzja użytkownika.
  bool _overLimit = false;
  bool _disposed = false;

  /// Postęp 0–1; null, gdy rozmiar jest nieznany.
  double? get progress {
    final all = total;
    return all == null || all <= 0 ? null : (received / all).clamp(0, 1);
  }

  void _set(PreviewPhase value, [PreviewProblem? why]) {
    phase = value;
    problem = why;
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    if (phase == PreviewPhase.loading && _cancel != null) return;
    final cancel = _cancel = RcCancelToken();
    received = 0;
    total = file.size;
    bytes = null;
    accepted = true;
    _overLimit = false;
    _set(PreviewPhase.loading);
    // Wynik przerwanego albo zastąpionego wczytania już nic nie zmienia.
    void finish(PreviewPhase value, [PreviewProblem? why]) {
      if (_disposed || !identical(_cancel, cancel)) return;
      _cancel = null;
      _set(value, why);
    }

    try {
      final data = await _read(cancel);
      if (cancel.isCancelled && !_overLimit) return;
      if (data == null) return finish(PreviewPhase.tooLarge);
      if (!identical(_cancel, cancel)) return;
      accepted = format.accepts(data);
      bytes = data;
      finish(PreviewPhase.ready);
    } on RcCancelledException {
      finish(_overLimit ? PreviewPhase.tooLarge : PreviewPhase.cancelled);
    } on MediaTooLarge {
      finish(PreviewPhase.tooLarge);
    } on E2eException {
      finish(PreviewPhase.failed, PreviewProblem.corrupted);
    } on RcNetworkException {
      finish(PreviewPhase.failed, PreviewProblem.network);
    } on RcForbiddenException {
      finish(PreviewPhase.failed, PreviewProblem.forbidden);
    } on RcUnauthorizedException {
      finish(PreviewPhase.failed, PreviewProblem.forbidden);
    } on RcApiException catch (error) {
      finish(PreviewPhase.failed, switch (error.statusCode) {
        404 || 410 => PreviewProblem.missing,
        401 || 403 => PreviewProblem.forbidden,
        _ => PreviewProblem.other,
      });
    } on Object catch (error) {
      debugPrint('Podgląd pliku: ${error.runtimeType}');
      finish(PreviewPhase.failed, PreviewProblem.other);
    }
  }

  /// Treść albo null, gdy plik przekracza limit formatu.
  Future<Uint8List?> _read(RcCancelToken cancel) async {
    final max = format.maxBytes;
    final known = file.size;
    if (known != null && known > max) return null;
    final local = file.localPath;
    if (local != null) {
      final size = await LocalFiles.size(local);
      if (size != null) {
        if (size > max) return null;
        total = size;
        final data = await LocalFiles.read(local, maxBytes: max);
        if (data != null) {
          received = data.length;
          return data;
        }
      }
    }
    final media = file.media;
    final link = file.link;
    final url = link == null ? null : media?.urls.file(link);
    if (media == null || url == null) {
      throw const RcApiException('Podgląd: plik bez adresu', statusCode: 404);
    }
    void progress(int got, int? all) {
      received = got;
      total = all ?? total;
      // Także bez długości z serwera: przerwanie od razu po przekroczeniu limitu.
      if ((all != null && all > max) || got > max) {
        _overLimit = true;
        cancel.cancel();
      }
      if (!_disposed) notifyListeners();
    }

    final Uint8List data;
    final secretLoader = file.secret;
    if (secretLoader != null) {
      final secret = await secretLoader();
      if (secret == null) {
        throw const E2eFileIntegrityException('Podgląd: brak klucza pliku');
      }
      data = (await media.loader.loadDecrypted(
        url,
        secret,
        contentType: file.mimeType,
        onProgress: progress,
        cancel: cancel,
      )).bytes;
    } else {
      data = (await media.loader.load(
        url,
        onProgress: progress,
        cancel: cancel,
      )).bytes;
    }
    if (data.length > max) return null;
    return data;
  }

  /// Przerywa wczytywanie od razu (wynik trwającego żądania zostanie pominięty).
  void cancel() {
    final token = _cancel;
    if (token == null) return;
    _cancel = null;
    token.cancel();
    if (phase == PreviewPhase.loading) _set(PreviewPhase.cancelled);
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel?.cancel();
    super.dispose();
  }
}
