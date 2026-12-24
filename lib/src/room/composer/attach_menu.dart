import 'dart:async';

import 'package:flutchat/src/app/l10n.dart';
import 'package:flutchat/src/media/capture_recovery.dart';
import 'package:flutchat/src/media/device_camera.dart';
import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/temp_files.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Skąd dołączyć plik w polu wiadomości.
enum AttachSource { photo, video, gallery, files }

/// Na telefonie menu „Zrób zdjęcie”, „Nagraj film”, „Zdjęcia i filmy”, „Pliki” (jak
/// w aplikacji mobilnej oryginału); na komputerze i w przeglądarce od razu wybór plików.
/// [button] to kontekst przycisku spinacza. Null, gdy menu zamknięto bez wyboru.
Future<AttachSource?> chooseAttachSource(
  BuildContext button,
  DeviceCamera camera,
) async {
  if (!camera.supported) return AttachSource.files;
  final l10n = button.l10n;
  return showRcMenu<AttachSource>(
    context: button,
    semanticLabel: l10n.composerAttach,
    sections: [
      RcMenuSection(
        items: [
          RcMenuItem(
            value: AttachSource.photo,
            label: l10n.attachTakePhoto,
            icon: RcIcons.camera,
          ),
          RcMenuItem(
            value: AttachSource.video,
            label: l10n.attachRecordVideo,
            icon: RcIcons.video,
          ),
          RcMenuItem(
            value: AttachSource.gallery,
            label: l10n.attachGallery,
            icon: RcIcons.image,
          ),
          RcMenuItem(
            value: AttachSource.files,
            label: l10n.attachFiles,
            icon: RcIcons.file,
          ),
        ],
      ),
    ],
  );
}

/// Zdjęcie, film albo pliki z galerii do okna wysyłki. Przed aparatem zapisuje pole
/// [target] w [recovery], żeby zdjęcie wróciło tutaj, gdy Android zamknie aplikację.
/// Odmowę i brak aparatu zgłasza przez [onError] zrozumiałym zdaniem; pusta lista, gdy
/// nic nie wybrano.
Future<List<MediaSource>> captureForUpload(
  AppLocalizations l10n,
  DeviceCamera camera,
  CaptureKind kind, {
  required void Function(String message) onError,
  CaptureRecovery? recovery,
  CaptureTarget? target,
}) async {
  if (recovery != null && target != null) await recovery.remember(target);
  try {
    return await camera.capture(kind);
  } on CaptureDenied catch (denied) {
    onError(
      denied.kind == CaptureKind.gallery
          ? l10n.attachPhotosDenied
          : l10n.attachCameraDenied,
    );
  } on CaptureUnavailable {
    onError(l10n.attachNoCamera);
  } on Object catch (error) {
    debugPrint('Aparat: ${error.runtimeType}');
    onError(l10n.composerPickFailed);
  } finally {
    await recovery?.forget();
  }
  return const [];
}

/// Usuwa pliki z aparatu, których użytkownik nie wysłał (rezygnacja w oknie wysyłki albo
/// usunięta pozycja). Pliki wybrane z dysku zostają nietknięte.
Future<void> discardUnsent(
  List<MediaSource> offered,
  Iterable<MediaSource> sent,
) async {
  final kept = sent.toSet();
  for (final file in offered) {
    if (kept.contains(file) || file is! DiskMediaSource) continue;
    await discardCapturedFile(file.path);
  }
}

/// Odzyskane zdjęcie dla pola [target]: zaraz po zbudowaniu pola i gdy odzyskanie skończy
/// się później (pokój otwarty, zanim system oddał zdjęcie).
final class RecoveredCaptureInbox {
  RecoveredCaptureInbox({
    required this.recovery,
    required this.target,
    required this.onFiles,
  }) {
    recovery?.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  final CaptureRecovery? recovery;
  final CaptureTarget target;
  final void Function(List<MediaSource> files) onFiles;
  bool _disposed = false;

  void _check() {
    if (_disposed) return;
    final files = recovery?.take(target);
    if (files != null && files.isNotEmpty) onFiles(files);
  }

  void dispose() {
    _disposed = true;
    recovery?.removeListener(_check);
  }
}
