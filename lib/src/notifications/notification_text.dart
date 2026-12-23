import 'package:rc_core/emoji.dart';

/// Najdłuższa treść powiadomienia (w znakach); dłuższa kończy się wielokropkiem.
const notificationTextLimit = 300;

final _fence = RegExp(r'```[^\n]*\n?');
// `||ukryte||` i blok `||\n…\n||` z parsera wiadomości RC: treść zastępujemy znakiem, żeby
// powiadomienie nie ujawniało tego, co w rozmowie trzeba kliknąć.
final _spoiler = RegExp(r'\|\|[\s\S]+?\|\|');
const _spoilerMark = '░░░';
final _rcLink = RegExp(r'<((?:https?|mailto):[^|>\s]+)\|([^>]+)>');
final _mdLink = RegExp(r'!?\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)');
final _tag = RegExp(r'</?[a-zA-Z][^<>]*>');
final _inlineCode = RegExp(r'`([^`\n]+)`');
final _shortcode = RegExp(r':([a-z0-9_+\-]+):');
final _whitespace = RegExp(r'\s+');
// Znaki sterujące C0 i C1 (poza tabulatorem i końcami wierszy, które zwijamy) i wymuszenia kierunku tekstu. NUL
// w treści sprawia, że magistrala D-Bus zrywa połączenie wtyczki (wszystkie kolejne
// powiadomienia zawodzą), a wymuszenie kierunku pozwala podszyć się pod inny tekst.
final _control = RegExp(
  '[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F'
  '\u202A-\u202E\u2066-\u2069]',
);

// Znak formatowania musi przylegać do tekstu i stać na granicy słowa, żeby nie zjadać
// `2*3*4` ani `snake_case`.
RegExp _emphasis(String mark) {
  final m = RegExp.escape(mark);
  return RegExp(
    '(^|[\\s([{"\'])$m(?=\\S)(.+?)(?<=\\S)$m(?=\$|[\\s)\\]}.,;:!?"\'])',
  );
}

final _emphases = [
  for (final mark in ['**', '__', '~~', '*', '_', '~']) _emphasis(mark),
];

/// Tekst powiadomienia od serwera jako czysty tekst w jednym wierszu: bez znaczników
/// formatowania Rocket.Chat i markdown, bez znaczników HTML, z linkami zamienionymi na ich
/// opis i kodami emoji (`:smile:`) na znaki. Własne emoji serwera zostają kodem.
///
/// Serwer wysyła w powiadomieniu `msg` wiadomości (z prefiksem nadawcy w kanałach), bez `md`,
/// a klient web pokazuje go po `stripTags`.
String notificationPlainText(String text, {int limit = notificationTextLimit}) {
  var out = text
      .replaceAll(_control, '')
      .replaceAll(_spoiler, _spoilerMark)
      .replaceAll(_fence, ' ')
      .replaceAllMapped(_rcLink, (m) => m[2]!)
      .replaceAllMapped(_mdLink, (m) => m[1]!.isEmpty ? m[2]! : m[1]!)
      .replaceAll(_tag, '')
      .replaceAllMapped(_inlineCode, (m) => m[1]!);
  for (final emphasis in _emphases) {
    // Zagnieżdżenia (`*_x_*`) zdejmuje kolejne przejście.
    for (var i = 0; i < 3; i++) {
      final next = out.replaceAllMapped(emphasis, (m) => '${m[1]}${m[2]}');
      if (next == out) break;
      out = next;
    }
  }
  out = out
      .replaceAllMapped(_shortcode, (m) => EmojiTable.charOf(m[1]!) ?? m[0]!)
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll(_whitespace, ' ')
      .trim();
  if (out.runes.length > limit) {
    out = '${String.fromCharCodes(out.runes.take(limit - 1)).trimRight()}…';
  }
  return out;
}
