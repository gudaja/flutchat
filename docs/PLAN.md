# Plan implementacji flutchat

Klient Rocket.Chat we Flutterze na Android, iOS, web, Windows, Linux i macOS. Funkcje i postęp: [BACKLOG.md](BACKLOG.md).

## Ustalenia

| Temat | Decyzja | Podstawa |
|---|---|---|
| Serwer | Rocket.Chat 9.1 jako wersja odniesienia | [research/01](research/01-rest-i-logowanie.md) |
| Komunikacja | REST do operacji i synchronizacji, WebSocket (DDP) tylko do zdarzeń, obecności i „pisze…” | większość metod DDP usunięto w 9.0, [research/02](research/02-realtime-ddp.md) |
| Flutter | 3.50.3 (plik `.fvmrc`) | akceptacja 2026-12-22 |
| Stan | `flutter_bloc` | akceptacja 2026-12-22 |
| Material | `package:material_ui`; import `package:flutter/material.dart` jest w 3.50 przestarzały | źródła Fluttera 3.50.3 |
| Wygląd | domyślnie podobny do oryginału, bez jego logo i nazwy | [design/](design/) |
| Motywy | od etapu 0; kolory i rozmiary w widżetach tylko z motywu | decyzja 2026-12-22 |
| Treść wiadomości | własny renderer drzewa `md` z serwera; gdy go brak, zwykły tekst | [research/03](research/03-funkcje-i-parytet.md) §4 |
| Nowe biblioteki | spoza zaakceptowanej listy najpierw do akceptacji | |

## Architektura

```text
flutchat (lib/)          ekrany, Bloc, nawigacja, składanie zależności, integracja z systemem
├── packages/rc_ui       motywy, komponenty, renderer wiadomości      (Flutter; zna tylko rc_core)
├── packages/rc_data     baza drift, repozytoria, synchronizacja      (Dart; zna tylko rc_core)
├── packages/rc_rest     klient REST na dio                           (Dart; zna tylko rc_core)
├── packages/rc_realtime klient DDP, stan połączenia, zdarzenia       (Dart; zna tylko rc_core)
└── packages/rc_core     modele, błędy i kontrakty (interfejsy)       (czysty Dart; nie zna nikogo)
```

Pakiety znają się tylko przez interfejsy z `rc_core`. Dzięki temu agenci pracują równolegle na atrapach, a całość składa
dopiero aplikacja. Zmiana kontraktu w `rc_core` to osobne, małe zadanie: jednocześnie robi to tylko jedna osoba lub agent.

Reguły synchronizacji, których pilnują testy:
- najpierw subskrypcje, potem uzupełnienie przez REST, potem zdarzenia z bufora;
- zapis wiadomości po `_id` z porównaniem `_updatedAt`, więc duplikaty i zła kolejność nie szkodzą;
- znaczniki czasu wyłącznie z danych serwera, nigdy z zegara urządzenia;
- strona historii z zakładką 1 ms i usuwaniem powtórek, bo wiadomości mogą mieć identyczny czas;
- wysyłka z własnym `_id`; po błędzie sieci najpierw sprawdzenie, czy wiadomość już jest na serwerze.

## Zadania

Zadania z jednej fali nie dzielą plików. Kolejna fala rusza po scaleniu poprzedniej.

### Fala 0: szkielet (jedna osoba)
| Zadanie | Zakres | Backlog |
|---|---|---|
| f0-narzedzia (gotowe) | bramka i budowanie | INF-04 |
| f0-szkielet (gotowe) | Flutter 3.50.3, pakiety, `rc_core` z modelami i kontraktami | INF-05 |

### Fala 1: fundament (równolegle)
| Zadanie | Zakres plików | Backlog | Gdzie |
|---|---|---|---|
| f1-rest | `packages/rc_rest` | F-01, F-04, F-07, KS-01…03, KS-05 (część sieciowa) | drugi komputer |
| f1-realtime | `packages/rc_realtime` | F-02, F-03 | drugi komputer |
| f1-data | `packages/rc_data` | F-06, KS-04 | drugi komputer |
| f1-motywy | `packages/rc_ui/lib/src/theme`, `components` | INF-06, INF-07 | lokalnie |
| f1-wiadomosc | `packages/rc_ui/lib/src/message` | MSG-04, MSG-19 | lokalnie |
| f1-aplikacja | `lib/` na atrapach repozytoriów | INF-08, ekrany logowania i listy | lokalnie |
| f1-ci | `.github/workflows` | INF-09 | lokalnie |

### Fala 2: podstawowy komunikator
Połączenie fali 1 w działającą aplikację (jedna osoba), potem równolegle: ekran pokoju i historia, kompozytor i status
wysyłki, edycja i usuwanie, nowe rozmowy, 2FA, uprawnienia. Kończy ją test na żywym serwerze: dwie sesje piszą do siebie,
zerwanie połączenia niczego nie gubi.

### Dalsze fale
Etapy 2, 3 i 4 z backlogu, zawsze według zależności `po:`. Zlecenia piszemy tuż przed falą, żeby uwzględniały stan kodu.

## Zasady pracy

1. Zlecenie: `tool/agents/zlecenia/<nazwa>.md` z zakresem plików i warunkami odbioru. Start: `tool/agents/zlec.sh start <nazwa>`.
2. Agent pracuje w osobnym worktree, kończy raportem w `docs/raporty/` i nie wypycha zmian.
3. Scalający czyta zmiany, uruchamia `tool/check.sh` i `tool/build.sh`, a dla funkcji sieciowych `tool/check.sh --live`.
4. Dopiero wtedy odhacza pozycję w backlogu.
5. Gałąź robocza: `rozwoj`. Na `master` trafiają ukończone etapy.

## Ograniczenia

- **iOS, macOS, Windows:** nie da się ich zbudować na Linuksie. Do sprawdzenia w CI albo na odpowiednim komputerze (INF-10).
- **Push na telefony:** wymaga własnego konta Firebase i Apple oraz zmiany ustawień serwera (NOT-04).
- **Szyfrowanie E2EE, wideorozmowy i OAuth:** na serwerze testowym są wyłączone albo nieskonfigurowane; przed tymi zadaniami
  trzeba go odpowiednio ustawić.
