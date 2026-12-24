#!/usr/bin/env python3
"""Jednorazowe konta i pokoje na serwerach testowych do prób na żywo (f18).

  rc_fixture.py setup  STAN URL=ENV [URL=ENV ...]   konta app1, app2, nadawca i pokój na każdym serwerze
  rc_fixture.py burst  STAN [n] [odstęp_s] [0,1]    seria wzmianek do kont (wszystkich serwerów) naraz
  rc_fixture.py upload STAN INDEKS PLIK...         pliki (filmy, nagrania) do pokoju serwera INDEKS
  rc_fixture.py bulk   STAN INDEKS [POKOJE] [WIAD]  duże konto app2: wiele pokoi z wiadomościami
  rc_fixture.py history STAN INDEKS [WIAD] [CO_ILE]  długi pokój app2: WIAD wiadomości, co CO_ILE-ta to obraz
  rc_fixture.py live   STAN INDEKS SEKUNDY [ODSTĘP]  ruch na żywo: nadawca pisze do długiego pokoju i do pokoi z bulk
  rc_fixture.py creds  STAN INDEKS                  login i hasło konta aplikacji (dla potoku do aplikacji)
  rc_fixture.py revoke STAN INDEKS [ROLA]           unieważnia tokeny konta (odrzucony token)
  rc_fixture.py cleanup STAN                        usuwa utworzone konta i pokoje

Plik ENV to `.env` serwera (czytany, nie wypisywany). STAN ma prawa 600 i zawiera hasła
jednorazowych kont: trzymaj go poza repozytorium. Hasła administratora nie trafiają do STANU.
"""
import hashlib
import json
import os
import secrets
import sys
import threading
import time
import urllib.request


def read_env(path):
    env = {}
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith('#') or '=' not in line:
                continue
            k, v = line.split('=', 1)
            env[k.strip()] = v.strip().strip('"').strip("'")
    return env


def call(base, method, path, body=None, auth=None, admin_password=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(base + '/api/v1/' + path, data=data, method=method)
    req.add_header('Content-Type', 'application/json')
    if auth:
        req.add_header('X-User-Id', auth['userId'])
        req.add_header('X-Auth-Token', auth['authToken'])
    if admin_password:
        req.add_header('x-2fa-code', hashlib.sha256(admin_password.encode()).hexdigest())
        req.add_header('x-2fa-method', 'password')
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read() or b'{}')
    except urllib.error.HTTPError as e:
        raise SystemExit(f'{method} {path}: HTTP {e.code} {e.read()[:300]!r}')


def login(base, user, password):
    r = call(base, 'POST', 'login', {'user': user, 'password': password})
    return {'userId': r['data']['userId'], 'authToken': r['data']['authToken']}


def save(path, state):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, 'w') as f:
        json.dump(state, f)


def load(path):
    with open(path) as f:
        return json.load(f)


def setup(path, pairs):
    state = {'servers': []}
    tag = secrets.token_hex(3)
    for pair in pairs:
        url, env_path = pair.split('=', 1)
        env = read_env(env_path)
        apw = env['RC_ADMIN_PASSWORD']
        admin = login(url, env['RC_ADMIN_USER'], apw)
        server = {'url': url, 'env': env_path, 'users': [], 'rooms': []}
        state['servers'].append(server)
        save(path, state)
        for role in ('app1', 'app2', 'nad'):
            name = f'f18{role}{tag}'
            pw = secrets.token_urlsafe(18)
            r = call(url, 'POST', 'users.create', {
                'username': name, 'name': f'F18 {role}', 'email': f'{name}@example.invalid',
                'password': pw, 'verified': True, 'joinDefaultChannels': False,
                'requirePasswordChange': False, 'sendWelcomeEmail': False,
            }, auth=admin, admin_password=apw)
            server['users'].append({'role': role, 'username': name, 'password': pw,
                                    'id': r['user']['_id']})
            save(path, state)
        sender = next(u for u in server['users'] if u['role'] == 'nad')
        auth = login(url, sender['username'], sender['password'])
        members = [u['username'] for u in server['users'] if u['role'] != 'nad']
        r = call(url, 'POST', 'groups.create', {'name': f'f18-{tag}', 'members': members}, auth=auth)
        server['rooms'].append({'id': r['group']['_id'], 'name': r['group']['name']})
        save(path, state)
    print('ok', tag)


