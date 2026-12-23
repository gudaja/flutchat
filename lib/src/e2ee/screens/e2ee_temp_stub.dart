/// W przeglądarce nie ma plików tymczasowych: odszyfrowana treść jest w pamięci.
Future<({String path, Future<void> Function() delete})> createTempFile(
  String name,
) => throw UnsupportedError('Brak plików tymczasowych na tej platformie');

/// W przeglądarce nie ma czego usuwać.
Future<int> deleteE2eTempFiles() async => 0;

/// W przeglądarce nie ma czego sprzątać.
Future<int> sweepE2eTemp() async => 0;
