#!/usr/bin/env python3
"""Blokada i magazyn sesji w przeglądarce: headless Chrome sterowany przez CDP (f36, PRF-08).

    flutter build web -t integration_test/web_app_lock_app.dart -o /tmp/f36-lock-web
    python3 test/helpers/web_app_lock_check.py /tmp/f36-lock-web

Serwuje build na wolnym porcie i sprawdza z prawdziwym WebCrypto i localStorage:
odświeżenie strony (kod i licznik złych prób zostają), drugą kartę tego samego profilu
(licznik wspólny, bez darmowych prób) i start bez bezpiecznego kontekstu (adres
http://flutchat.test, mapowany na 127.0.0.1: blokada niedostępna, sesje tylko w pamięci).
Kod wyjścia 0, gdy wszystko się zgadza. Wymaga pakietu `websockets` i google-chrome.
"""

import asyncio
import functools
import http.server
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request

import websockets

PIN = '246810'


def free_port():
    with socket.socket() as s:
        s.bind(('127.0.0.1', 0))
        return s.getsockname()[1]


class Page:
    def __init__(self, ws):
        self.ws = ws
        self.next_id = 0
        self.console = []
        self.pending = {}
        self.task = asyncio.create_task(self.reader())

    async def reader(self):
        async for raw in self.ws:
            msg = json.loads(raw)
            if 'id' in msg and msg['id'] in self.pending:
                self.pending.pop(msg['id']).set_result(msg)
            elif msg.get('method') == 'Runtime.consoleAPICalled':
                text = ' '.join(str(a.get('value', '')) for a in msg['params']['args'])
                self.console.append(text)

    async def call(self, method, **params):
        self.next_id += 1
        fut = asyncio.get_running_loop().create_future()
        self.pending[self.next_id] = fut
        await self.ws.send(json.dumps({'id': self.next_id, 'method': method, 'params': params}))
        msg = await asyncio.wait_for(fut, 30)
        if 'error' in msg:
            raise RuntimeError(f'{method}: {msg["error"]}')
        return msg.get('result', {})

    async def f36(self, expr):
        r = await self.call('Runtime.evaluate', expression=expr, returnByValue=True,
                            awaitPromise=True)
        value = r['result'].get('value')
        if value is None:
            raise RuntimeError(f'{expr}: {r}')
        return json.loads(value)

    async def started(self, timeout=60):
        for _ in range(timeout * 10):
            for line in self.console:
                if line.startswith('F36 ') and '"step": "start"' in line.replace('":"', '": "'):
                    return json.loads(line[4:])
            await asyncio.sleep(0.1)
        raise TimeoutError(f'brak startu: {self.console}')

    async def load(self, url):
        self.console.clear()
        await self.call('Page.navigate', url=url)
        return await self.started()

    async def reload(self):
        self.console.clear()
        await self.call('Page.reload')
        return await self.started()


async def open_page(cdp_port, browser, url):
    target = (await browser.call('Target.createTarget', url='about:blank'))['targetId']
    ws = await websockets.connect(
        f'ws://127.0.0.1:{cdp_port}/devtools/page/{target}', max_size=None)
    page = Page(ws)
    await page.call('Runtime.enable')
    await page.call('Page.enable')
    return page, await page.load(url)


