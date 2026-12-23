#!/usr/bin/env python3
"""Pośrednik TCP do prób utraty sieci jednego serwera (f18).

  flaky_proxy.py PORT_NASŁUCHU HOST:PORT_CELU PLIK_STANU

Przekazuje połączenia z 127.0.0.1:PORT_NASŁUCHU do celu. Gdy PLIK_STANU zawiera `down`, zrywa
wszystkie otwarte połączenia i od razu zamyka nowe (jak serwer bez sieci); `up` przywraca ruch.
"""
import selectors
import socket
import sys
import threading

listen_port = int(sys.argv[1])
target_host, target_port = sys.argv[2].rsplit(':', 1)
state_file = sys.argv[3]


def down():
    try:
        with open(state_file) as f:
            return f.read().strip() == 'down'
    except OSError:
        return False


def pump(a, b):
    sel = selectors.DefaultSelector()
    sel.register(a, selectors.EVENT_READ, b)
    sel.register(b, selectors.EVENT_READ, a)
    try:
        while True:
            for key, _ in sel.select(timeout=0.5):
                data = key.fileobj.recv(65536)
                if not data:
                    return
                key.data.sendall(data)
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
