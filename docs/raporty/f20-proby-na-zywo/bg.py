#!/usr/bin/env python3
"""Próba pracy w tle: co minutę wiadomość od f20-pisz (kanał f20-tlo, co 5. także rozmowa bezpośrednia),
pomiar czasu do zapisu w bazie aplikacji, pamięć, połączenia, wątki. bg.py MINUTY"""
import glob, json, os, random, sqlite3, string, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rc
N = int(sys.argv[1]) if len(sys.argv) > 1 else 60
W = '/tmp/f20/work'; SHOTS = os.environ['F20_SHOTS']
LOG = open(f'{W}/bg.jsonl', 'a')
db = glob.glob(f'{W}/home-bg/.local/share/flutchat/bazy/konto_*.sqlite')[0]
auth = rc.token('3200', 'f20-pisz')
st, d = rc.req('3200', 'GET', '/api/v1/channels.info?roomName=f20-tlo', auth=auth); ch = d['channel']['_id']
st, d = rc.req('3200', 'POST', '/api/v1/im.create', {'username': 'f20-bg'}, auth); dm = d['room']['_id']
def app_pid():
    out = subprocess.run(['pgrep', '-f', 'debug/bundle/flutchat$'], capture_output=True, text=True).stdout.split()
    return [p for p in out if os.readlink(f'/proc/{p}/exe').endswith('/bundle/flutchat') and b'home-bg' in open(f'/proc/{p}/environ','rb').read()][0]
def stats(pid):
    s = {}
    for l in open(f'/proc/{pid}/status'):
        k, v = l.split(':', 1)
        if k in ('VmRSS', 'VmHWM', 'Threads'): s[k] = v.strip()
    s['fds'] = len(os.listdir(f'/proc/{pid}/fd'))
    ss = subprocess.run(['ss', '-tnpH', 'state', 'established'], capture_output=True, text=True).stdout
    conns = [l for l in ss.splitlines() if f'pid={pid},' in l]
    s['tcp'] = len(conns); s['tcp3200'] = sum(1 for l in conns if l.split()[3].endswith(':3200'))
    return s
def present(mid):
    c = sqlite3.connect(f'file:{db}?mode=ro', uri=True, timeout=5)
    try: return c.execute('select count(*) from messages where id=?', (mid,)).fetchone()[0]
    finally: c.close()
def shot(name):
    subprocess.run(['import', '-window', 'root', f'{SHOTS}/{name}.png'], env={**os.environ, 'DISPLAY': ':95'})
pid = app_pid()
LOG.write(json.dumps({'ev': 'start', 't': time.time(), **stats(pid)}) + '\n'); LOG.flush(); shot('bg-t00')
start = time.time()
for i in range(1, N + 1):
    while time.time() < start + i * 60: time.sleep(0.5)
    targets = [('kanał', ch)] + ([('dm', dm)] if i % 5 == 0 else [])
    for kind, rid in targets:
        mid = f'f20bg{i:02d}' + ''.join(random.choice(string.ascii_letters) for _ in range(10))
        t0 = time.time()
        st, d = rc.req('3200', 'POST', '/api/v1/chat.sendMessage', {'message': {'_id': mid, 'rid': rid, 'msg': f'tło {i:02d} {kind} {time.strftime("%H:%M:%S")}'}}, auth)
        t1 = time.time(); lat = None
        while time.time() - t0 < 50:
            if present(mid): lat = round(time.time() - t0, 2); break
            time.sleep(0.2)
        LOG.write(json.dumps({'ev': 'msg', 'i': i, 'kind': kind, 'mid': mid, 'http': st, 'post_s': round(t1 - t0, 2), 'lat_s': lat}) + '\n')
    try: s = stats(pid)
    except Exception as e: s = {'err': str(e)}
    LOG.write(json.dumps({'ev': 'stats', 'i': i, 't': time.time(), **s}) + '\n'); LOG.flush()
    if i % 10 == 0: shot(f'bg-t{i:02d}')
c = sqlite3.connect(f'file:{db}?mode=ro', uri=True)
rows = c.execute("select id, rid from messages where id like 'f20bg%'").fetchall()
LOG.write(json.dumps({'ev': 'end', 'in_db': len(rows), 'distinct': len(set(r[0] for r in rows)), **stats(pid)}) + '\n'); LOG.flush()
