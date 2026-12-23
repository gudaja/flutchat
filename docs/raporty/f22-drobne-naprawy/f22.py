#!/usr/bin/env python3
"""Konta, pokoje i wiadomości do prób f22 na serwerze jednorazowym.

  f22.py setup URL ENV            konta a (aplikacja, właściciel pokoi) i b, kanał k i grupa g
  f22.py room KLUCZ                            kolejny kanał f22-KLUCZ-… (właściciel a, członek b)
  f22.py post KTO POKÓJ TEKST [tmid [tshow]]   wiadomość (KTO: a|b, POKÓJ: k|g|id), wypisuje _id
  f22.py many KTO POKÓJ N [PRZEDROSTEK]        N wiadomości po kolei
  f22.py get KTO ŚCIEŻKA                       GET /api/v1/ŚCIEŻKA (bez tokenów w wyniku)
  f22.py call KTO METODA ŚCIEŻKA JSON          dowolne wywołanie REST
  f22.py tok KTO PLIK                          plik „uid token” (600) dla sterownika web
  f22.py type KTO login|pass EKRAN             wpisuje login albo hasło przez xdotool, bez wypisywania
  f22.py cleanup                               usuwa pokoje i konta, wylogowuje tokeny

Stan (z hasłami jednorazowych kont) w $F22_STATE, domyślnie /tmp/f22/state.json, prawa 600.
Plik ENV to `.env` serwera, tylko do odczytu; hasło administratora nie trafia do stanu.
"""
import hashlib
import json
import os
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.request

STATE = os.environ.get('F22_STATE', '/tmp/f22/state.json')


def read_env(path):
    env = {}
    with open(path) as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith('#') and '=' in line:
                k, v = line.split('=', 1)
                env[k.strip()] = v.strip().strip('"').strip("'")
    return env


def call(base, method, path, body=None, auth=None, apw=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(base + '/api/v1/' + path, data=data, method=method)
    req.add_header('Content-Type', 'application/json')
    if auth:
        req.add_header('X-User-Id', auth['userId'])
        req.add_header('X-Auth-Token', auth['authToken'])
    if apw:
        req.add_header('x-2fa-code', hashlib.sha256(apw.encode()).hexdigest())
        req.add_header('x-2fa-method', 'password')
    for attempt in range(5):
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                return json.loads(r.read() or b'{}')
        except urllib.error.HTTPError as e:
            body = e.read()[:300]
            if e.code == 429 and attempt < 4:
                time.sleep(3)
                continue
            raise SystemExit(f'{method} {path}: HTTP {e.code} {body!r}')


def login(base, user, password):
    r = call(base, 'POST', 'login', {'user': user, 'password': password})
    return {'userId': r['data']['userId'], 'authToken': r['data']['authToken']}


def save(state):
    os.makedirs(os.path.dirname(STATE), mode=0o700, exist_ok=True)
    fd = os.open(STATE, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, 'w') as f:
        json.dump(state, f)


def load():
    with open(STATE) as f:
        return json.load(f)


def auth_of(state, who):
    user = state['users'][who]
    if 'auth' not in user:
        user['auth'] = login(state['url'], user['username'], user['password'])
        save(state)
    return user['auth']


def room_id(state, room):
    return state['rooms'][room]['id'] if room in state['rooms'] else room


def setup(url, env_path):
    env = read_env(env_path)
    apw = env['RC_ADMIN_PASSWORD']
    admin = login(url, env['RC_ADMIN_USER'], apw)
    tag = secrets.token_hex(3)
    state = {'url': url, 'env': env_path, 'tag': tag, 'users': {}, 'rooms': {}}
    save(state)
    for who in ('a', 'b'):
        name = f'f22{who}{tag}'
        pw = secrets.token_urlsafe(18)
        r = call(url, 'POST', 'users.create', {
            'username': name, 'name': f'F22 {who.upper()}', 'email': f'{name}@example.invalid',
            'password': pw, 'verified': True, 'joinDefaultChannels': False,
            'requirePasswordChange': False, 'sendWelcomeEmail': False,
        }, auth=admin, apw=apw)
        state['users'][who] = {'username': name, 'password': pw, 'id': r['user']['_id']}
        save(state)
    a = auth_of(state, 'a')
    other = [state['users']['b']['username']]
    r = call(url, 'POST', 'channels.create', {'name': f'f22-k-{tag}', 'members': other}, auth=a)
    state['rooms']['k'] = {'id': r['channel']['_id'], 'name': r['channel']['name']}
    save(state)
    r = call(url, 'POST', 'groups.create', {'name': f'f22-g-{tag}', 'members': other}, auth=a)
    state['rooms']['g'] = {'id': r['group']['_id'], 'name': r['group']['name']}
    save(state)
    print('ok', tag, state['rooms']['k']['name'], state['rooms']['g']['name'])


def room(key):
    state = load()
    other = [state['users']['b']['username']]
    r = call(state['url'], 'POST', 'channels.create',
             {'name': f"f22-{key}-{state['tag']}", 'members': other}, auth=auth_of(state, 'a'))
    state['rooms'][key] = {'id': r['channel']['_id'], 'name': r['channel']['name']}
    save(state)
    print(r['channel']['name'])


def post(who, room, text, tmid=None, tshow=None):
    state = load()
    msg = {'rid': room_id(state, room), 'msg': text}
    if tmid:
        msg['tmid'] = tmid
        if tshow:
            msg['tshow'] = True
    r = call(state['url'], 'POST', 'chat.sendMessage', {'message': msg}, auth=auth_of(state, who))
    print(r['message']['_id'])


def many(who, room, n, prefix='w'):
    state = load()
    auth = auth_of(state, who)
    rid = room_id(state, room)
    for i in range(int(n)):
        call(state['url'], 'POST', 'chat.sendMessage',
             {'message': {'rid': rid, 'msg': f'{prefix} {i:03d}'}}, auth=auth)
    print('ok', n)


def redact(obj):
    s = json.dumps(obj, ensure_ascii=False)
    state = load()
    for user in state['users'].values():
        if 'auth' in user:
            s = s.replace(user['auth']['authToken'], '***')
    return s


def tok(who, path):
    state = load()
    a = auth_of(state, who)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, 'w') as f:
        f.write(f"{a['userId']} {a['authToken']}")


