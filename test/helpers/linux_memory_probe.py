#!/usr/bin/env python3
"""Pamięć i płynność aplikacji linuksowej na dużym koncie (f37).

Działa w sesji z test/helpers/linux_live_session.sh (polecenia przez KATALOG/ctl), na ekranie
z DISPLAY. Konto i pokoje z test/helpers/rc_fixture.py (setup, bulk, history, upload, live).
Kroki po kolei, każdy dopisuje wiersz JSON do WYNIKI:

  linux_memory_probe.py --session KATALOG --state STAN --index 1 --role app2 --out WYNIKI KROK...

  login             start na pustym katalogu i logowanie kontem ze STANU (adres, login, hasło
                    idą do xdotool przez stdin, nie przez argumenty ani log)
  cold:N            N zimnych startów: stop, start, czas do narysowanej listy pokoi, RSS po 10 s
  open:I            otwarcie I-tego pokoju z listy (od 0; długi pokój): czas do pierwszej
                    zmiany i do uspokojenia osi
  scroll:N          N szybkich przewinięć osi w górę kółkiem; z VM service (wersja profile)
                    czasy klatek UI i rastra z osi czasu silnika
  switch:N[:OD]     N przełączeń między 10 pokojami listy od OD-tego (domyślnie 0), potem RSS
  pair:N:A:B        N przełączeń tam i z powrotem między wierszami A i B listy, potem RSS
  videos:N:SZUKAJ   pokój z filmami (Ctrl+K, SZUKAJ, Enter), N razy: przewinięcie do kolejnego
                    filmu od dołu, odtworzenie 4 s i zatrzymanie; potem RSS
  playexit:N:A:B:S  N razy: pokój A z filmami, Odtwórz przy najniższym filmie, po S sekundach
                    (np. 0.2: szybkie wyjście w trakcie otwierania) pokój B; potem RSS
  sample:S:CO       RSS, wątki i deskryptory co CO sekund przez S sekund (ruch na żywo
                    uruchamia osobno `rc_fixture.py live`)
  heap:NAZWA        (profile) obiekty Darta według klas po GC; drugi i kolejny zapis w tym
                    samym wywołaniu wypisuje klasy, które urosły od poprzedniego
  rss               jeden odczyt pamięci

RSS z /proc/PID/status (VmRSS, RssAnon, RssFile). Współrzędne dla okna 1280x800 w lewym górnym
rogu (układ szeroki: lista pokoi po lewej, oś po prawej); skrypt sam ustawia ten rozmiar.
Czasy „do narysowania” liczone ze zrzutów ekranu co ok. 50 ms, więc mają taki błąd.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import time
import urllib.parse
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 1280, 800
LIST = (0, 50, 280, 750)          # x, y, w, h listy pokoi
TIMELINE = (300, 60, 960, 600)    # oś pokoju bez pola wiadomości


def read(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return ''


class Session:
    def __init__(self, args):
        self.dir = args.session
        self.state = args.state
        self.index = args.index
        self.role = args.role
        self.out = args.out
        self.start_args = args.start_args
        self.last_heap = None

    # --- aplikacja ---
    def ctl(self, cmd):
        with open(os.path.join(self.dir, 'ctl'), 'w') as f:
            f.write(cmd + '\n')

    def pid(self):
        p = read(os.path.join(self.dir, 'app.pid')).strip()
        return int(p) if p else None

    def log_path(self):
        return os.path.join(self.dir, f"app.{read(os.path.join(self.dir, 'app.n')).strip()}.log")

    def start(self):
        old = read(os.path.join(self.dir, 'app.n')).strip()
        self.ctl(('start ' + self.start_args).strip())
        t0 = time.monotonic()
        while time.monotonic() - t0 < 10:
            n = read(os.path.join(self.dir, 'app.n')).strip()
            if n and n != old and self.pid():
                break
            time.sleep(0.02)
        self.window(timeout=15)
        return t0

    def stop(self):
        pid = self.pid()
        self.ctl('stop')
        for _ in range(100):
            if not pid or not os.path.exists(f'/proc/{pid}'):
                break
            time.sleep(0.1)
        time.sleep(0.5)

    def window(self, timeout=15):
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            r = subprocess.run(['xdotool', 'search', '--onlyvisible', '--class', 'flutchat'],
                               capture_output=True, text=True)
            ids = r.stdout.split()
            if ids:
                wid = ids[-1]
                subprocess.run(['xdotool', 'windowmove', wid, '0', '0'], check=False)
                subprocess.run(['xdotool', 'windowsize', wid, str(W), str(H)], check=False)
                return wid
            time.sleep(0.05)
        raise SystemExit('okno aplikacji się nie pojawiło')

    def mem(self):
        pid = self.pid()
        status = read(f'/proc/{pid}/status')
        values = {}
        for key in ('VmRSS', 'RssAnon', 'RssFile', 'VmHWM', 'Threads'):
            m = re.search(rf'^{key}:\s+(\d+)', status, re.M)
            if m:
                values[key] = int(m.group(1)) // 1024 if key != 'Threads' else int(m.group(1))
        try:
            values['fds'] = len(os.listdir(f'/proc/{pid}/fd'))
        except OSError:
            pass
        return values

    def record(self, step, **data):
        row = {'step': step, 't': round(time.time(), 1), **data}
        print(json.dumps(row, ensure_ascii=False), flush=True)
        with open(self.out, 'a') as f:
            f.write(json.dumps(row, ensure_ascii=False) + '\n')

    # --- ekran ---
    @staticmethod
    def grab(region):
        x, y, w, h = region
        r = subprocess.run(['import', '-silent', '-window', 'root', '-crop', f'{w}x{h}+{x}+{y}',
                            '-depth', '8', 'rgb:-'], capture_output=True)
        return r.stdout

    @staticmethod
    def colors(raw):
        return len({raw[i:i + 3] for i in range(0, len(raw) - 2, 3 * 7)})

    def rows(self):
        """Środki wierszy listy pokoi (y): awatar przy lewej krawędzi, a z prawej strony
        wiersza tło listy. Pasek nad listą (np. hasło E2EE) przesuwa wiersze, więc szukane są
        na zrzucie, a nie na sztywno."""
        x, y, w, h = LIST
        raw = self.grab((x, y, w, h))
        if len(raw) < w * h * 3:
            return []
        px = lambda xx, yy: raw[(yy * w + xx) * 3:(yy * w + xx) * 3 + 3]
        bg = px(w - 8, h - 4)
        found, start = [], None
        for yy in range(h):
            avatar = px(16, yy) != bg and px(w - 8, yy) == bg
            if avatar and start is None:
                start = yy
            elif not avatar and start is not None:
                if 20 <= yy - start <= 40:
                    found.append(y + (start + yy) // 2)
                start = None
        return found

    def wait_list(self, t0, timeout=180, at_least=5):
        """Lista pokoi narysowana: co najmniej AT_LEAST wierszy z awatarami."""
        while time.monotonic() - t0 < timeout:
            if len(self.rows()) >= at_least:
                return time.monotonic() - t0
            time.sleep(0.03)
        return None

    def wait_settled(self, region, t0, timeout=60, quiet=0.6):
        """Czas pierwszej zmiany obszaru i czas, po którym stoi przez QUIET sekund."""
        first = hashlib.md5(self.grab(region)).digest()
        changed = None
        last, since = first, time.monotonic()
        while time.monotonic() - t0 < timeout:
            h = hashlib.md5(self.grab(region)).digest()
            now = time.monotonic()
            if h != last:
                last, since = h, now
                if changed is None:
                    changed = now - t0
            elif now - since >= quiet:
                return changed, since - t0
            time.sleep(0.03)
        return changed, None

    @staticmethod
    def click(x, y):
        subprocess.run(['xdotool', 'mousemove', str(x), str(y), 'click', '1'], check=False)

    @staticmethod
    def key(*keys):
        subprocess.run(['xdotool', 'key', *keys], check=False)

    @staticmethod
    def type_stdin(text):
        subprocess.run(['xdotool', 'type', '--delay', '15', '--file', '-'], input=text.encode(),
                       check=False)

    def creds(self):
        r = subprocess.run([sys.executable, os.path.join(HERE, 'rc_fixture.py'), 'creds', self.state,
                            str(self.index), self.role], capture_output=True, text=True, check=True)
        return r.stdout.splitlines()

    # --- VM service (tylko profile/debug) ---
    def vm(self):
        m = re.search(r'listening on (http://127\.0\.0\.1:\d+/\S+/)', read(self.log_path()))
        return m.group(1) if m else None

    def vm_call(self, method, **params):
        base = self.vm()
        url = base + method + ('?' + urllib.parse.urlencode(params) if params else '')
        with urllib.request.urlopen(url, timeout=30) as r:
            return json.loads(r.read())['result']


def step_login(s):
    s.start()
    time.sleep(4)
    url, user, password = s.creds()
    # Pole adresu ma fokus od startu, pole loginu po przejściu dalej.
    s.type_stdin(url)
    s.key('Return')
    s.wait_settled((0, 0, W, H), time.monotonic(), timeout=20, quiet=1.5)
    s.type_stdin(user)
    s.key('Tab')
    s.type_stdin(password)
    s.key('Return')
    t0 = time.monotonic()
    took = s.wait_list(t0, timeout=180)
    time.sleep(10)
    s.record('login', list_s=took and round(took, 2), **s.mem())


def step_cold(s, n=3):
    for i in range(int(n)):
        s.stop()
        t0 = s.start()
        took = s.wait_list(t0)
        time.sleep(10)
        s.record('cold', run=i, list_s=took and round(took, 2), **s.mem())


def step_open(s, index=0):
    row = s.rows()[int(index)]
    t0 = time.monotonic()
    s.click(140, row)
    changed, settled = s.wait_settled(TIMELINE, t0)
    s.record('open', first_change_s=changed and round(changed, 2),
             settled_s=settled and round(settled, 2), **s.mem())


def frame_stats(events):
    """Czasy klatek z osi czasu silnika: UI = Animator::BeginFrame, raster = Rasterizer::DoDraw
    (albo GPURasterizer::Draw w starszych silnikach)."""
    open_b = {}
    out = {'ui': [], 'raster': []}
    names = {'Animator::BeginFrame': 'ui', 'Rasterizer::DoDraw': 'raster',
             'GPURasterizer::Draw': 'raster'}
    for e in events:
        kind = names.get(e.get('name'))
        if not kind:
            continue
        ph = e.get('ph')
        if ph == 'X':
            out[kind].append(e.get('dur', 0) / 1000)
        elif ph == 'B':
            open_b[(kind, e.get('tid'))] = e['ts']
        elif ph == 'E' and (kind, e.get('tid')) in open_b:
            out[kind].append((e['ts'] - open_b.pop((kind, e.get('tid')))) / 1000)

    def summary(values):
        if not values:
            return None
        v = sorted(values)
        pick = lambda q: round(v[min(len(v) - 1, int(q * len(v)))], 2)
        return {'n': len(v), 'p50_ms': pick(0.5), 'p90_ms': pick(0.9), 'p99_ms': pick(0.99),
                'max_ms': round(v[-1], 2), 'over_16ms': sum(1 for x in v if x > 16.7)}
    return {k: summary(v) for k, v in out.items()}


def step_scroll(s, n=20):
    vm = s.vm()
    if vm:
        s.vm_call('setVMTimelineFlags', recordedStreams='[Embedder,Dart,GC]')
        s.vm_call('clearVMTimeline')
    s.click(780, 400)  # fokus na osi bez klikania w wiadomość
    s.key('Escape')
    t0 = time.monotonic()
    for _ in range(int(n)):
        subprocess.run(['xdotool', 'mousemove', '780', '360', 'click', '--repeat', '10',
                        '--delay', '15', '4'], check=False)
        time.sleep(0.25)
    scroll_s = time.monotonic() - t0
    _, settled = s.wait_settled(TIMELINE, time.monotonic(), timeout=30)
    data = {'scroll_s': round(scroll_s, 2), 'after_settle_s': settled and round(settled, 2)}
    if vm:
        events = s.vm_call('getVMTimeline').get('traceEvents', [])
        data['frames'] = frame_stats(events)
    s.record('scroll', **data, **s.mem())


def step_switch(s, n=30, first=0):
    rows = s.rows()[int(first):int(first) + 10]
    for i in range(int(n)):
        s.click(140, rows[i % len(rows)])
        time.sleep(1.2)
    time.sleep(5)
    s.record('switch', n=int(n), **s.mem())


def step_pair(s, n=20, a=0, b=2):
    """N przełączeń tam i z powrotem między wierszami A i B listy."""
    rows = s.rows()
    for i in range(int(n)):
        s.click(140, rows[int(a) if i % 2 == 0 else int(b)])
        time.sleep(1.5)
    time.sleep(5)
    s.record('pair', n=int(n), a=int(a), b=int(b), **s.mem())


def step_videos(s, n=10, query='f18-'):
    s.key('ctrl+k')
    time.sleep(0.8)
    s.type_stdin(query)
    time.sleep(1.5)
    s.key('Return')
    time.sleep(4)
    before = s.mem()
    played = 0
    for i in range(int(n)):
        # Od dołu: każdy film ma 3 wiadomości tekstowe pod sobą (rc_fixture.py upload).
        subprocess.run(['xdotool', 'mousemove', '780', '360', 'click', '--repeat', str(2 if i else 1),
                        '--delay', '40', '4'], check=False)
        time.sleep(1.5)
        target = find_play(s)
        if target:
            s.click(*target)
            time.sleep(4)
            s.click(*target)
            played += 1
        time.sleep(0.5)
    time.sleep(5)
    s.record('videos', played=played, before=before, **s.mem())


def step_playexit(s, n=40, a=0, b=2, wait=2.0):
    """N razy: pokój A (z filmami), Odtwórz przy najniższym filmie, po WAIT sekundach (także
    ułamek sekundy: szybkie wyjście w trakcie otwierania) przejście do pokoju B. Potem RSS."""
    rows = s.rows()
    before = s.mem()
    played = 0
    for _ in range(int(n)):
        s.click(140, rows[int(a)])
        time.sleep(2.5)
        target = find_play(s)
        if target:
            s.click(*target)
            played += 1
        time.sleep(float(wait))
        s.click(140, rows[int(b)])
        time.sleep(1.5)
    time.sleep(5)
    s.record('playexit', n=int(n), wait=float(wait), played=played, before=before, **s.mem())


PLAY_STRIP = (300, 60, 160, 640)  # lewy pas osi: przycisk odtwarzania pod obrazem filmu


def find_play(s, region=PLAY_STRIP):
    """Środek przycisku odtwarzania (ciemne kółko ok. 16 px z jasnym trójkątem) przy lewej
    krawędzi odtwarzacza, najniższy na ekranie. Treść podglądu (klatka, ciemna zaślepka) nie
    ma znaczenia: kółko musi mieć jasne otoczenie, a litery są za cienkie."""
    x0, y0, w, h = region
    raw = s.grab(region)
    if len(raw) < w * h * 3:
        return None
    dark = bytearray(w * h)
    for i in range(w * h):
        r, g, b = raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2]
        dark[i] = 1 if max(r, g, b) < 90 else 0

    def fraction(cx, cy, radius_in, radius_out):
        hit = total = 0
        for yy in range(cy - radius_out, cy + radius_out + 1):
            for xx in range(cx - radius_out, cx + radius_out + 1):
                d2 = (xx - cx) ** 2 + (yy - cy) ** 2
                if radius_in ** 2 <= d2 <= radius_out ** 2:
                    total += 1
                    hit += dark[yy * w + xx]
        return hit / total if total else 0

    best = None
    for cy in range(14, h - 14, 2):
        for cx in range(14, w - 14, 2):
            if not dark[cy * w + cx - 5] or not dark[cy * w + cx + 6]:
                continue
            # Pierścień kółka ciemny, otoczenie jasne.
            if fraction(cx, cy, 5, 7) < 0.8 or fraction(cx, cy, 11, 13) > 0.1:
                continue
            if best is None or cy > best[1]:
                best = (cx, cy)
    if not best:
        return None
    return x0 + best[0], y0 + best[1]


def step_heap(s, name='heap'):
    """Liczby obiektów Darta według klas po pełnym GC (tylko z VM service, wersja profile).
    Zapis do WYNIKI.NAME.json; z poprzednim zapisem tej sesji wypisuje klasy, które urosły."""
    vm = s.vm_call('getVM')
    isolate = next(i['id'] for i in vm['isolates'] if i['name'] == 'main')
    profile = s.vm_call('getAllocationProfile', isolateId=isolate, gc='true')
    classes = {}
    for m in profile['members']:
        cls = m['class'].get('name', '?')
        lib = m['class'].get('library', {}).get('uri', '')
        key = f'{lib}:{cls}' if lib else cls
        classes[key] = [m.get('instancesCurrent', 0), m.get('bytesCurrent', 0)]
    path = f'{s.out}.{name}.json'
    with open(path, 'w') as f:
        json.dump(classes, f)
    usage = s.vm_call('getMemoryUsage', isolateId=isolate)
    data = {'heap_mb': round(usage['heapUsage'] / 2**20, 1),
            'external_mb': round(usage['externalUsage'] / 2**20, 1)}
    others = {}
    for i in vm['isolates']:
        if i['id'] != isolate:
            u = s.vm_call('getMemoryUsage', isolateId=i['id'])
            others[i['name']] = round((u['heapUsage'] + u['externalUsage']) / 2**20, 1)
    data['other_isolates_mb'] = others
    if s.last_heap:
        grown = sorted(((v[1] - s.last_heap.get(k, [0, 0])[1], v[0] - s.last_heap.get(k, [0, 0])[0], k)
                        for k, v in classes.items()), reverse=True)[:25]
        data['grown'] = [{'class': k, 'bytes': b, 'instances': n} for b, n, k in grown if b > 0]
    s.last_heap = classes
    s.record('heap', name=name, **data, **s.mem())


def step_sample(s, seconds=3600, every=60):
    end = time.monotonic() + float(seconds)
    while time.monotonic() < end:
        s.record('sample', **s.mem())
        time.sleep(float(every))
    s.record('sample', **s.mem())


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--session', required=True)
    ap.add_argument('--state', required=True)
    ap.add_argument('--index', type=int, default=0)
    ap.add_argument('--role', default='app2')
    ap.add_argument('--out', required=True)
    ap.add_argument('--start-args', default='')
    ap.add_argument('steps', nargs='+')
    args = ap.parse_args()
    s = Session(args)
    steps = {'login': step_login, 'cold': step_cold, 'open': step_open, 'scroll': step_scroll,
             'switch': step_switch, 'heap': step_heap, 'pair': step_pair, 'videos': step_videos,
             'playexit': step_playexit, 'sample': step_sample,
             'rss': lambda s: s.record('rss', **s.mem())}
    for spec in args.steps:
        name, *params = spec.split(':')
        if name not in steps:
            raise SystemExit(f'nieznany krok: {name}')
        if name != 'login' and name != 'cold' and not s.pid():
            s.start()
            time.sleep(15)
        steps[name](s, *params)


if __name__ == '__main__':
    main()
