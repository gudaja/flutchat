import 'package:material_ui/material_ui.dart';
import 'package:rc_core/md.dart';
import 'package:rc_ui/src/message/rc_emoji.dart';
import 'package:rc_ui/src/theme/rc_code_colors.dart';

/// Kolorowanie składni bloku kodu.
///
/// Zwraca tekst [code] jako [TextSpan] w stylu [style] z kolorami [colors].
/// Na razie rc_ui nie koloruje (zob. [rcPlainCodeHighlighter]); bibliotekę
/// kolorowania podłącza się tutaj, bez zmian w rendererze.
typedef RcCodeHighlighter = TextSpan Function(
  String code,
  String? language,
  RcCodeColors colors,
  TextStyle style,
);

/// Kod bez kolorowania, w kolorze `RcCodeColors.text`.
TextSpan rcPlainCodeHighlighter(
  String code,
  String? language,
  RcCodeColors colors,
  TextStyle style,
) => TextSpan(
  text: code,
  style: style.copyWith(color: colors.text),
);

/// Etykiety treści wiadomości w języku użytkownika.
@immutable
final class RcMessageBodyLabels {
  const RcMessageBodyLabels({required this.copyCode, required this.spoiler});

  /// Przycisk kopiowania bloku kodu (czytnik ekranu i podpowiedź).
  final String copyCode;

  /// Zakryty spoiler, np. „Spoiler, naciśnij, żeby odsłonić”. Czytnik czyta
  /// tę etykietę zamiast ukrytej treści.
  final String spoiler;

  @override
  bool operator ==(Object other) =>
      other is RcMessageBodyLabels &&
      other.copyCode == copyCode &&
      other.spoiler == spoiler;

  @override
  int get hashCode => Object.hash(copyCode, spoiler);
}

/// Ustawienia renderera wspólne dla wiadomości jednego pokoju.
///
/// Ekran tworzy jeden obiekt i przekazuje go każdej wiadomości. rc_ui nigdy
/// sam nie otwiera adresów: robią to wywołania zwrotne.
/// Link z adresem [url] i widocznym tekstem [label] (bez składni).
typedef RcLinkTap = void Function(String url, String label);

@immutable
final class RcMessageBodyOptions {
  const RcMessageBodyOptions({
    required this.labels,
    this.myUserId,
    this.myUsername,
    this.useRealName = false,
    this.onLinkTap,
    this.onUserMentionTap,
    this.onChannelMentionTap,
    this.emojiResolver,
    this.formatTimestamp,
    this.codeHighlighter = rcPlainCodeHighlighter,
    this.onCodeCopied,
    this.highlight,
    this.imageBuilder,
  });

  final RcMessageBodyLabels labels;

  /// Zalogowany użytkownik: wzmianka o nim ma kolor „o mnie”.
  final String? myUserId;
  final String? myUsername;

  /// Ustawienie serwera `UI_Use_Real_Name`: wzmianka pokazuje imię i nazwisko.
  final bool useRealName;

  /// Kliknięty link albo obraz w treści (tylko adresy z dozwolonym schematem) z tekstem,
  /// który widzi użytkownik: aplikacja może ostrzec, gdy wygląda jak inny adres.
  final RcLinkTap? onLinkTap;
  final ValueChanged<MdUserMention>? onUserMentionTap;
  final ValueChanged<MdChannelMention>? onChannelMentionTap;

  /// Emoji podane kodem (`:smile:`); bez resolvera pokazuje się tekst autora.
  final RcEmojiResolver? emojiResolver;

  /// Czas w języku i strefie czytelnika. Bez niej zapis `rrrr-mm-dd gg:mm`.
  final String Function(MdTimestamp timestamp)? formatTimestamp;
  final RcCodeHighlighter codeHighlighter;

  /// Wywoływane po skopiowaniu bloku kodu do schowka (np. komunikat).
  final ValueChanged<String>? onCodeCopied;

  /// Szukany tekst: jego wystąpienia w zwykłym tekście (bez względu na wielkość liter)
  /// są wyróżnione jak trafienia wyszukiwania w oryginale.
  final String? highlight;

  /// Obraz z treści (`![alt](url)`) jako widżet aplikacji, np. adres z przyciskiem
  /// wczytania. Null: obraz jest linkiem (adresu nie pobieramy sami).
  final Widget Function(String url, String alt)? imageBuilder;
}
