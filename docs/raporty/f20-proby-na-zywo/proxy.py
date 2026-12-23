#!/usr/bin/env python3
"""Pośrednik TCP zrywający połączenia: proxy.py PORT_LOKALNY HOST:PORT PLIK_KONTROLNY
Plik zawiera 'up', 'reset' (zrywa istniejące, nowe zamyka od razu) albo 'hang'
(zrywa istniejące, nowe przyjmuje i milczy jak sieć bez odpowiedzi). Dziennik połączeń na stdout."""
import socket, sys, threading, time
lport, up, ctl = int(sys.argv[1]), sys.argv[2], sys.argv[3]
uh, upn = up.rsplit(':', 1)
conns = set(); lock = threading.Lock(); n = 0
def mode():
    try: return open(ctl).read().strip() or 'up'
    except FileNotFoundError: return 'up'
def log(*a): print(time.strftime('%H:%M:%S'), *a, flush=True)
def kill(s):
    try: s.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, b'\x01\x00\x00\x00\x00\x00\x00\x00'); s.close()
    except OSError: pass
def pump(a, b, pair):
    try:
        while True:
            d = a.recv(65536)
            if not d: break
            b.sendall(d)
    except OSError: pass
    finally:
        with lock: conns.discard(pair)
        kill(a); kill(b)
hung = []
def watcher():
    last = mode()
    while True:
        m = mode()
        if m != last:
            log('tryb', last, '->', m)
            if m != 'up':
                with lock: cur = list(conns); conns.clear()
                for c, u in cur: kill(c); kill(u)
                log('zerwano', len(cur))
            else:
                for c in hung: kill(c)
                hung.clear()
            last = m
        time.sleep(0.2)
threading.Thread(target=watcher, daemon=True).start()
srv = socket.socket(); srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(('127.0.0.1', lport)); srv.listen(128)
log('nasłuch', lport, '->', up)
while True:
    c, _ = srv.accept(); n += 1
    m = mode()
    if m == 'reset': kill(c); log('odrzucono', n); continue
    if m == 'hang': hung.append(c); log('zawieszono', n); continue
    try: u = socket.create_connection((uh, int(upn)), timeout=10); u.settimeout(None)
    except OSError as e: log('upstream', e); kill(c); continue
    pair = (c, u)
    with lock: conns.add(pair)
    log('połączenie', n, 'aktywne', len(conns))
    threading.Thread(target=pump, args=(c, u, pair), daemon=True).start()
    threading.Thread(target=pump, args=(u, c, pair), daemon=True).start()
