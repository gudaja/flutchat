import 'package:rc_core/src/cancellation.dart';
import 'package:rc_core/src/errors.dart';
import 'package:rc_core/src/json.dart';
import 'package:rc_core/src/models/media.dart';

/// Odpowiedź z treścią zasobu, czytaną strumieniem.
final class MediaResponse {
  const MediaResponse({
    required this.body,
    this.contentType,
    this.length,
    this.fileName,
    this.url,
  });

  /// Treść; można ją czytać tylko raz. Błąd w trakcie czytania to [RcException].
  final Stream<List<int>> body;

  /// Typ MIME bez parametrów, małymi literami, np. `image/png`.
  final String? contentType;

  /// Rozmiar z nagłówka `Content-Length`; null, gdy nieznany.
  final int? length;

  /// Nazwa z nagłówka `Content-Disposition`; null, gdy jej nie ma.
  final String? fileName;

  /// Adres, spod którego przyszła treść (po przekierowaniach, bez tokenu); null, gdy nieznany.
  final Uri? url;
}

/// Pobieranie plików, awatarów i obrazków emoji z serwera.
///
/// Adresy podaje się bez tokenu. Klient sam dołącza dane logowania, ale tylko do hosta serwera
/// i jego CDN ([isTrusted]); obcy adres, także po przekierowaniu, nigdy ich nie dostaje. Tokenu
/// nie ma w komunikatach błędów.
abstract interface class RcMediaClient {
  /// Czy pod ten adres wolno wysłać dane logowania.
  bool isTrusted(Uri url);

  /// Otwiera zasób. Rzuca [RcException]: brak dostępu to [RcForbiddenException], brak pliku
  /// [RcApiException] z `statusCode` 404, przerwanie [RcCancelledException].
  Future<MediaResponse> open(Uri url, {RcCancelToken? cancel});
}

/// Własne emoji serwera zapamiętane w bazie konta i ostatnio używane emoji.
///
/// Osobny kontrakt (a nie część `AccountRepository`), żeby atrapy konta nie musiały go znać.
abstract interface class EmojiRepository {
  /// Własne emoji serwera: najpierw zapamiętane w bazie, potem każda zmiana.
  Stream<List<CustomEmoji>> watchCustomEmoji();

  /// Pobiera zmiany od ostatniego odświeżenia (za pierwszym razem wszystkie). Konto robi to samo
  /// po każdym połączeniu; ta metoda jest dla ręcznego odświeżenia.
  Future<void> refreshCustomEmoji();

  /// Ostatnio używane kody emoji (bez dwukropków), od najnowszego.
  Future<List<String>> recentEmoji();

  /// Zapisuje listę ostatnio używanych (od najnowszego). Błąd zapisu nie trafia do wywołującego.
  void saveRecentEmoji(List<String> codes);
}

/// Wysyłki plików przerwane zamknięciem aplikacji, w bazie konta: id zadania → opis wysyłki
/// (JSON aplikacji). Wylogowanie je usuwa.
///
/// Osobny kontrakt (a nie część `AccountRepository`), żeby atrapy konta nie musiały go znać.
abstract interface class PendingUploadRepository {
  Future<Map<String, Json>> readPendingUploads();

  /// Zapisuje wysyłkę; null usuwa. Błąd zapisu nie trafia do wywołującego.
  void savePendingUpload(String id, Json? upload);
}