def type_(who, what, display):
    state = load()
    user = state['users'][who]
    value = user['username'] if what == 'login' else user['password']
    env = dict(os.environ, DISPLAY=display)
    subprocess.run(['xdotool', 'type', '--delay', '30', '--', value], env=env, check=True)


def cleanup():
    state = load()
    url = state['url']
    env = read_env(state['env'])
    apw = env['RC_ADMIN_PASSWORD']
    admin = login(url, env['RC_ADMIN_USER'], apw)
    for room in state['rooms'].values():
        try:
            call(url, 'POST', 'rooms.delete', {'roomId': room['id']}, auth=admin, apw=apw)
        except SystemExit as e:
            print('pokój:', e)
    for user in state['users'].values():
        try:
            call(url, 'POST', 'users.delete', {'userId': user['id'], 'confirmRelinquish': True},
                 auth=admin, apw=apw)
        except SystemExit as e:
            print('konto:', e)
    call(url, 'POST', 'logout', {}, auth=admin)
    print('usunięte')


if __name__ == '__main__':
    cmd, *rest = sys.argv[1:]
    if cmd == 'setup':
        setup(*rest)
    elif cmd == 'room':
        room(*rest)
    elif cmd == 'post':
        post(*rest)
    elif cmd == 'many':
        many(*rest)
    elif cmd == 'get':
        state = load()
        print(redact(call(state['url'], 'GET', rest[1], auth=auth_of(state, rest[0]))))
    elif cmd == 'call':
        state = load()
        body = json.loads(rest[3]) if len(rest) > 3 else None
        print(redact(call(state['url'], rest[1], rest[2], body, auth=auth_of(state, rest[0]))))
    elif cmd == 'tok':
        tok(*rest)
    elif cmd == 'type':
        type_(*rest)
    elif cmd == 'cleanup':
        cleanup()
    else:
        raise SystemExit(__doc__)
