import 'package:flutchat/src/app/failures.dart';
import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rc_core/rc_core.dart';

enum ServerStatus { idle, checking, ready, failed }

@immutable
final class ServerState {
  const ServerState({
    this.status = ServerStatus.idle,
    this.address = '',
    this.server,
    this.failure,
    this.certificate,
  });

  final ServerStatus status;

  /// Adres wpisany przez użytkownika albo zapamiętany.
  final String address;

  /// Rozpoznany serwer, gdy [status] to [ServerStatus.ready].
  final ServerInfo? server;
  final Failure? failure;

  /// Certyfikat wpisanego hosta odrzucony przy ostatnim sprawdzeniu ([ServerStatus.failed]):
  /// ekran pyta o zgodę.
  final CertificateRejection? certificate;

  @override
  bool operator ==(Object other) =>
      other is ServerState &&
      other.status == status &&
      other.address == address &&
      other.server == server &&
      other.failure == failure &&
      other.certificate == certificate;

  @override
  int get hashCode =>
      Object.hash(status, address, server, failure, certificate);

  @override
  String toString() =>
      'ServerState($status, $address, $server, $failure, $certificate)';
}

/// Wybór serwera: sprawdzenie adresu przed logowaniem.
///
/// Z [trust] (KS-13) błąd sieci, przy którym wpisany host pokazał certyfikat niezaufany,
/// trafia do [ServerState.certificate]. Certyfikat innego hosta (np. celu przekierowania)
/// nie jest proponowany do zgody.
class ServerCubit extends Cubit<ServerState> {
  ServerCubit(this._api, {Uri? initialServer, this._onServerReady, this.trust})
    : super(ServerState(address: _displayAddress(initialServer)));

  final RcServerApi _api;
  final void Function(Uri baseUrl)? _onServerReady;
  final CertificateTrust? trust;

  /// Sprawdza, czy pod adresem działa Rocket.Chat.
  Future<void> check(String address) async {
    if (state.status == ServerStatus.checking) return;
    final trimmed = address.trim();
    final invalid = _validate(trimmed);
    if (invalid != null) {
      emit(
        ServerState(
          status: ServerStatus.failed,
          address: trimmed,
          failure: Failure(invalid),
        ),
      );
      return;
    }
    emit(ServerState(status: ServerStatus.checking, address: trimmed));
    final started = DateTime.now();
    try {
      final server = await _api.discover(trimmed);
      if (isClosed) return;
      emit(
        ServerState(
          status: ServerStatus.ready,
          address: trimmed,
          server: server,
        ),
      );
      _onServerReady?.call(server.baseUrl);
    } on RcException catch (error) {
      if (isClosed) return;
      emit(
        ServerState(
          status: ServerStatus.failed,
          address: trimmed,
          failure: Failure.fromRc(error),
          certificate: error is RcNetworkException
              ? _rejection(trimmed, started)
              : null,
        ),
      );
    }
  }

  /// Zapisuje zgodę na certyfikat z [ServerState.certificate] i sprawdza adres jeszcze raz.
  Future<void> trustCertificate(CertificateRejection rejection) async {
    final trust = this.trust;
    if (trust == null || rejection != state.certificate) return;
    await trust.trust(rejection.details);
    if (isClosed) return;
    await check(state.address);
  }

  CertificateRejection? _rejection(String address, DateTime since) {
    final trust = this.trust;
    if (trust == null) return null;
    final withScheme = address.contains('://') ? address : 'https://$address';
    final host = Uri.tryParse(withScheme)?.host;
    if (host == null || host.isEmpty) return null;
    return trust.lastRejection(host: host, since: since);
  }

  /// Powrót do wyboru serwera; adres zostaje do poprawienia.
  void change() => emit(ServerState(address: state.address));

  /// Wybór serwera nowego konta: pole od pustego adresu, jak w oryginale. Dopisanie do
  /// adresu poprzedniego serwera dawałoby zły adres.
  void startNew() => emit(const ServerState());

  static String _displayAddress(Uri? server) {
    if (server == null) return '';
    final text = server.toString();
    return server.scheme == 'https' ? text.substring('https://'.length) : text;
  }

  // Wstępna kontrola bez sieci; resztę (np. czy domena istnieje) sprawdza serwer.
  static FailureKind? _validate(String address) {
    if (address.isEmpty) return FailureKind.emptyAddress;
    if (address.contains(RegExp(r'\s'))) return FailureKind.invalidAddress;
    final withScheme = address.contains('://') ? address : 'https://$address';
    final uri = Uri.tryParse(withScheme);
    if (uri == null ||
        uri.host.isEmpty ||
        !const {'http', 'https'}.contains(uri.scheme)) {
      return FailureKind.invalidAddress;
    }
    return null;
  }
}
