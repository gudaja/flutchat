/// W przeglądarce nie ma plików tymczasowych: odszyfrowana treść jest w pamięci.
Future<({String path, Future<void> Function() delete})> createTempFile(
  String name,
) => throw UnsupportedError('Brak plików tymczasowych na tej platformie');
