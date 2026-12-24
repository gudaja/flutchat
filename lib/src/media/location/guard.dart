import 'dart:typed_data';

import 'package:flutchat/src/media/location/bytes.dart';
import 'package:flutchat/src/media/location/edits.dart';
import 'package:flutchat/src/media/location/scan.dart';

/// Przetwarza jeden blok metadanych. Gdy jego budowa jest zła, a w surowych bajtach widać
/// ślad położenia, zapisuje problem (plik nie pójdzie po cichu); bez śladu blok zostaje bez
/// zmian. Błąd jednego bloku nie przerywa reszty pliku.
void guardBlock(
  LocationEdits edits,
  String what,
  Uint8List Function() raw,
  void Function() body,
) {
  try {
    body();
  } on MalformedMedia {
    Uint8List? bytes;
    try {
      bytes = raw();
    } on Object {
      bytes = null;
    }
    // Bloku, którego nie da się przeczytać, w pliku nie ma, więc nie ma w nim położenia.
    if (bytes != null && containsLocationMarker(bytes)) {
      edits.problems.add(what);
    }
  }
}
