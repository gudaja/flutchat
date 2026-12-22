/// Schematy, które wolno otworzyć po kliknięciu.
const clickableUrlSchemes = {'http', 'https', 'mailto', 'tel', 'ftp'};

final _scheme = RegExp(r'^([A-Za-z][A-Za-z0-9+.\-]*):');

/// Uzupełnia adres z treści wiadomości.
///
/// Serwer zapisuje gołą domenę (`rocket.chat`) jako `//rocket.chat`; taki adres
/// dostaje `https:`. Reszta zostaje bez zmian poza obcięciem białych znaków.
String normalizeMdUrl(String url) {
  final trimmed = url.trim();
  return trimmed.startsWith('//') ? 'https:$trimmed' : trimmed;
}

/// Schemat adresu małymi literami albo `null`, gdy adres go nie ma.
String? urlScheme(String url) =>
    _scheme.firstMatch(url.trim())?.group(1)?.toLowerCase();

/// Czy adres można otworzyć po kliknięciu.
///
/// Tylko schematy z [clickableUrlSchemes]. Adres bez schematu też jest
/// nieklikalny, bo przeglądarka może go zinterpretować inaczej niż my
/// (np. `java\nscript:` po usunięciu znaku nowej linii).
bool isClickableUrl(String url) =>
    clickableUrlSchemes.contains(urlScheme(normalizeMdUrl(url)));

final _httpUrl = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);

/// Fragment tekstu: zwykły tekst albo adres http(s).
typedef TextSegment = ({String text, bool isUrl});

/// Dzieli [text] na zwykły tekst i adresy http(s).
///
/// Interpunkcja na końcu adresu i niezamknięte nawiasy nie należą do adresu,
/// bo zwykle kończą zdanie, w którym adres stoi.
List<TextSegment> splitHttpUrls(String text) {
  final segments = <TextSegment>[];
  var position = 0;
  for (final match in _httpUrl.allMatches(text)) {
    final url = _trimUrlEnd(match.group(0)!);
    if (!url.contains(RegExp('://[^/?#]'))) continue;
    if (match.start > position) {
      segments.add((text: text.substring(position, match.start), isUrl: false));
    }
    segments.add((text: url, isUrl: true));
    position = match.start + url.length;
  }
  if (position < text.length) {
    segments.add((text: text.substring(position), isUrl: false));
  }
  return segments;
}

const _trailingPunctuation = '.,;:!?\'"';
const _closing = {')': '(', ']': '[', '}': '{'};

String _trimUrlEnd(String url) {
  var end = url.length;
  while (end > 0) {
    final last = url[end - 1];
    if (_trailingPunctuation.contains(last)) {
      end--;
      continue;
    }
    final opening = _closing[last];
    if (opening != null) {
      final part = url.substring(0, end);
      final opened = opening.allMatches(part).length;
      final closed = last.allMatches(part).length;
      if (closed > opened) {
        end--;
        continue;
      }
    }
    break;
  }
  return url.substring(0, end);
}
