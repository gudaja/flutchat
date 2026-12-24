import 'dart:async';
import 'dart:convert';

import 'package:flutchat/src/media/device_camera.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/temp_files.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pole wiadomości, z którego otwarto aparat: konto, pokój i wątek.
@immutable
final class CaptureTarget {
  const CaptureTarget({
    required this.accountKey,
    required this.rid,
    this.threadId,
  });

  final String accountKey;
  final String rid;
  final String? threadId;

  Map<String, Object?> toJson() => {
    'account': accountKey,
    'rid': rid,
    'thread': threadId,
  };

  static CaptureTarget? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final account = json['account'];
    final rid = json['rid'];
    final thread = json['thread'];
    if (account is! String || rid is! String) return null;
    return CaptureTarget(
      accountKey: account,
      rid: rid,
      threadId: thread is String ? thread : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CaptureTarget &&
      other.accountKey == accountKey &&
      other.rid == rid &&
      other.threadId == threadId;

  @override
  int get hashCode => Object.hash(accountKey, rid, threadId);
}

/// Zdjęcie albo film odzyskany po zamknięciu aplikacji przez system, z polem, do którego
/// należy.
@immutable
final class RecoveredCapture {
  const RecoveredCapture(this.target, this.files);

  final CaptureTarget target;
  final List<MediaSource> files;
}

/// Odzyskiwanie zdjęcia, gdy Android zamknie aplikację w czasie pracy aparatu (MED-10).
///
/// Przed otwarciem aparatu pole zapisuje, skąd go otwarto ([remember]); po powrocie zapis
/// znika ([forget]). Gdy aplikacja zaczyna od nowa, a zapis jest, [recover] pyta system
/// o zdjęcie (`retrieveLostData`) i trzyma je dla tego konta i pokoju ([pending]):
/// aplikacja otwiera ten pokój, a pole wiadomości pokazuje okno wysyłki ([take]). Bez
/// zapisu (nie wiadomo, do kogo) odzyskany plik jest usuwany, a nie wysyłany.
class CaptureRecovery extends ChangeNotifier {
  CaptureRecovery({
    required this._prefs,
    required this._camera,
    Future<void> Function(String? path)? discard,
  }) : _discard = discard ?? discardCapturedFile;

  /// Odzyskiwanie aplikacji (ustawia `main`); null w testach i poza telefonem.
  static CaptureRecovery? shared;

  static const _key = 'aparat.otwarty_z';

  final SharedPreferences _prefs;
  final DeviceCamera _camera;
  final Future<void> Function(String? path) _discard;
  RecoveredCapture? _pending;

  /// Odzyskane pliki czekające na swoje pole wiadomości.
  RecoveredCapture? get pending => _pending;

  /// Przed otwarciem aparatu albo galerii.
  Future<void> remember(CaptureTarget target) =>
      _prefs.setString(_key, jsonEncode(target.toJson()));

  /// Po powrocie z aparatu (także po rezygnacji i błędzie).
  Future<void> forget() => _prefs.remove(_key);

  /// Przy starcie aplikacji.
  Future<void> recover() async {
    final saved = _prefs.getString(_key);
    final List<MediaSource> files;
    try {
      files = await _camera.recoverLost();
    } on Object catch (error) {
      debugPrint('Aparat: odzyskanie (${error.runtimeType})');
      return;
    } finally {
      if (saved != null) await forget();
    }
    if (files.isEmpty) return;
    CaptureTarget? target;
    try {
      target = saved == null ? null : CaptureTarget.fromJson(jsonDecode(saved));
    } on FormatException {
      target = null;
    }
    if (target == null) {
      for (final file in files) {
        await _discard(file is DiskMediaSource ? file.path : null);
      }
      return;
    }
    _pending = RecoveredCapture(target, List.unmodifiable(files));
    notifyListeners();
  }

  /// Oddaje odzyskane pliki polu [target] (i zapomina je); null, gdy nie są dla niego.
  List<MediaSource>? take(CaptureTarget target) {
    final pending = _pending;
    if (pending == null || pending.target != target) return null;
    _pending = null;
    notifyListeners();
    return pending.files;
  }
}
