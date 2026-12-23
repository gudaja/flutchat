import 'dart:typed_data';

import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:rc_core/src/contracts/rest_api.dart';

/// Propozycja awatara z usług OAuth konta (`users.getAvatarSuggestion`).
@immutable
final class AvatarSuggestion {
  const AvatarSuggestion({
    required this.service,
    required this.url,
    required this.image,
  });

  /// Nazwa usługi, np. `google`.
  final String service;

  /// Adres obrazu u usługi; ustawia się go jak awatar z adresu.
  final Uri url;

  /// Obraz pobrany przez serwer, do podglądu.
  final Uint8List image;

  @override
  bool operator ==(Object other) =>
      other is AvatarSuggestion && other.service == service && other.url == url;

  @override
  int get hashCode => Object.hash(service, url);

  @override
  String toString() => 'AvatarSuggestion($service)';
}

/// Operacje na własnym koncie spoza profilu (PRF-03, PRF-05, PRF-07, KS-16).
///
/// Osobny kontrakt obok [RcRestApi]: implementuje go `DioRestApi`.
abstract interface class RcOwnAccountApi {
  /// Ponownie wysyła link potwierdzający adres (`users.sendConfirmationEmail`). Serwer zawsze
  /// odpowiada sukcesem, a wiadomość wysyła tylko na niepotwierdzony adres konta.
  Future<void> sendVerificationEmail(String email);

  /// Kończy wszystkie inne sesje konta (`users.logoutOtherClients`); bieżący token zostaje.
  Future<void> logoutOtherClients();

  /// Usuwa własne konto (`users.deleteOwnAccount`). [passwordOrUsername]: hasło, a przy koncie
  /// bez hasła nazwa użytkownika; idzie jako SHA-256. Jedyny właściciel pokoi bez
  /// [confirmRelinquish] dostaje `RcLastOwnerException`; zły składnik to `RcApiException`
  /// z kodem `error-invalid-password` albo `error-invalid-username`.
  Future<void> deleteOwnAccount(
    String passwordOrUsername, {
    bool confirmRelinquish = false,
  });

  /// Propozycje awatara z usług konta; pusta lista, gdy ich nie ma.
  Future<List<AvatarSuggestion>> avatarSuggestions();
}
