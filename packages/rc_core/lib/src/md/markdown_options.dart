import 'package:rc_core/src/models/server.dart';

/// Opcje parsera markdown, takie same jak w `@rocket.chat/message-parser`.
///
/// Serwer buduje je z ustawień przy każdym zapisie wiadomości; [MarkdownOptions.fromSettings]
/// robi to samo z ustawień publicznych. Wartości domyślne to domyślne ustawienia serwera 9.1.
final class MarkdownOptions {
  const MarkdownOptions({
    this.colors = true,
    this.emoticons = true,
    this.katexDollarSyntax = false,
    this.katexParenthesisSyntax = true,
    this.customDomains = const [],
    this.maxLength = defaultMaxLength,
  });

  /// Opcje z ustawień serwera: `HexColorPreview_Enabled`, `Katex_Enabled`,
  /// `Katex_Dollar_Syntax`, `Katex_Parenthesis_Syntax`, `Message_CustomDomain_AutoLink`.
  factory MarkdownOptions.fromSettings(ServerSettings settings) {
    final katex = settings.flag('Katex_Enabled', orElse: true);
    final domains = settings.text('Message_CustomDomain_AutoLink');
    return MarkdownOptions(
      colors: settings.flag('HexColorPreview_Enabled', orElse: true),
      katexDollarSyntax: katex && settings.flag('Katex_Dollar_Syntax'),
      katexParenthesisSyntax:
          katex && settings.flag('Katex_Parenthesis_Syntax', orElse: true),
      customDomains: List.unmodifiable(
        domains.split(',').map((d) => d.trim()).where((d) => d.isNotEmpty),
      ),
    );
  }

  /// Granica długości tekstu jak `MESSAGE_MAX_PARSE_LENGTH` serwera (domyślnie 10000) i limit
  /// klienta mobilnego: dłuższy tekst nie jest rozkładany, tylko dzielony na linie.
  static const defaultMaxLength = 10000;

  /// Podgląd kolorów `color:#rrggbb`.
  final bool colors;

  /// Emotikony tekstowe, np. `:)`. Serwer włącza je zawsze.
  final bool emoticons;

  /// KaTeX w `$…$` i `$$…$$`.
  final bool katexDollarSyntax;

  /// KaTeX w `\(…\)` i `\[…\]`.
  final bool katexParenthesisSyntax;

  /// Dodatkowe domeny, które zamieniają się w linki mimo nieznanej domeny najwyższego poziomu.
  final List<String> customDomains;

  /// Najdłuższy rozkładany tekst w jednostkach UTF-16; null wyłącza granicę.
  final int? maxLength;

  @override
  bool operator ==(Object other) =>
      other is MarkdownOptions &&
      colors == other.colors &&
      emoticons == other.emoticons &&
      katexDollarSyntax == other.katexDollarSyntax &&
      katexParenthesisSyntax == other.katexParenthesisSyntax &&
      maxLength == other.maxLength &&
      _sameList(customDomains, other.customDomains);

  @override
  int get hashCode => Object.hash(
    colors,
    emoticons,
    katexDollarSyntax,
    katexParenthesisSyntax,
    maxLength,
    Object.hashAll(customDomains),
  );
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
