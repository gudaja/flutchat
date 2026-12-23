import 'dart:async';

import 'package:flutter/foundation.dart';

/// Zgoda na mikrofon.
enum MicPermission {
  granted,

  /// Odmowa; można zapytać ponownie.
  denied,

  /// Odmowa trwała: system już nie pyta, zmienić to można tylko w ustawieniach systemu
  /// (iOS, macOS po pierwszej odmowie; Android po „nie pytaj ponownie” albo drugiej odmowie;
  /// przeglądarka po zablokowaniu).
  permanentlyDenied,
}

/// Format nagrania.
enum VoiceFormat {
  /// AAC w kontenerze MP4 (`.m4a`): Android, iOS, macOS, Windows, Linux (przez ffmpeg) i Safari.
  /// Ten format nagrywa oficjalny klient mobilny; przeglądarki i aplikacje Rocket.Chat go
  /// odtwarzają.
  m4a('m4a', 'audio/mp4'),

  /// Opus w WebM: Chrome, Edge i Firefox (tam `record` nie nagrywa AAC).
  webm('webm', 'audio/webm'),

  /// WAV (PCM 16 bit): zapas, gdy nic innego nie działa; duże pliki.
  wav('wav', 'audio/wav');

  const VoiceFormat(this.extension, this.mimeType);

  final String extension;
  final String mimeType;
}

/// Nagranie nie powiodło się albo nie da się nagrywać.
final class VoiceRecorderException implements Exception {
  const VoiceRecorderException(this.message);

  /// Opis techniczny.
  final String message;

  @override
  String toString() => 'VoiceRecorderException: $message';
}

/// Gotowe nagranie: treść już w pamięci, plik tymczasowy usunięty.
@immutable
final class RecordedAudio {
  const RecordedAudio(this.bytes, this.format);

  final Uint8List bytes;
  final VoiceFormat format;
}

/// Nagrywarka za interfejsem; implementacja na `record`: `RecordVoiceEngine`, testy
/// podają atrapę.
///
/// Umowa o plikach: [stop] zwraca treść i usuwa plik tymczasowy, [cancel] i [dispose] go
/// usuwają. Po żadnej ścieżce plik nie zostaje na dysku.
abstract interface class VoiceRecorderEngine {
  /// Sprawdza zgodę i w razie potrzeby pyta o nią.
  Future<MicPermission> requestPermission();

  /// Zaczyna nagrywanie do nowego pliku tymczasowego; zwraca wybrany format. Rzuca
  /// [VoiceRecorderException], gdy nie da się nagrywać (brak mikrofonu, brak `parecord`
  /// i `ffmpeg` na Linuksie).
  Future<VoiceFormat> start();

  /// Kończy nagrywanie; null, gdy nic nie nagrano.
  Future<RecordedAudio?> stop();

  /// Przerywa nagrywanie i usuwa plik.
  Future<void> cancel();

  /// Poziom głośności 0–1 co [interval] w czasie nagrywania.
  Stream<double> levels(Duration interval);

  /// Rozmiar nagrania do tej pory w bajtach; null, gdy nieznany (web).
  Future<int?> recordedBytes();

  /// System sam zakończył nagrywanie (rozmowa telefoniczna, odłączony mikrofon, błąd).
  Stream<void> get interruptions;

  Future<void> dispose();
}
