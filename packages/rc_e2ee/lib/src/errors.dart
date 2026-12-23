/// Błąd E2EE zgłaszany przez pakiet.
///
/// Komunikaty są techniczne i nigdy nie zawierają kluczy, haseł ani treści wiadomości. Teksty
/// dla użytkownika tworzy aplikacja na podstawie typu.
sealed class E2eException implements Exception {
  const E2eException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Złe hasło E2E: klucza prywatnego nie da się nim odszyfrować.
final class E2eWrongPasswordException extends E2eException {
  const E2eWrongPasswordException() : super('złe hasło E2E');
}

/// Hasło, którego nie przyjmie klient web: puste albo ze znakami spoza Latin-1 (np. „ą”).
final class E2eInvalidPasswordException extends E2eException {
  const E2eInvalidPasswordException(super.message);
}

/// Operacja wymaga gotowych kluczy użytkownika (stan [E2eState.ready] albo
/// [E2eState.savePassword]) albo innego stanu niż bieżący.
final class E2eNotReadyException extends E2eException {
  const E2eNotReadyException(super.message);
}

/// Wiadomości nie wolno wysłać: pokój jest szyfrowany, a klucza jeszcze nie ma.
final class E2eBlockedException extends E2eException {
  const E2eBlockedException(this.reason) : super('wysyłka zablokowana');

  final E2eBlockReason reason;

  @override
  String toString() => 'E2eBlockedException: ${reason.name}';
}

/// Odszyfrowany plik nie zgadza się ze skrótem SHA-256 z metadanych albo dane są uszkodzone.
final class E2eFileIntegrityException extends E2eException {
  const E2eFileIntegrityException(super.message);
}

/// Dane o złym formacie (klucz, szyfrogram, metadane).
final class E2eFormatException extends E2eException {
  const E2eFormatException(super.message);
}

/// Stan kluczy użytkownika, jak w kliencie web (`E2EEState`).
enum E2eState {
  notStarted,

  /// E2EE wyłączone na serwerze albo niedostępne (przeglądarka bez secure context).
  disabled,
  loadingKeys,

  /// Na serwerze jest klucz prywatny, na urządzeniu go nie ma: trzeba podać hasło E2E.
  enterPassword,

  /// Klucze utworzone z losowym hasłem, które użytkownik powinien zapisać. Szyfrowanie działa.
  savePassword,
  ready,
  error,
}

/// Powód zablokowania wysyłki w pokoju szyfrowanym.
enum E2eBlockReason {
  /// Klient nie zna pokoju (aplikacja nie przekazała `updateRoom`).
  unknownRoom,

  /// Klucze użytkownika nie są gotowe (np. czeka na hasło).
  notReady,

  /// Pokój nie ma jeszcze klucza (czeka na niego od innych członków).
  waitingForKey,

  /// Serwer nie pozwala szyfrować plików (`E2E_Enable_Encrypt_Files`), a jawnych w pokoju
  /// szyfrowanym nie wysyłamy.
  filesDisabled,

  /// Pokój był w tej sesji szyfrowany, a teraz serwer zgłasza go jako nieszyfrowany, choć
  /// ten klient szyfrowania nie wyłączał. Jawnie dopiero po potwierdzeniu użytkownika
  /// (`E2eClient.allowPlaintext`): serwer mógł skłamać.
  encryptionDisabled,
}
