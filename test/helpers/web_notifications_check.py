#!/usr/bin/env python3
"""Sprawdzenie powiadomień w przeglądarce: headless Chrome sterowany przez CDP.

    flutter build web -t integration_test/web_notifications_app.dart -o /tmp/f5-web/build
    python3 test/helpers/web_notifications_check.py /tmp/f5-web/build

Podstawia własny `window.Notification` (nakładka na prawdziwy, liczy prośby o zgodę,
zapisuje utworzone i zamknięte powiadomienia), serwuje build na wolnym porcie
i sprawdza: brak prośby o zgodę bez gestu, prośbę po kliknięciu, zastąpienie po `tag`,
licznik w tytule karty, kliknięcie powiadomienia (otwarcie celu) i usunięcie.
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

WRAPPER = r"""
(() => {
  const Real = window.Notification;
  const log = window.__f5 = {created: [], requests: 0, closed: 0, items: []};
  class F5Notification extends Real {
    constructor(title, options) {
      super(title, options);
      log.created.push({title, body: options && options.body, tag: options && options.tag});
      log.items.push(this);
    }
    close() { log.closed++; super.close(); }
  }
  Object.defineProperty(F5Notification, 'permission', {get: () => Real.permission});
  F5Notification.requestPermission = (...args) => {
    log.requests++;
    return Real.requestPermission(...args);
  };
  window.Notification = F5Notification;
})();
"""


def free_port():
    with socket.socket() as s:
        s.bind(('127.0.0.1', 0))
        return s.getsockname()[1]


class Cdp:
    def __init__(self, ws):
        self.ws = ws
        self.next_id = 0
        self.console = []
        self.pending = {}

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
        msg = await asyncio.wait_for(fut, 20)
        if 'error' in msg:
            raise RuntimeError(f'{method}: {msg["error"]}')
        return msg.get('result', {})

    async def eval(self, expr):
        r = await self.call('Runtime.evaluate', expression=expr, returnByValue=True,
                            awaitPromise=True)
        return r['result'].get('value')

    async def wait_console(self, prefix, timeout=20):
        for _ in range(timeout * 10):
            for line in self.console:
                if line.startswith(prefix):
                    return line
            await asyncio.sleep(0.1)
        raise TimeoutError(f'brak "{prefix}" w konsoli: {self.console}')

    async def click(self, x=400, y=300):
        for kind in ('mousePressed', 'mouseReleased'):
            await self.call('Input.dispatchMouseEvent', type=kind, x=x, y=y,
                            button='left', clickCount=1)


async def check(origin, cdp_port):
    with urllib.request.urlopen(f'http://127.0.0.1:{cdp_port}/json/version') as r:
        browser_ws = json.load(r)['webSocketDebuggerUrl']
    with urllib.request.urlopen(f'http://127.0.0.1:{cdp_port}/json/list') as r:
        page_ws = next(t for t in json.load(r) if t['type'] == 'page')['webSocketDebuggerUrl']
    results = []

    def ok(name, cond, detail=''):
        results.append((name, bool(cond), detail))

    async with websockets.connect(browser_ws, max_size=None) as bws, \
            websockets.connect(page_ws, max_size=None) as pws:
        browser = Cdp(bws)
        page = Cdp(pws)
        tasks = [asyncio.create_task(browser.reader()), asyncio.create_task(page.reader())]
        await page.call('Runtime.enable')
        await page.call('Page.enable')
        await page.call('Page.addScriptToEvaluateOnNewDocument', source=WRAPPER)
        await page.call('Page.navigate', url=origin + '/')
        start = await page.wait_console('F5 bez gestu', timeout=60)
        ok('bez gestu: brak prośby o zgodę', await page.eval('window.__f5.requests') == 0,
           start)
        ok('start: zgoda nieustalona', 'permission=notDetermined' in start, start)

        # Użytkownik zezwala w oknie przeglądarki (zgoda nadana przez CDP przed kliknięciem).
        await browser.call('Browser.grantPermissions', origin=origin,
                           permissions=['notifications'])
        await asyncio.sleep(0.5)
        await page.click()
        gest = await page.wait_console('F5 gest')
        await page.wait_console('F5 shown')
        for _ in range(50):
            if sum(1 for l in page.console if l.startswith('F5 shown')) >= 2:
                break
            await asyncio.sleep(0.1)
        ok('gest: prośba o zgodę', await page.eval('window.__f5.requests') == 1, gest)
        ok('gest: zgoda', 'permission=granted' in gest, gest)
        created = await page.eval('window.__f5.created')
        ok('dwa powiadomienia, ten sam tag (zastąpienie)',
           len(created) == 2 and created[0]['tag'] == created[1]['tag'] and created[0]['tag'],
           json.dumps(created, ensure_ascii=False))
        ok('treść i tytuł', created and created[-1]['body'] == 'bob: druga'
           and created[-1]['title'] == '#pokoj1', json.dumps(created, ensure_ascii=False))
        title = await page.eval('document.title')
        ok('licznik w tytule karty', title == '(3) flutchat', title)

        await page.eval('window.__f5.items[1].onclick && window.__f5.items[1].onclick(new Event("click"))')
        opened = await page.wait_console('F5 open')
        ok('kliknięcie otwiera pokój i wątek', opened == 'F5 open rid=pokoj1 t=w1', opened)
        ok('kliknięcie aktywuje okno', any(l == 'F5 activate' for l in page.console))

        await page.click()
        await page.wait_console('F5 cancelled')
        closed = await page.eval('window.__f5.closed')
        ok('usunięcie zamyka powiadomienie', closed >= 1, f'closed={closed}')
        for t in tasks:
            t.cancel()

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
    profile = tempfile.mkdtemp(prefix='f5-chrome-')
    chrome = subprocess.Popen([
        'google-chrome', '--headless=new', f'--remote-debugging-port={cdp_port}',
        f'--user-data-dir={profile}', '--no-first-run', '--no-default-browser-check',
        '--window-size=800,600', 'about:blank',
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(100):
            try:
                urllib.request.urlopen(f'http://127.0.0.1:{cdp_port}/json/version').close()
                break
            except OSError:
                time.sleep(0.1)
        passed = asyncio.run(check(f'http://127.0.0.1:{http_port}', cdp_port))
    finally:
        chrome.terminate()
        chrome.wait(10)
        server.shutdown()
        shutil.rmtree(profile, ignore_errors=True)
    sys.exit(0 if passed else 1)


if __name__ == '__main__':
    main()