async def check(secure, insecure, cdp_port):
    with urllib.request.urlopen(f'http://127.0.0.1:{cdp_port}/json/version') as r:
        browser_ws = json.load(r)['webSocketDebuggerUrl']
    results = []

    def ok(name, cond, detail=''):
        results.append((name, bool(cond), json.dumps(detail, ensure_ascii=False)))

    async with websockets.connect(browser_ws, max_size=None) as bws:
        browser = Page(bws)
        first, start = await open_page(cdp_port, browser, secure)
        ok('bezpieczny kontekst: blokada dostępna, bez kodu', start['secureContext']
           and start['available'] and not start['enabled'] and start['status'] == 'unlocked',
           start)
        state = await first.f36(f'f36SetPin("{PIN}")')
        ok('ustawienie kodu', state['enabled'] and 'error' not in state, state)
        await first.f36('f36SaveSession()')

        state = await first.reload()
        ok('odświeżenie: zablokowana, kod z magazynu', state['status'] == 'locked'
           and not state['unreadable'] and not state['corrupted'], state)
        sessions = await first.f36('f36ReadSessions()')
        ok('odświeżenie: sesja zapisana', sessions.get('sessions') == 1
           and sessions['sessionsPersistent'], sessions)
        for _ in range(2):
            state = await first.f36('f36Unlock("000000")')
        ok('dwie złe próby w pierwszej karcie', state['failures'] == 2, state)

        second, state = await open_page(cdp_port, browser, secure)
        ok('druga karta: zablokowana, licznik z magazynu', state['status'] == 'locked'
           and state['failures'] == 2, state)
        for _ in range(2):
            state = await second.f36('f36Unlock("111111")')
        ok('druga karta liczy dalej', state['failures'] == 4, state)
        state = await first.f36('f36Unlock("222222")')
        ok('pierwsza karta nie dostaje darmowych prób (licznik 5, przerwa)',
           state['failures'] == 5 and state['wait'] is not None and state['wait'] > 0, state)
        state = await second.f36(f'f36Unlock("{PIN}")')
        ok('druga karta: przerwa z pierwszej obowiązuje także dla dobrego kodu',
           state.get('result') == 'MustWait' and state['status'] == 'locked', state)

        state = await first.reload()
        ok('odświeżenie w czasie przerwy: licznik i przerwa zostają', state['failures'] == 5
           and state['wait'] is not None and state['wait'] > 0, state)

        third, state = await open_page(cdp_port, browser, insecure)
        ok('bez bezpiecznego kontekstu: start bez zasłony, blokada niedostępna',
           state['secureContext'] is False and not state['available']
           and not state['enabled'] and state['status'] == 'unlocked', state)
        state = await third.f36(f'f36SetPin("{PIN}")')
        ok('bez bezpiecznego kontekstu: kodu nie da się ustawić', state.get('error')
           and not state['enabled'], state)
        state = await third.f36('f36SaveSession()')
        ok('bez bezpiecznego kontekstu: sesja tylko w pamięci', 'error' not in state
           and not state['sessionsPersistent'], state)
        state = await third.reload()
        sessions = await third.f36('f36ReadSessions()')
        ok('bez bezpiecznego kontekstu: po odświeżeniu sesji nie ma',
           sessions.get('sessions') == 0, sessions)

        for page in (first, second, third, browser):
            page.task.cancel()

    width = max(len(n) for n, _, _ in results)
    for name, passed, detail in results:
        print(f'{name:<{width}}  {"OK" if passed else "BŁĄD"}  {"" if passed else detail}')
    return all(p for _, p, _ in results)


def main():
    build = os.path.abspath(sys.argv[1])
    http_port = free_port()

    class Quiet(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *args):
            pass

    handler = functools.partial(Quiet, directory=build)
    server = http.server.ThreadingHTTPServer(('127.0.0.1', http_port), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    cdp_port = free_port()
    profile = tempfile.mkdtemp(prefix='f36-chrome-')
    chrome = subprocess.Popen([
        'google-chrome', '--headless=new', f'--remote-debugging-port={cdp_port}',
        f'--user-data-dir={profile}', '--no-first-run', '--no-default-browser-check',
        '--host-resolver-rules=MAP flutchat.test 127.0.0.1', '--window-size=800,600',
        'about:blank',
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(100):
            try:
                urllib.request.urlopen(f'http://127.0.0.1:{cdp_port}/json/version').close()
                break
            except OSError:
                time.sleep(0.1)
        passed = asyncio.run(check(f'http://127.0.0.1:{http_port}/',
                                   f'http://flutchat.test:{http_port}/', cdp_port))
    finally:
        chrome.terminate()
        chrome.wait(10)
        server.shutdown()
        shutil.rmtree(profile, ignore_errors=True)
    sys.exit(0 if passed else 1)


if __name__ == '__main__':
    main()
