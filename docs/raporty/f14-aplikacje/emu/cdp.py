#!/usr/bin/env python3
"""Sterowanie Chrome przez CDP: cdp.py PORT polecenie [argumenty]...

Polecenia (można łączyć, rozdzielając `--`):
  nav URL | eval JS | shot PLIK | click X Y | clicktext TEKST | type TEKST | key KLAWISZ
  size W H | login UŻYTKOWNIK (token z pliku .tok-<użytkownik>, nie wypisywany) | sleep S
  zoom SKALA (np. 2 dla tekstu 200%)
"""
import asyncio
import base64
import json
import os
import sys
import urllib.request

import websockets

TOKDIR = os.environ.get('F14_TOKDIR', '.')


async def main(port, cmds):
    tabs = json.load(urllib.request.urlopen(f'http://127.0.0.1:{port}/json'))
    page = next(t for t in tabs if t['type'] == 'page')
    async with websockets.connect(page['webSocketDebuggerUrl'], max_size=50_000_000) as ws:
        n = 0

        async def call(method, **params):
            nonlocal n
            n += 1
            my = n
            await ws.send(json.dumps({'id': my, 'method': method, 'params': params}))
            while True:
                m = json.loads(await ws.recv())
                if m.get('method') == 'Runtime.exceptionThrown':
                    d = m['params']['exceptionDetails']
                    print('EXC', (d.get('exception') or {}).get('description', d.get('text'))[:2000])
                if m.get('method') == 'Runtime.consoleAPICalled' and m['params']['type'] == 'error':
                    print('CON', ' '.join(str(a.get('value', a.get('description', '')))[:1500] for a in m['params']['args']))
                if m.get('id') == my:
                    if 'error' in m:
                        raise RuntimeError(m['error'])
                    return m.get('result')

        async def ev(js):
            r = await call('Runtime.evaluate', expression=js, awaitPromise=True, returnByValue=True)
            return r.get('result', {}).get('value')

        for c in cmds:
            op, args = c[0], c[1:]
            if op == 'nav':
                await call('Page.navigate', url=args[0])
                await asyncio.sleep(float(args[1]) if len(args) > 1 else 4)
            elif op == 'eval':
                print(json.dumps(await ev(args[0]), ensure_ascii=False))
            elif op == 'shot':
                r = await call('Page.captureScreenshot', format='png')
                open(args[0], 'wb').write(base64.b64decode(r['data']))
            elif op == 'size':
                await call('Emulation.setDeviceMetricsOverride', width=int(args[0]), height=int(args[1]),
                           deviceScaleFactor=1, mobile=False)
            elif op == 'zoom':
                await ev(f'document.documentElement.style.fontSize = "{float(args[0]) * 100}%"')
            elif op in ('click', 'dblclick'):
                x, y = float(args[0]), float(args[1])
                for t in ('mouseMoved', 'mousePressed', 'mouseReleased'):
                    await call('Input.dispatchMouseEvent', type=t, x=x, y=y, button='left',
                               clickCount=2 if op == 'dblclick' else 1)
                await asyncio.sleep(0.5)
            elif op == 'clicktext':
                # Ostatni widoczny element z dokładnie tym tekstem (np. przycisk w najnowszej wiadomości).
                js = '''(() => { const want = %s; const all = [...document.querySelectorAll('button, [role=button], [role=menuitem], [role=option], a, label, span, div, li')]
                  .filter(e => (e.innerText||'').trim() === want && e.offsetParent !== null);
                  const e = all[all.length-1]; if (!e) return null; e.scrollIntoView({block:'center'});
                  const r = e.getBoundingClientRect(); return [r.x + r.width/2, r.y + r.height/2]; })()''' % json.dumps(args[0])
                pos = await ev(js)
                if not pos:
                    print('nie ma:', args[0])
                    continue
                for t in ('mouseMoved', 'mousePressed', 'mouseReleased'):
                    await call('Input.dispatchMouseEvent', type=t, x=pos[0], y=pos[1], button='left', clickCount=1)
                await asyncio.sleep(0.7)
            elif op == 'type':
                await call('Input.insertText', text=args[0])
            elif op == 'key':
                key = args[0]
                codes = {'Enter': 13, 'Tab': 9, 'Escape': 27, 'ArrowDown': 40, 'ArrowUp': 38, 'Backspace': 8,
                         'Space': 32}
                kc = codes.get(key, 0)
                text = '\r' if key == 'Enter' else (' ' if key == 'Space' else '')
                await call('Input.dispatchKeyEvent', type='keyDown', key=key if key != 'Space' else ' ',
                           windowsVirtualKeyCode=kc, text=text)
                await call('Input.dispatchKeyEvent', type='keyUp', key=key if key != 'Space' else ' ',
                           windowsVirtualKeyCode=kc)
                await asyncio.sleep(0.3)
            elif op == 'login':
                uid, tok = open(os.path.join(TOKDIR, f'.tok-{args[0]}')).read().split()
                await ev(f'''localStorage.setItem('Meteor.loginToken', {json.dumps(tok)});
                    localStorage.setItem('Meteor.userId', {json.dumps(uid)});
                    localStorage.setItem('Meteor.loginTokenExpires', new Date(Date.now()+864e5*30).toString()); 1''')
                print('zalogowano', args[0])
            elif op == 'enable':
                await call('Runtime.enable')
            elif op == 'listen':
                await call('Runtime.enable')
                end = asyncio.get_event_loop().time() + float(args[0])
                while asyncio.get_event_loop().time() < end:
                    try:
                        m = json.loads(await asyncio.wait_for(ws.recv(), 0.5))
                    except asyncio.TimeoutError:
                        continue
                    if m.get('method') == 'Runtime.exceptionThrown':
                        d = m['params']['exceptionDetails']
                        print('EXC', (d.get('exception') or {}).get('description', d.get('text'))[:1500])
                    elif m.get('method') == 'Runtime.consoleAPICalled' and m['params']['type'] in ('error', 'warning'):
                        print('CON', ' '.join(str(a.get('value', a.get('description', '')))[:800] for a in m['params']['args']))
            elif op == 'sleep':
                await asyncio.sleep(float(args[0]))
            else:
                print('nieznane', op)


if __name__ == '__main__':
    port = sys.argv[1]
    cmds, cur = [], []
    for a in sys.argv[2:]:
        if a == '--':
            if cur:
                cmds.append(cur)
            cur = []
        else:
            cur.append(a)
    if cur:
        cmds.append(cur)
    asyncio.run(main(port, cmds))