def burst(path, n=10, gap=0.2, only=None):
    state = load(path)
    servers = state['servers']
    if only:
        servers = [servers[int(i)] for i in only.split(',')]

    def one(server):
        sender = next(u for u in server['users'] if u['role'] == 'nad')
        auth = login(server['url'], sender['username'], sender['password'])
        targets = ' '.join('@' + u['username'] for u in server['users'] if u['role'] != 'nad')
        for i in range(n):
            call(server['url'], 'POST', 'chat.postMessage',
                 {'roomId': server['rooms'][0]['id'], 'text': f'{targets} wzmianka {i} {time.time():.3f}'},
                 auth=auth)
            time.sleep(gap)

    threads = [threading.Thread(target=one, args=(s,)) for s in servers]
    for t in threads:
        t.start()
    for t in threads:
        t.join()


def upload(path, index, files, text_between=3):
    """Pliki (np. filmy i nagrania) od nadawcy do pokoju serwera INDEKS, każdy jako osobna
    wiadomość, a między nimi kilka zwykłych wiadomości, żeby oś trzeba było przewijać."""
    import mimetypes
    import uuid
    server = load(path)['servers'][int(index)]
    sender = next(u for u in server['users'] if u['role'] == 'nad')
    auth = login(server['url'], sender['username'], sender['password'])
    rid = server['rooms'][0]['id']
    for n, name in enumerate(files):
        boundary = uuid.uuid4().hex
        with open(name, 'rb') as f:
            content = f.read()
        mime = mimetypes.guess_type(name)[0] or 'application/octet-stream'
        body = (f'--{boundary}\r\nContent-Disposition: form-data; name="file"; '
                f'filename="{os.path.basename(name)}"\r\nContent-Type: {mime}\r\n\r\n').encode()
        body += content + f'\r\n--{boundary}--\r\n'.encode()
        req = urllib.request.Request(f"{server['url']}/api/v1/rooms.media/{rid}", data=body,
                                     method='POST')
        req.add_header('Content-Type', f'multipart/form-data; boundary={boundary}')
        req.add_header('X-User-Id', auth['userId'])
        req.add_header('X-Auth-Token', auth['authToken'])
        with urllib.request.urlopen(req, timeout=60) as r:
            file_id = json.loads(r.read())['file']['_id']
        call(server['url'], 'POST', f'rooms.mediaConfirm/{rid}/{file_id}', {}, auth=auth)
        for i in range(text_between):
            call(server['url'], 'POST', 'chat.postMessage',
                 {'roomId': rid, 'text': f'tekst {n}.{i}'}, auth=auth)
    print('wysłane', len(files))


