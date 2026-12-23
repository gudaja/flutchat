import 'package:rc_core/src/md/markdown_tables.g.dart';

// Port tej części `tldts` 6.1.86, z której korzysta message-parser przy autolinkach i adresach
// e-mail: wydobycie nazwy hosta, sprawdzenie adresu IP i dopasowanie do Public Suffix List.

/// Czy `tldts.parse(url, options)` uzna adres za domenę ICANN, prywatną, IP albo jeden z
/// [validHosts] (to warunek zamiany tekstu w link w `autoLink` i `autoEmail`).
bool tldAccepts(
  String url, {
  required bool detectIp,
  List<String> validHosts = const [],
}) {
  final hostname = _extractHostname(url, _isValidHostname(url));
  if (hostname == null) return false;
  if (detectIp && _isIp(hostname)) return true;
  if (!_isValidHostname(hostname)) return false;
  if (_hasPublicSuffix(hostname)) return true;
  for (final host in validHosts) {
    if (_shareSameDomainSuffix(hostname, host)) return true;
  }
  return false;
}

/// Dopasowanie reguły PSL (sekcje ICANN i prywatna).
bool _hasPublicSuffix(String hostname) {
  final last = hostname.lastIndexOf('.');
  final tld = hostname.substring(last + 1);
  if (pslTopLevel.contains(tld)) return true;
  final second = pslSecondLevel[tld];
  if (second == null || last <= 0) return false;
  final before = hostname.lastIndexOf('.', last - 1);
  return second.contains('*') ||
      second.contains(hostname.substring(before + 1, last));
}

bool _shareSameDomainSuffix(String hostname, String host) {
  if (!hostname.endsWith(host)) return false;
  return hostname.length == host.length ||
      hostname[hostname.length - host.length - 1] == '.';
}

String? _extractHostname(String url, bool urlIsValidHostname) {
  var start = 0;
  var end = url.length;
  var hasUpper = false;
  int at(int i) => i < url.length ? url.codeUnitAt(i) : -1;

  if (!urlIsValidHostname) {
    if (url.startsWith('data:')) return null;
    while (start < url.length && url.codeUnitAt(start) <= 32) {
      start++;
    }
    while (end > start + 1 && url.codeUnitAt(end - 1) <= 32) {
      end--;
    }
    if (at(start) == 0x2F && at(start + 1) == 0x2F) {
      start += 2;
    } else {
      final protocol = url.indexOf(':/', start);
      if (protocol != -1) {
        final scheme = url.substring(start, protocol);
        if (scheme != 'https' &&
            scheme != 'http' &&
            scheme != 'wss' &&
            scheme != 'ws') {
          for (var i = start; i < protocol; i++) {
            final c = url.codeUnitAt(i) | 32;
            final ok =
                (c >= 0x61 && c <= 0x7A) ||
                (c >= 0x30 && c <= 0x39) ||
                c == 0x2E ||
                c == 0x2D ||
                c == 0x2B;
            if (!ok) return null;
          }
        }
        start = protocol + 2;
        while (at(start) == 0x2F) {
          start++;
        }
      }
    }
    var identifier = -1;
    var closingBracket = -1;
    var port = -1;
    for (var i = start; i < end; i++) {
      final c = url.codeUnitAt(i);
      if (c == 0x23 || c == 0x2F || c == 0x3F) {
        end = i;
        break;
      } else if (c == 0x40) {
        identifier = i;
      } else if (c == 0x5D) {
        closingBracket = i;
      } else if (c == 0x3A) {
        port = i;
      } else if (c >= 0x41 && c <= 0x5A) {
        hasUpper = true;
      }
    }
    if (identifier != -1 && identifier > start && identifier < end) {
      start = identifier + 1;
    }
    if (at(start) == 0x5B) {
      if (closingBracket != -1) {
        return url.substring(start + 1, closingBracket).toLowerCase();
      }
      return null;
    } else if (port != -1 && port > start && port < end) {
      end = port;
    }
  }
  while (end > start + 1 && url.codeUnitAt(end - 1) == 0x2E) {
    end--;
  }
  // `slice` w JS nie rzuca dla odwróconych granic.
  final hostname = start < end ? url.substring(start, end) : '';
  return hasUpper ? hostname.toLowerCase() : hostname;
}

bool _isValidAscii(int c) =>
    (c >= 0x61 && c <= 0x7A) || (c >= 0x30 && c <= 0x39) || c > 127;

bool _isValidHostname(String hostname) {
  final len = hostname.length;
  if (len > 255 || len == 0) return false;
  final first = hostname.codeUnitAt(0);
  if (!_isValidAscii(first) && first != 0x2E && first != 0x5F) return false;
  var lastDot = -1;
  var lastChar = -1;
  for (var i = 0; i < len; i++) {
    final c = hostname.codeUnitAt(i);
    if (c == 0x2E) {
      if (i - lastDot > 64 ||
          lastChar == 0x2E ||
          lastChar == 0x2D ||
          lastChar == 0x5F) {
        return false;
      }
      lastDot = i;
    } else if (!(_isValidAscii(c) || c == 0x2D || c == 0x5F)) {
      return false;
    }
    lastChar = c;
  }
  return len - lastDot - 1 <= 63 && lastChar != 0x2D;
}

bool _isIp(String hostname) => _isIpv6(hostname) || _isIpv4(hostname);

bool _isIpv4(String hostname) {
  if (hostname.length < 7 || hostname.length > 15) return false;
  var dots = 0;
  for (var i = 0; i < hostname.length; i++) {
    final c = hostname.codeUnitAt(i);
    if (c == 0x2E) {
      dots++;
    } else if (c < 0x30 || c > 0x39) {
      return false;
    }
  }
  return dots == 3 &&
      hostname.codeUnitAt(0) != 0x2E &&
      hostname.codeUnitAt(hostname.length - 1) != 0x2E;
}

bool _isIpv6(String hostname) {
  if (hostname.length < 3) return false;
  var start = hostname.startsWith('[') ? 1 : 0;
  var end = hostname.length;
  if (hostname.endsWith(']')) end--;
  if (end - start > 39) return false;
  var hasColon = false;
  for (; start < end; start++) {
    final c = hostname.codeUnitAt(start);
    if (c == 0x3A) {
      hasColon = true;
    } else if (!((c >= 0x30 && c <= 0x39) ||
        (c >= 0x61 && c <= 0x66) ||
        (c >= 0x41 && c <= 0x5A))) {
      return false;
    }
  }
  return hasColon;
}
