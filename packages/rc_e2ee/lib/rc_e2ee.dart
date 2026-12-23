/// Szyfrowanie end-to-end Rocket.Chat 9.1 zgodne z klientem web: klucze użytkownika, klucze
/// pokoi, wiadomości i pliki. Bez wyglądu; ekrany i podłączenie do synchronizacji robi aplikacja.
///
/// Kryptografia wyłącznie przez `package:webcrypto` (BoringSSL natywnie, WebCrypto w
/// przeglądarce, która musi być w secure context).
library;

export 'package:rc_e2ee/src/client.dart'
    show
        E2eClient,
        E2eKeyRequestSender,
        E2eLogger,
        E2eOutgoing,
        E2eRetryEvent,
        E2eRoomStateChange,
        E2eSendBlocked,
        E2eSendEncrypted,
        E2eSendPlain,
        E2eUndecryptableEvent;
export 'package:rc_e2ee/src/errors.dart';
export 'package:rc_e2ee/src/files.dart'
    show
        E2eFileSecret,
        E2eFileUpload,
        E2eFiles,
        decryptFileBytes,
        decryptFileStream,
        fileExtension;
export 'package:rc_e2ee/src/key_store.dart';
export 'package:rc_e2ee/src/keychain.dart'
    show checkE2ePassword, decryptPrivateKey, encryptPrivateKey;
export 'package:rc_e2ee/src/messages.dart'
    show
        E2eDecrypted,
        E2eDecryption,
        E2eFailureReason,
        E2eNotEncrypted,
        E2eUndecryptable,
        parseMentions;
export 'package:rc_e2ee/src/passphrase.dart' show generatePassphrase;
export 'package:rc_e2ee/src/quotes.dart' show attachQuotes;
export 'package:rc_e2ee/src/room.dart' show E2eRoomState;
export 'package:rc_e2ee/src/sealed.dart'
    show
        SealedFileError,
        SealedFileException,
        openSealedStream,
        sealStream,
        sealedChunkSize,
        sealedMinIterations;
