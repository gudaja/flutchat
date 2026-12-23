#!/usr/bin/env python3
"""Strażnik zamrożenia aplikacji linuksowej (f18).

  linux_freeze_watch.py --session KATALOG --state STAN --out WYNIKI [--rounds 6] [--burst 10]
                        [--gap 0.2] [--pause 8] [--tail 20] [--start-args 'ZM=w ...']

Uruchamia aplikację w sesji z test/helpers/linux_live_session.sh (polecenie `start` przez FIFO),
czeka, aż izolat main odpowie na VM service, i wysyła serie wzmianek do wszystkich kont z pliku
STAN (test/helpers/rc_fixture.py burst) naraz. Co sekundę pyta izolat main o rozszerzenie
`ext.flutter.timeDilation` (odpowiada tylko działająca pętla zdarzeń Darta). Po 10 s bez odpowiedzi
zapisuje: stan i licznik CPU każdego wątku (/proc), gniazda procesu z kolejkami (ss), zrzut ekranu,
a na końcu stosy wszystkich wątków przez gdb (podłączany dopiero teraz, żeby nie zmieniać czasów).
Z --action zamiast wzmianek każda seria uruchamia podane polecenie (np. przewijanie osi z filmami,
test/helpers/linux_media_scroll.sh).
Kod wyjścia: 0 bez zamrożenia, 3 zamrożenie, 2 błąd przygotowania.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import threading
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))


def http_json(url, timeout=1.0):
    with urllib.request.urlopen(url, timeout=timeout) as r:
        return json.loads(r.read())


def read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return ''


def threads_snapshot(pid):
    rows = []
    for tid in sorted(os.listdir(f'/proc/{pid}/task'), key=int):
        stat = read(f'/proc/{pid}/task/{tid}/stat')
        m = re.match(r'\d+ \((.*)\) (\S) (.*)', stat)
        if not m:
            continue
        name, state, rest = m.group(1), m.group(2), m.group(3).split()
        utime, stime = int(rest[10]), int(rest[11])
        wchan = read(f'/proc/{pid}/task/{tid}/wchan')
        syscall = read(f'/proc/{pid}/task/{tid}/syscall').split(' ')[0]
        rows.append(dict(tid=int(tid), name=name, state=state, cpu=utime + stime, wchan=wchan,
                         syscall=syscall))
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--session', required=True)
    ap.add_argument('--state', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--rounds', type=int, default=6)
    ap.add_argument('--burst', type=int, default=10)
    ap.add_argument('--gap', type=float, default=0.2)
    ap.add_argument('--pause', type=float, default=8)
    ap.add_argument('--tail', type=float, default=20)
    ap.add_argument('--silence', type=float, default=10)
    ap.add_argument('--grace', type=float, default=30,
                    help='ile sekund po wykryciu czekać (bez ptrace), czy zamrożenie samo minie')
    ap.add_argument('--keep', action='store_true', help='nie zamykać aplikacji na końcu')
    ap.add_argument('--sound', choices=['on', 'off'], help='ustawienie „dźwięk powiadomień” przed startem')
    ap.add_argument('--start-args', default='')
    ap.add_argument('--servers', default='', help='indeksy serwerów ze STANU, np. 0 albo 0,1')
    ap.add_argument('--ping', choices=['vm', 'dbus'], default='vm',
                    help='vm: izolat main przez VM service (debug); dbus: org.gtk.Actions.List '
                         'aplikacji, obsługiwane przez pętlę GTK, czyli wątek Darta (także release)')
    ap.add_argument('--action', default='',
                    help='polecenie powłoki zamiast serii wzmianek, np. linux_media_scroll.sh')
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    log = open(os.path.join(a.out, 'watch.log'), 'a')

    def note(msg):
        line = f'{time.strftime("%H:%M:%S")} {msg}'
        print(line, file=log, flush=True)

    sess = a.session
    if a.sound:
        prefs_path = f'{sess}/data/io.github.gudaja.flutchat/shared_preferences.json'
        prefs = json.loads(read(prefs_path) or '{}')
        prefs['flutter.powiadomienia.dzwiek'] = a.sound == 'on'
        with open(prefs_path, 'w') as f:
            json.dump(prefs, f)
    old_n = read(f'{sess}/app.n').strip()
    with open(f'{sess}/ctl', 'w') as ctl:
        ctl.write(f'start {a.start_args}\n')
    deadline = time.time() + 60
    while read(f'{sess}/app.n').strip() == old_n and time.time() < deadline:
        time.sleep(0.2)
    n = read(f'{sess}/app.n').strip()
    pid = int(read(f'{sess}/app.pid'))
    app_log = f'{sess}/app.{n}.log'
    if a.ping == 'dbus':
        bus = None
        while time.time() < deadline and bus is None:
            env = read(f'/proc/{pid}/environ').split('\0')
            bus = next((e.split('=', 1)[1] for e in env if e.startswith('DBUS_SESSION_BUS_ADDRESS=')),
                       None)
            time.sleep(0.2)
        note(f'start app.{n} pid={pid} args={a.start_args!r} ping=dbus')

        def ping():
            r = subprocess.run(['timeout', '1', 'gdbus', 'call', '--session', '--dest',
                                'io.github.gudaja.flutchat', '--object-path',
                                '/io/github/gudaja/flutchat', '--method', 'org.gtk.Actions.List'],
                               env=dict(os.environ, DBUS_SESSION_BUS_ADDRESS=bus or ''),
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return r.returncode == 0
    else:
        vm = None
        while time.time() < deadline and vm is None:
            m = re.search(r'listening on (http://127\.0\.0\.1:\d+/\S+/)', read(app_log))
            vm = m.group(1) if m else None
            time.sleep(0.3)
        if vm is None:
            note('brak adresu VM service')
            return 2
        iso = None
        while time.time() < deadline and iso is None:
            try:
                iso = next(i['id'] for i in http_json(vm + 'getVM')['result']['isolates']
                           if i['name'] == 'main')
            except Exception:
                time.sleep(0.5)
        note(f'start app.{n} pid={pid} args={a.start_args!r} dźwięk={a.sound} '
             f'serwery={a.servers or "wszystkie"}')

        def ping():
            try:
                http_json(f'{vm}ext.flutter.timeDilation?isolateId={iso}', timeout=1.0)
                return True
            except Exception:
                return False

    # Konta otwierają się po starcie: czekamy na stabilną odpowiedź i synchronizację.
    time.sleep(15)
    stop = threading.Event()
    bursts_done = threading.Event()
    sent = [0]

    def bursts():
        for r in range(a.rounds):
            if stop.is_set():
                break
            if a.action:
                cmd = ['bash', '-c', a.action]
            else:
                cmd = [sys.executable, '-I', os.path.join(HERE, 'rc_fixture.py'), 'burst', a.state,
                       str(a.burst), str(a.gap)]
                if a.servers:
                    cmd.append(a.servers)
            subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=log)
            sent[0] += 1
            note(f'seria {r + 1}/{a.rounds}')
            stop.wait(a.pause)
        bursts_done.set()

    t = threading.Thread(target=bursts, daemon=True)
    t.start()
    last_ok = time.time()
    frozen = False
    tail_end = None
    while True:
        now = time.time()
        if ping():
            last_ok = now
        elif now - last_ok >= a.silence:
            frozen = True
            break
        if bursts_done.is_set():
            tail_end = tail_end or now + a.tail
            if now >= tail_end:
                break
        if not os.path.exists(f'/proc/{pid}'):
            note('proces zniknął')
            break
        time.sleep(max(0.0, 1.0 - (time.time() - now)))
    stop.set()
    if not frozen:
        note(f'bez zamrożenia, serie={sent[0]}')
        finish(sess, a.keep)
        return 0
    note(f'ZAMROŻENIE po seriach={sent[0]}: {a.silence:.0f} s bez odpowiedzi izolatu')
    stamp = time.strftime('%H%M%S')
    base = os.path.join(a.out, f'freeze-{stamp}')
    snap1 = threads_snapshot(pid)
    time.sleep(2)
    snap2 = threads_snapshot(pid)
    cpu = {r['tid']: r['cpu'] for r in snap1}
    with open(base + '-threads.txt', 'w') as f:
        for r in snap2:
            f.write(f"{r['tid']:>8} {r['state']} cpu+{r['cpu'] - cpu.get(r['tid'], 0):<3} "
                    f"{r['name']:<16} wchan={r['wchan']:<24} syscall={r['syscall']}\n")
    with open(base + '-ss.txt', 'w') as f:
        subprocess.run(['ss', '-tnpie'], stdout=f, stderr=subprocess.STDOUT)
    subprocess.run(['import', '-display', os.environ.get('DISPLAY', ''), '-window', 'root',
                    base + '.png'], stderr=subprocess.DEVNULL)
    # Czy minie samo? Bez ptrace, bo podłączenie gdb przerywa wywołania systemowe.
    recovered = None
    grace_end = time.time() + a.grace
    while time.time() < grace_end:
        if ping():
            recovered = time.time() - last_ok
            break
        time.sleep(1)
    if recovered is not None:
        note(f'minęło samo po {recovered:.0f} s ciszy (bez gdb)')
    else:
        note(f'nadal zamrożona po {a.silence + a.grace:.0f} s; podłączam gdb')
        with open(base + '-gdb.txt', 'w') as f:
            subprocess.run(['timeout', '180', 'gdb', '-p', str(pid), '-batch', '-nx',
                            '-ex', 'set pagination off', '-ex', 'thread apply all bt'],
                           stdout=f, stderr=subprocess.STDOUT)
        after = None
        for i in range(10):
            if ping():
                after = i
                break
            time.sleep(1)
        note('po odłączeniu gdb odpowiada' if after is not None else 'po odłączeniu gdb nadal cisza')
    note(f'zapisane: {base}-*')
    finish(sess, a.keep)
    return 3


def finish(sess, keep):
    if keep:
        return
    with open(f'{sess}/ctl', 'w') as ctl:
        ctl.write('stop\n')


if __name__ == '__main__':
    sys.exit(main())
