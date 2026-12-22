# f1-rest: klient REST

Zakres plików: `packages/rc_rest/**`. Kontraktów w `packages/rc_core` nie zmieniaj; jeśli któryś jest nie do spełnienia,
zaimplementuj najbliższe zachowanie i opisz problem w raporcie. Bez nowych zależności.

Zaimplementuj `RcServerApi` i `RcRestApi` z `rc_core` na `dio`. Szczegóły API: `docs/research/01-rest-i-logowanie.md`
(zacznij od §0, potem sekcje przy danej metodzie). Publiczne API pakietu: `DioServerApi`, `DioRestApi(session)`, funkcja
normalizacji adresu oraz budowanie adresów avatarów i chronionych plików (`?rc_uid=&rc_token=`).

Na co uważać:
- adres serwera może mieć podkatalog, więc nie używaj `Uri.resolve('/api/...')`; `http` dopuszczaj, gdy użytkownik go wpisał;
- `history`: endpoint `rooms.history` z `showThreadMessages=false`; kursor `older` przesuń o 1 ms, żeby nie zgubić wiadomości
  o identycznym czasie; test na `flutchat-history` ma dać wszystkie 130 wiadomości bez braków;
- zmiany: `chat.syncMessages` z `type` i `next` (zawsze podany), kursorem jest napis z milisekundami;
- `sendMessage`: po błędzie sieci albo odmowie dla istniejącego `_id` sprawdź `chat.getMessage`; zwróć zapisaną wiadomość tylko,
  gdy jest nasza i z tego samego pokoju, w przeciwnym razie rzuć błąd;
- wylogowanie to `POST logout` (kończy jedną sesję, puste ciało odpowiedzi), nigdy `users.logout`;
- 2FA przy logowaniu przekazuj w polu `code`, bo CORS nie przepuszcza nagłówków `x-2fa-*`;
- mapowanie błędów na `RcException` według §12; 401 poza logowaniem to `RcUnauthorizedException`; 429 z `retryAfter`;
- `createDirectMessage` dla jednej osoby i grupy; `publicSettings` pobiera wszystkie strony;
- tokenów i haseł nie wypisuj w wyjątkach ani logach.

Testy: jednostkowe na `test/fixtures/rest` z atrapą `HttpClientAdapter` (kształt żądania i odpowiedzi, każdy typ błędu, 429)
oraz `test/live_test.dart` z tagiem `live` (hasła ze zmiennych `RC_URL` i `RC_TEST_PASSWORD`, bez nich test się pomija):
logowanie, listy pokoi, pełna historia, wysyłka, ponowienie z tym samym id, edycja, reakcja, usunięcie, zmiany po kursorze.
Uruchom też testy live i podaj wynik.