def bulk(path, index, rooms=100, messages=20):
    """Duże konto: ROOMS prywatnych pokoi od nadawcy z kontem app2, w każdym MESSAGES wiadomości
    (pierwsza synchronizacja trwa). Pokoje trafiają do STANU, więc cleanup je usuwa."""
    from concurrent.futures import ThreadPoolExecutor
    rooms, messages = int(rooms), int(messages)
    state = load(path)
    server = state['servers'][int(index)]
    sender = next(u for u in server['users'] if u['role'] == 'nad')
    member = next(u for u in server['users'] if u['role'] == 'app2')
    auth = login(server['url'], sender['username'], sender['password'])
    tag = secrets.token_hex(2)

    def one(i):
        r = call(server['url'], 'POST', 'groups.create',
                 {'name': f'f21-duze-{tag}-{i:03d}', 'members': [member['username']]}, auth=auth)
        rid = r['group']['_id']
        for m in range(messages):
            call(server['url'], 'POST', 'chat.postMessage',
                 {'roomId': rid, 'text': f'wiadomość {m} w pokoju {i}'}, auth=auth)
        return {'id': rid, 'name': r['group']['name']}

    try:
        with ThreadPoolExecutor(8) as pool:
            list(pool.map(one, range(rooms)))
    finally:
        # Także po błędzie: wszystkie utworzone pokoje nadawcy z tym przedrostkiem do STANU.
        known = {r['id'] for r in server['rooms']}
        mine = []
        while True:
            page = call(server['url'], 'GET', f'groups.list?count=100&offset={len(mine)}',
                        auth=auth)
            mine += page['groups']
            if not page['groups'] or len(mine) >= page['total']:
                break
        created = [{'id': g['_id'], 'name': g['name']} for g in mine
                   if g['name'].startswith('f21-duze-') and g['_id'] not in known]
        server['rooms'].extend(created)
        save(path, state)
        print('pokoje', len(created))


def _png(n, width=640, height=400):
    """Obraz PNG bez zależności: poziome pasy w kolorach zależnych od N (każdy plik inny)."""
    import struct
    import zlib
    rows = []
    for y in range(height):
        band = (y * 8 // height + n) % 8
        color = bytes(((n * 37 + band * 53) % 256, (n * 91 + band * 17) % 256, (band * 29 + 80) % 256))
        rows.append(b'\0' + color * width)
    raw = zlib.compress(b''.join(rows), 6)

    def chunk(kind, data):
        return (struct.pack('>I', len(data)) + kind + data
                + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff))
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', raw) + chunk(b'IEND', b''))


def _upload_bytes(server, auth, rid, name, content, mime, msg=None):
    import uuid
    boundary = uuid.uuid4().hex
    body = (f'--{boundary}\r\nContent-Disposition: form-data; name="file"; '
            f'filename="{name}"\r\nContent-Type: {mime}\r\n\r\n').encode()
    body += content + f'\r\n--{boundary}--\r\n'.encode()
    req = urllib.request.Request(f"{server['url']}/api/v1/rooms.media/{rid}", data=body, method='POST')
    req.add_header('Content-Type', f'multipart/form-data; boundary={boundary}')
    req.add_header('X-User-Id', auth['userId'])
    req.add_header('X-Auth-Token', auth['authToken'])
    with urllib.request.urlopen(req, timeout=60) as r:
        file_id = json.loads(r.read())['file']['_id']
    call(server['url'], 'POST', f'rooms.mediaConfirm/{rid}/{file_id}', {'msg': msg} if msg else {},
         auth=auth)


def history(path, index, messages=3000, every=15):
    """Długi pokój (f37): nadawca i app2, MESSAGES wiadomości, co EVERY-ta to obraz PNG 640x400.
    Wiadomości idą po kolei (kolejność na osi = kolejność wysłania)."""
    messages, every = int(messages), int(every)
    state = load(path)
    server = state['servers'][int(index)]
    sender = next(u for u in server['users'] if u['role'] == 'nad')
    member = next(u for u in server['users'] if u['role'] == 'app2')
    auth = login(server['url'], sender['username'], sender['password'])
    tag = secrets.token_hex(2)
    r = call(server['url'], 'POST', 'groups.create',
             {'name': f'f37-dlugi-{tag}', 'members': [member['username']]}, auth=auth)
    rid = r['group']['_id']
    server['rooms'].append({'id': rid, 'name': r['group']['name'], 'history': True})
    save(path, state)
    words = ('dzień', 'praca', 'wątek', 'serwer', 'obraz', 'plik', 'spotkanie', 'kod', 'test')
    for m in range(messages):
        if every and m % every == every - 1:
            _upload_bytes(server, auth, rid, f'obraz-{m}.png', _png(m), 'image/png', msg=f'obraz {m}')
        else:
            text = f'wiadomość {m}: ' + ' '.join(words[(m + k) % len(words)] for k in range(m % 30 + 3))
            call(server['url'], 'POST', 'chat.postMessage', {'roomId': rid, 'text': text}, auth=auth)
        if m % 500 == 499:
            print('wysłane', m + 1, flush=True)
    print('pokój', r['group']['name'], messages)


