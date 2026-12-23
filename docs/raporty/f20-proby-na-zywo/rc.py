#!/usr/bin/env python3
"""rc.py SERWER(3100|3200) KTO METODA ŚCIEŻKA [JSON]  — REST z tokenem w /tmp/f20/tok (nie wypisywany).
KTO: admin | nazwa użytkownika (hasło RC_TEST_PASSWORD) | nazwa:HASLOENV (hasło ze zmiennej środowiska)."""
import json, os, sys, urllib.request, urllib.error
# pliki .env serwerów (tylko do odczytu): F20_ENV_3100, F20_ENV_3200
ENVS = {'3100': os.environ.get('F20_ENV_3100', ''), '3200': os.environ.get('F20_ENV_3200', '')}
def env(port):
    d = {}
    for l in open(ENVS[port]):
        l = l.strip()
        if l and not l.startswith('#') and '=' in l:
            k, v = l.split('=', 1); d[k] = v.strip().strip('"').strip("'")
    return d
def req(port, method, path, body=None, auth=None):
    url = f'http://127.0.0.1:{port}{path}'
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(url, data=data, method=method)
    r.add_header('content-type', 'application/json')
    if auth: r.add_header('X-User-Id', auth[0]); r.add_header('X-Auth-Token', auth[1])
    try:
        with urllib.request.urlopen(r, timeout=30) as resp: return resp.status, json.loads(resp.read() or b'{}')
    except urllib.error.HTTPError as e:
        try: return e.code, json.loads(e.read() or b'{}')
        except Exception: return e.code, {}
def token(port, who):
    f = f'/tmp/f20/tok/{port}-{who.split(":")[0]}'
    if os.path.exists(f) and os.path.getsize(f):
        return open(f).read().split()
    e = env(port)
    if who == 'admin': u, p = e['RC_ADMIN_USER'], e['RC_ADMIN_PASSWORD']
    elif ':' in who: u, var = who.split(':'); p = os.environ[var]
    else: u, p = who, e['RC_TEST_PASSWORD']
    st, d = req(port, 'POST', '/api/v1/login', {'user': u, 'password': p})
    if st != 200: sys.exit(f'login {u}: {st} {d.get("error")}')
    t = [d['data']['userId'], d['data']['authToken']]
    fd = os.open(f, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600); os.write(fd, ' '.join(t).encode()); os.close(fd)
    return t
def forget(port, who):
    f = f'/tmp/f20/tok/{port}-{who.split(":")[0]}'
    if os.path.exists(f): os.remove(f)
if __name__ == '__main__':
    port, who, method, path = sys.argv[1:5]
    body = None
    if len(sys.argv) > 5:
        a = sys.argv[5]
        if '@TESTPW@' in a: a = a.replace('@TESTPW@', env(port)['RC_TEST_PASSWORD'])
        body = json.loads(a)
    st, d = req(port, method, path, body, token(port, who))
    if path.endswith('/logout') and st == 200: forget(port, who)
    s = json.dumps(d, ensure_ascii=False)
    for k in ('authToken',): s = s.replace(d.get('data', {}).get(k, '\0') if isinstance(d.get('data'), dict) else '\0', '***')
    print(st, s[:int(os.environ.get('RC_MAX', 3000))])
