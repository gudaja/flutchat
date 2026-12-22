#!/usr/bin/env python3
"""Idempotentny seed serwera testowego: użytkownicy, pokoje, wiadomości.

Czyta konfigurację ze zmiennych środowiska (./rc.sh seed ładuje .env).
Ponowne uruchomienie niczego nie dubluje.
"""
import json
import os
import sys
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

BASE = os.environ["ROOT_URL"].rstrip("/") + "/api/v1/"
PASSWORD = os.environ["RC_TEST_PASSWORD"]
USERS = {"alice": "Alicja Testowa", "bob": "Bob Testowy", "carol": "Karolina Testowa"}
HISTORY = 130  # > 2 strony po 50, żeby dało się testować paginację


def call(method, path, auth=None, body=None, ok_errors=()):
    headers = {"Content-Type": "application/json"}
    if auth:
        headers.update({"X-Auth-Token": auth["authToken"], "X-User-Id": auth["userId"]})
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        text = e.read().decode(errors="replace")
        if any(code in text for code in ok_errors):
            return None
        sys.exit(f"{method} {path} -> {e.code}: {text[:400]}")


def login(user, password):
    return call("POST", "login", body={"user": user, "password": password})["data"]


def ensure_room(kind, name, owner, members):
    """kind: channels | groups. Zwraca rid."""
    key = "channel" if kind == "channels" else "group"
    created = call("POST", f"{kind}.create", owner, {"name": name, "members": members},
                   ok_errors=("error-duplicate-channel-name",))
    return (created or call("GET", f"{kind}.info?roomName={name}", owner))[key]["_id"]


def main():
    admin = login(os.environ["RC_ADMIN_USER"], os.environ["RC_ADMIN_PASSWORD"])
    for username, name in USERS.items():
        call("POST", "users.create", admin,
             {"username": username, "name": name, "email": f"{username}@example.com",
              "password": PASSWORD, "verified": True, "joinDefaultChannels": True,
              "requirePasswordChange": False},
             ok_errors=("already in use", "error-field-unavailable"))
    auth = {u: login(u, PASSWORD) for u in USERS}

    ensure_room("channels", "flutchat-test", auth["alice"], ["bob", "carol"])
    history = ensure_room("channels", "flutchat-history", auth["alice"], ["bob", "carol"])
    ensure_room("channels", "flutchat-empty", auth["alice"], ["bob"])
    private = ensure_room("groups", "flutchat-private", auth["alice"], ["bob"])
    dm = call("POST", "im.create", auth["alice"], {"username": "bob"})["room"]["_id"]

    def send(user, rid, mid, text, **extra):
        # Własne _id czyni wysyłkę idempotentną: powtórka zwraca błąd duplikatu.
        call("POST", "chat.sendMessage", auth[user],
             {"message": {"_id": mid, "rid": rid, "msg": text, **extra}},
             ok_errors=("duplicate key", "E11000", "error-message-already-exists"))

    done = call("GET", f"channels.info?roomId={history}", auth["alice"])["channel"].get("msgs", 0)
    if done < HISTORY:
        for start in range(1, HISTORY + 1, 10):  # partiami, żeby zachować z grubsza kolejność
            with ThreadPoolExecutor(5) as pool:
                list(pool.map(lambda i: send(("alice", "bob", "carol")[i % 3], history,
                                             f"seedhist{i:04d}", f"Wiadomość historyczna {i}"),
                              range(start, min(start + 10, HISTORY + 1))))

    if not call("GET", f"im.history?roomId={dm}&count=1", auth["alice"])["messages"]:
        send("alice", dm, "seeddm0001", "Cześć Bob! 👋")
        send("bob", dm, "seeddm0002", "Hej, *pogrubienie*, _kursywa_, ~skreślenie~ i `kod`")
        send("alice", dm, "seeddm0003", "```dart\nvoid main() => print('blok kodu');\n```")
        send("bob", dm, "seeddm0004", "> cytat\n- lista\n- https://flutter.dev @alice #general :rocket:")
        send("alice", private, "seedpriv0001", "Wątek startowy")
        send("bob", private, "seedpriv0002", "Odpowiedź w wątku", tmid="seedpriv0001")
        call("POST", "chat.react", auth["bob"],
             {"messageId": "seedpriv0001", "emoji": ":thumbsup:", "shouldReact": True})
    print("Seed gotowy: " + ", ".join(USERS) + "; pokoje flutchat-{test,history,empty,private} + DM alice-bob")


if __name__ == "__main__":
    main()
