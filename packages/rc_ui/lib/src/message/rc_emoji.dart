import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/src/theme/rc_typography.dart';

/// Emoji odnalezione przez [RcEmojiResolver].
@immutable
sealed class RcResolvedEmoji {
  const RcResolvedEmoji();
}

/// Emoji Unicode, rysowane czcionką systemu.
final class RcUnicodeEmoji extends RcResolvedEmoji {
  const RcUnicodeEmoji(this.char);

  final String char;

  @override
  bool operator ==(Object other) =>
      other is RcUnicodeEmoji && other.char == char;

  @override
  int get hashCode => Object.hash(RcUnicodeEmoji, char);
}

/// Własne emoji serwera jako obraz.
final class RcImageEmoji extends RcResolvedEmoji {
  const RcImageEmoji(this.image);

  final ImageProvider image;

  @override
  bool operator ==(Object other) =>
      other is RcImageEmoji && other.image == image;

  @override
  int get hashCode => Object.hash(RcImageEmoji, image);
}

/// Zamienia kod emoji (`smile`, bez dwukropków) na znak albo obraz.
///
/// Dostarcza go aplikacja: zna listę emoji Unicode i własne emoji serwera.
/// `null` oznacza nieznany kod; renderer pokazuje wtedy tekst autora.
abstract interface class RcEmojiResolver {
  /// Resolver z funkcji.
  const factory RcEmojiResolver(
    RcResolvedEmoji? Function(String shortCode) resolve,
  ) = _FunctionResolver;

  RcResolvedEmoji? resolve(String shortCode);
}

final class _FunctionResolver implements RcEmojiResolver {
  const _FunctionResolver(this._resolve);

  final RcResolvedEmoji? Function(String shortCode) _resolve;

  @override
  RcResolvedEmoji? resolve(String shortCode) => _resolve(shortCode);
}

/// Kod emoji bez dwukropków (`:smile:` → `smile`).
String rcEmojiShortCode(String code) {
  var s = code.trim();
  if (s.length > 1 && s.startsWith(':') && s.endsWith(':')) {
    s = s.substring(1, s.length - 1);
  }
  return s;
}

/// Emoji jako fragment tekstu: znak, obraz serwera albo tekst kodu.
///
/// [shortCode] może mieć dwukropki (`:thumbsup:`), jak klucze reakcji.
/// [size] to rozmiar przed skalą tekstu; obraz skaluje [textScaler].
/// Znak dostaje [style] w rozmiarze [size].
InlineSpan rcEmojiSpan({
  required String shortCode,
  required double size,
  required TextStyle style,
  required TextScaler textScaler,
  RcEmojiResolver? resolver,
}) {
  final code = rcEmojiShortCode(shortCode);
  return switch (resolver?.resolve(code)) {
    // Znak w polu size × size: szerokość nie zależy od czcionki emoji
    // systemu, jak obrazki emoji w oryginale.
    RcUnicodeEmoji(:final char) => WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: SizedBox.square(
        dimension: textScaler.scale(size),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            char,
            style: rcEmojiStyle(style).copyWith(fontSize: size, height: 1),
            textScaler: textScaler,
          ),
        ),
      ),
    ),
    RcImageEmoji(:final image) => WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Semantics(
        label: ':$code:',
        image: true,
        child: Image(
          image: image,
          width: textScaler.scale(size),
          height: textScaler.scale(size),
          excludeFromSemantics: true,
        ),
      ),
    ),
    null => TextSpan(text: ':$code:'),
  };
}

/// Jedno emoji w zadanym rozmiarze (zob. [rcEmojiSpan]).
class RcEmojiGlyph extends StatelessWidget {
  const RcEmojiGlyph({
    required this.shortCode,
    required this.size,
    this.resolver,
    this.style,
    super.key,
  });

  final String shortCode;
  final double size;
  final RcEmojiResolver? resolver;

  /// Styl tekstu zastępczego (nieznany kod); domyślnie `DefaultTextStyle`.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text.rich(
    rcEmojiSpan(
      shortCode: shortCode,
      size: size,
      style: style ?? DefaultTextStyle.of(context).style,
      textScaler: MediaQuery.textScalerOf(context),
      resolver: resolver,
    ),
    style: style,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}
