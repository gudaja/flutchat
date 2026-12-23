#!/usr/bin/env python3
"""Pośrednik TCP do prób utraty sieci jednego serwera (f18).

  flaky_proxy.py PORT_NASŁUCHU HOST:PORT_CELU PLIK_STANU

Przekazuje połączenia z 127.0.0.1:PORT_NASŁUCHU do celu. Gdy PLIK_STANU zawiera `down`, zrywa
wszystkie otwarte połączenia i od razu zamyka nowe (jak serwer bez sieci); `up` przywraca ruch.
`slow N` ogranicza ruch od klienta do serwera do N KB/s na połączenie (wolna wysyłka pliku).
"""
import selectors
import socket
import sys
import threading
import time

listen_port = int(sys.argv[1])
target_host, target_port = sys.argv[2].rsplit(':', 1)
state_file = sys.argv[3]


def state():
    try:
        with open(state_file) as f:
            return f.read().strip()
    except OSError:
        return ''


def down():
    return state() == 'down'


def upload_limit():
    """Bajty na sekundę od klienta do serwera; None bez limitu."""
    parts = state().split()
    if len(parts) == 2 and parts[0] == 'slow':
        return int(parts[1]) * 1024
    return None


def pump(a, b):
    sel = selectors.DefaultSelector()
    sel.register(a, selectors.EVENT_READ, b)
    sel.register(b, selectors.EVENT_READ, a)
    try:
        while True:
            for key, _ in sel.select(timeout=0.5):
                limit = upload_limit() if key.fileobj is a else None
                data = key.fileobj.recv(min(65536, limit // 4) if limit else 65536)
                if not data:
                    return
                key.data.sendall(data)
                if limit:
                    time.sleep(len(data) / limit)
            if down():
                return
    except OSError:
        return
    finally:
        for s in (a, b):
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            s.close()


def main():
    srv = socket.socket()
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(('127.0.0.1', listen_port))
    srv.listen(64)
    print(f'pośrednik 127.0.0.1:{listen_port} -> {target_host}:{target_port}', flush=True)
    while True:
        client, _ = srv.accept()
        if down():
            client.close()
            continue
        try:
            upstream = socket.create_connection((target_host, int(target_port)), timeout=5)
            upstream.settimeout(None)
        except OSError:
            client.close()
            continue
        threading.Thread(target=pump, args=(client, upstream), daemon=True).start()


if __name__ == '__main__':
    main()
