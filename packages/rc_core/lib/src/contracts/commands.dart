import 'package:rc_core/src/contracts/rest_api.dart';
import 'package:rc_core/src/errors.dart';
import 'package:rc_core/src/models/commands.dart';

/// Komendy slash na serwerze (`commands.*`, Rocket.Chat 9.1.2).
///
/// Osobny kontrakt obok [RcRestApi]: implementuje go `DioRestApi`. Błędy jak w [RcRestApi]
/// ([RcException]); nieznana komenda i zły wątek to [RcApiException] bez kodu z komunikatem
/// z [CommandErrorMessages].
abstract interface class RcCommandsApi {
  /// Strona listy komend (`commands.list`). Domyślnie serwer zwraca je w kolejności
  /// dodania; `count` przycinany do limitu serwera.
  Future<SlashCommandPage> commands({int offset = 0, int count = 50});

  /// Wykonuje komendę na serwerze (`commands.run`). Wynik widać w pokoju (wiadomość, zmiana
  /// tematu) albo jako wiadomość efemeryczna (`EphemeralMessageReceived`).
  Future<void> runCommand(SlashCommandCall call);

  /// Podgląd wyników komendy (`GET commands.preview`); null, gdy komenda nic nie zwróciła.
  Future<CommandPreview?> commandPreview(
    String command,
    String params,
    String roomId,
  );

  /// Wybór pozycji podglądu (`POST commands.preview`).
  Future<void> runCommandPreview(
    SlashCommandCall call,
    CommandPreviewItem item,
  );
}
