import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/src/message/rc_message_options.dart';
import 'package:rc_ui/src/theme/generated/rc_colors.g.dart';
import 'package:rc_ui/src/theme/rc_code_colors.dart';
import 'package:rc_ui/src/theme/rc_metrics.dart';
import 'package:rc_ui/src/theme/rc_shadows.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Wszystko, czego potrzebują widżety treści jednej wiadomości.
///
/// Powstaje w `RcMessageBody.build`; [hidden] oznacza wnętrze nieodsłoniętego
/// spoilera blokowego (tekst zamaskowany, nic nie jest klikalne).
@immutable
final class MdRenderContext {
  const MdRenderContext({
    required this.colors,
    required this.typography,
    required this.metrics,
    required this.code,
    required this.shadows,
    required this.options,
    required this.isRevealed,
    required this.onReveal,
    this.hidden = false,
  });

  final RcColors colors;
  final RcTypography typography;
  final RcMetrics metrics;
  final RcCodeColors code;
  final RcShadows shadows;
  final RcMessageBodyOptions options;
  final bool Function(int spoilerId) isRevealed;
  final void Function(int spoilerId) onReveal;
  final bool hidden;

  MdRenderContext asHidden() => hidden
      ? this
      : MdRenderContext(
          colors: colors,
          typography: typography,
          metrics: metrics,
          code: code,
          shadows: shadows,
          options: options,
          isRevealed: isRevealed,
          onReveal: onReveal,
          hidden: true,
        );

  /// Styl zakrytego spoilera: jednolity pasek bez czytelnego tekstu.
  TextStyle hiddenStyle(TextStyle base) => base.copyWith(
    color: colors.fontSecondaryInfo,
    backgroundColor: colors.fontSecondaryInfo,
    decoration: TextDecoration.none,
  );

  /// Tekst czasu: z opcji albo zapis neutralny językowo z rc_core.
  String formatTimestamp(MdTimestamp node) =>
      options.formatTimestamp?.call(node) ??
      plainText([
        MdParagraph([node]),
      ]);
}

final _nonSpace = RegExp(r'\S');

/// Zakrywa treść spoilera: znaki zastępuje kropkami, odstępy zostają, więc
/// pasek ma podobną długość, a skopiowany tekst niczego nie zdradza.
String maskSpoiler(String text) => text.replaceAll(_nonSpace, '•');

/// Liczba spoilerów (w linii i blokowych) w poddrzewie.
///
/// Identyfikator spoilera to jego numer w kolejności przechodzenia drzewa,
/// więc akapit musi wiedzieć, od którego numeru zaczyna.
int countSpoilers(Iterable<MdNode> nodes) {
  var count = 0;
  final stack = [...nodes];
  while (stack.isNotEmpty) {
    final node = stack.removeLast();
    if (node is MdSpoiler || node is MdSpoilerBlock) count++;
    stack.addAll(node.childNodes);
  }
  return count;
}

/// Licznik spoilerów w czasie budowania bloków jednej wiadomości.
final class SpoilerCounter {
  int next = 0;

  /// Rezerwuje numery dla [nodes] i zwraca pierwszy.
  int reserve(Iterable<MdNode> nodes) {
    final first = next;
    next += countSpoilers(nodes);
    return first;
  }
}
