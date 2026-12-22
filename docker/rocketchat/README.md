# Testowy serwer Rocket.Chat

Rocket.Chat 9.1.2 + MongoDB 8.0 (replica set) + Mailpit (łapie całą pocztę). Tylko do testów.

Kontenery mogą działać na innym komputerze: ustaw `RC_SSH=<host>` w `.env`, a `rc.sh` będzie nimi sterować przez SSH
(katalog `~/flutchat-server`).
`RC_SSH= ./rc.sh …` (pusta wartość) uruchamia wszystko lokalnie.

## Pierwsze uruchomienie

```bash
cp .env.example .env    # ustaw ROOT_URL, BIND_IP, RC_ADMIN_PASSWORD, RC_TEST_PASSWORD
./rc.sh up              # start i czekanie na gotowość
./rc.sh seed            # użytkownicy, pokoje, wiadomości; można powtarzać
```

| Polecenie | Działanie |
|---|---|
| `./rc.sh status` | stan kontenerów i wersja |
| `./rc.sh logs 200` | ostatnie logi serwera |
| `./rc.sh stop` | zatrzymanie, dane zostają |
| `./rc.sh reset --yes` | usuwa całą bazę testową |

## Co jest w środku

- Konta: `rcadmin` (hasło `RC_ADMIN_PASSWORD`), `alice`, `bob`, `carol` (hasło `RC_TEST_PASSWORD`).
- Pokoje: `flutchat-test`, `flutchat-history` (130 wiadomości, do paginacji), `flutchat-empty`,
  prywatny `flutchat-private` (wątek i reakcja), DM alice–bob (formatowanie, kod, wzmianki).
- Poczta: port 8025 na tym samym hoście.
- Limity żądań są wyłączone. `RC_RATE_LIMITER=true` w `.env` i `./rc.sh up` włącza je do testów obsługi 429.

## Uwagi

- Porty słuchają tylko na `127.0.0.1` i `BIND_IP` (adres Tailscale), nie w sieci lokalnej.
- Jeśli po restarcie komputera docker wstanie przed Tailscale, port może się nie zająć. Wtedy `./rc.sh up`.
- Emulator Androida na maszynie z dockerem: `http://10.0.2.2:3000`. Telefon przez USB:
  `adb reverse tcp:3000 tcp:3000` i `http://localhost:3000`.
- Połączenie jest po HTTP. Funkcje web wymagające bezpiecznego kontekstu (E2EE, mikrofon, powiadomienia)
  testuj przez `localhost`: `ssh -N -L 3000:127.0.0.1:3000 <host>`.
