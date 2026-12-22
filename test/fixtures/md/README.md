# Fixtures wiadomości (Rocket.Chat 9.1.2 CE)

Wyeksportowane z żywego serwera testowego 2026-12-22 (pokoje `r-features-*`). Opis i wnioski:
`docs/research/03-funkcje-i-parytet.md`, rozdział 4.

Każdy plik `*.json` ma postać:

```json
{
  "case": "md-table",
  "description": "…",
  "server": "Rocket.Chat 9.1.2 CE",
  "source": "REST GET /api/v1/chat.getMessage",
  "input": "tekst wysłany jako msg (tylko md-*)",
  "message": { "…": "obiekt IMessage dokładnie tak, jak zwrócił serwer" }
}
```

- `md-*`: przypadki parsera markdown (pole `message.md`). Do testów golden renderera AST.
- `att-*`: załączniki plików (obraz, plik, audio, wideo) i legacy attachments (`fields`, `actions`).
- `sys-*`: wiadomości systemowe (pole `t`), po jednej na typ zaobserwowany na serwerze.
- `thread-*`, `quote-permalink`, `edited`, `reactions-starred`, `pinned-original`, `uikit-blocks`,
  `url-preview`, `slash-*`: struktury wiadomości.
- `ddp-*`: surowe ramki DDP z WebSocketu. Daty mają tu postać `{"$date": <ms>}`, a w REST są stringami ISO 8601.

Adres serwera zastąpiono przez `http://rc.test:3000` (zmienia `msg` i `md` tylko w `quote-permalink`).
Identyfikatory użytkowników i pokoi są prawdziwe dla serwera testowego. Tokenów i haseł tu nie ma.
`null` w `value` (np. `LINE_BREAK`, `HORIZONTAL_RULE`, emoji unicode) to `undefined` po zapisie w MongoDB: parser musi akceptować i `null`, i brak klucza.