def live(path, index, seconds, gap=2.0):
    """Ruch na żywo przez SECONDS sekund: co GAP sekund wiadomość od nadawcy, na zmianę do
    długiego pokoju i do kolejnych pokoi z bulk (aktualizuje listę pokoi i liczniki)."""
    seconds, gap = float(seconds), float(gap)
    server = load(path)['servers'][int(index)]
    sender = next(u for u in server['users'] if u['role'] == 'nad')
    auth = login(server['url'], sender['username'], sender['password'])
    rooms = [r['id'] for r in server['rooms']]
    long_rooms = [r['id'] for r in server['rooms'] if r.get('history')] or rooms[:1]
    end = time.time() + seconds
    n = 0
    while time.time() < end:
        rid = long_rooms[0] if n % 2 == 0 else rooms[(n // 2) % len(rooms)]
        try:
            call(server['url'], 'POST', 'chat.postMessage',
                 {'roomId': rid, 'text': f'na żywo {n} {time.time():.0f}'}, auth=auth)
        except SystemExit as e:
            print('błąd:', e, flush=True)
        n += 1
        time.sleep(gap)
    print('wysłane na żywo', n)


def creds(path, index, role='app1'):
    server = load(path)['servers'][int(index)]
    user = next(u for u in server['users'] if u['role'] == role)
    sys.stdout.write(f"{server['url']}\n{user['username']}\n{user['password']}\n")


def revoke(path, index, role='app1'):
    """Unieważnia wszystkie tokeny konta (aplikacja dostanie 401), bez zmiany hasła."""
    server = load(path)['servers'][int(index)]
    user = next(u for u in server['users'] if u['role'] == role)
    auth = login(server['url'], user['username'], user['password'])
    call(server['url'], 'POST', 'users.removeOtherTokens', {}, auth=auth)
    call(server['url'], 'POST', 'logout', {}, auth=auth)
    print('unieważnione', user['username'])


def cleanup(path):
    state = load(path)
    for server in state['servers']:
        env = read_env(server['env'])
        apw = env['RC_ADMIN_PASSWORD']
        admin = login(server['url'], env['RC_ADMIN_USER'], apw)
        for room in server['rooms']:
            try:
                call(server['url'], 'POST', 'rooms.delete', {'roomId': room['id']}, auth=admin,
                     admin_password=apw)
            except SystemExit as e:
                print('pokój:', e)
        for user in server['users']:
            try:
                call(server['url'], 'POST', 'users.delete', {'userId': user['id'], 'confirmRelinquish': True},
                     auth=admin, admin_password=apw)
            except SystemExit as e:
                print('konto:', e)
    print('usunięte')


if __name__ == '__main__':
    cmd, path, *rest = sys.argv[1:]
    if cmd == 'setup':
        setup(path, rest)
    elif cmd == 'burst':
        burst(path, int(rest[0]) if rest else 10, float(rest[1]) if len(rest) > 1 else 0.2,
              rest[2] if len(rest) > 2 else None)
    elif cmd == 'upload':
        upload(path, rest[0], rest[1:])
    elif cmd == 'bulk':
        bulk(path, *rest)
    elif cmd == 'history':
        history(path, *rest)
    elif cmd == 'live':
        live(path, *rest)
    elif cmd == 'creds':
        creds(path, *rest)
    elif cmd == 'revoke':
        revoke(path, *rest)
    elif cmd == 'cleanup':
        cleanup(path)
    else:
        raise SystemExit(__doc__)
