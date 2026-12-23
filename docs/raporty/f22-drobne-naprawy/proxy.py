#!/usr/bin/env python3
"""Pośrednik TCP do prób utraty sieci: proxy.py PORT_LOKALNY HOST:PORT PLIK_KONTROLNY

Plik kontrolny zawiera tryb:
  up      ruch płynie;
  reset   zrywa istniejące połączenia, nowe zamyka od razu (sieć odrzuca);
  hang    zrywa istniejące, nowe przyjmuje i milczy (sieć bez odpowiedzi);
  freeze  istniejących nie zrywa, tylko przestaje przekazywać dane w obie strony, nowe
          przyjmuje i milczy (zerwanie bez RST: kabel wyjęty po drodze).
Po powrocie do `up` zamrożone i zawieszone połączenia są zrywane (jak po zmianie sieci).
Dziennik na stdout: czas z milisekundami, przyjęcia i pierwsze bajty od klienta, które
pozwalają odróżnić żądanie HTTP od gniazda WebSocket.
"""
import socket
import sys
import threading
import time

lport, upstream, ctl = int(sys.argv[1]), sys.argv[2], sys.argv[3]
uh, upn = upstream.rsplit(':', 1)
conns = set()
hung = []
lock = threading.Lock()
n = 0


def mode():
    try:
        return open(ctl).read().strip() or 'up'
    except FileNotFoundError:
        return 'up'


def log(*a):
    t = time.time()
    print(time.strftime('%H:%M:%S', time.localtime(t)) + f'.{int(t * 1000) % 1000:03d}', *a, flush=True)


def kill(s):
    try:
        # Samo close() z innego wątku nie budzi recv() w pump(): RST poszedłby dopiero
        # przy następnych danych z serwera (ping co ~30 s). shutdown() zrywa od razu.
        s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, b'\x01\x00\x00\x00\x00\x00\x00\x00')
        try:
            s.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        s.close()
    except OSError:
        pass


def pump(a, b, pair, tag, first):
    try:
        while True:
            d = a.recv(65536)
            if not d:
                break
            while mode() == 'freeze' and pair in conns:
                time.sleep(0.05)
            if pair not in conns:
                break
            if first:
                line = d.split(b'\r\n', 1)[0][:80].decode('latin1')
                log('pierwsze', tag, line, 'ws' if b'Upgrade: websocket' in d else '')
                first = False
            b.sendall(d)
    except OSError:
        pass
    finally:
        with lock:
            conns.discard(pair)
        kill(a)
        kill(b)


def watcher():
    last = mode()
    while True:
        m = mode()
        if m != last:
            log('tryb', last, '->', m)
            if m in ('reset', 'hang'):
                with lock:
                    cur = list(conns)
                    conns.clear()
                for c, u in cur:
                    kill(c)
                    kill(u)
                log('zerwano', len(cur))
            elif m == 'up':
                for c in hung:
                    kill(c)
                hung.clear()
                if last == 'freeze':
                    with lock:
                        cur = list(conns)
                        conns.clear()
                    for c, u in cur:
                        kill(c)
                        kill(u)
                    log('zerwano zamrożone', len(cur))
            last = m
        time.sleep(0.05)


threading.Thread(target=watcher, daemon=True).start()
srv = socket.socket()
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(('127.0.0.1', lport))
srv.listen(128)
log('nasłuch', lport, '->', upstream)
while True:
    c, _ = srv.accept()
    n += 1
    m = mode()
    if m == 'reset':
        kill(c)
        log('odrzucono', n)
        continue
    if m in ('hang', 'freeze'):
        hung.append(c)
        log('zawieszono', n)
        continue
    try:
        u = socket.create_connection((uh, int(upn)), timeout=10)
        u.settimeout(None)
    except OSError as e:
        log('upstream', e)
        kill(c)
        continue
    pair = (c, u)
    with lock:
        conns.add(pair)
    log('połączenie', n, 'aktywne', len(conns))
    threading.Thread(target=pump, args=(c, u, pair, n, True), daemon=True).start()
    threading.Thread(target=pump, args=(u, c, pair, n, False), daemon=True).start()
