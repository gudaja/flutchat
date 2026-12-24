#!/usr/bin/env python3
"""Powiadomienia i licznik prawdziwej aplikacji w headless Chrome (f36: NOT-02, SYS-02, SYS-03).

    flutter build web --release -o /tmp/f36-web
    python3 test/helpers/rc_fixture.py setup STAN http://127.0.0.1:3000=.env
    python3 test/helpers/web_app_notifications_check.py /tmp/f36-web STAN [ZRZUTY]

Loguje konto `app1` z pliku STAN (hasło nie trafia na wyjście), chowa kartę (stan
`hidden` i `blur`), wysyła wzmiankę z konta nadawcy i sprawdza: licznik w tytule karty,
powiadomienie systemowe (nakładka na `window.Notification`), jego kliknięcie (karta
na wierzchu, otwarty pokój) i brak pola odpowiedzi. Zrzuty (opcjonalnie) do katalogu ZRZUTY.
Kod wyjścia 0, gdy wszystko się zgadza. Wymaga pakietu `websockets` i google-chrome.
"""

import asyncio
import base64
import functools
import http.server
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request

import websockets

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from web_app_lock_check import Page, free_port  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))

WRAPPER = r"""
(() => {
  const Real = window.Notification;
  const log = window.__f36 = {created: [], items: [], focused: 0};
  class Wrapped extends Real {
    constructor(title, options) {
      super(title, options);
      log.created.push({title, body: options && options.body, tag: options && options.tag,
                        lang: options && options.lang,
                        actions: options && options.actions ? options.actions.length : 0});
      log.items.push(this);
    }
  }
  Object.defineProperty(Wrapped, 'permission', {get: () => Real.permission});
  Wrapped.requestPermission = (...a) => Real.requestPermission(...a);
  window.Notification = Wrapped;
  const focus = window.focus.bind(window);
  window.focus = () => { log.focused++; focus(); };
})();
"""

HIDE = r"""
(() => {
  window.__hidden = true;
  Object.defineProperty(document, 'visibilityState', {configurable: true,
    get: () => window.__hidden ? 'hidden' : 'visible'});
  Object.defineProperty(document, 'hidden', {configurable: true,
    get: () => window.__hidden});
  document.hasFocus = () => !window.__hidden;
  window.dispatchEvent(new Event('blur'));
  document.dispatchEvent(new Event('visibilitychange'));
  return document.visibilityState;
})()
"""

SHOW = r"""
(() => {
  window.__hidden = false;
  document.dispatchEvent(new Event('visibilitychange'));
  window.dispatchEvent(new Event('focus'));
  return document.visibilityState;
})()
"""


async def value(page, expr):
    r = await page.call('Runtime.evaluate', expression=expr, returnByValue=True,
                        awaitPromise=True)
    return r['result'].get('value')


async def key(page, name, code, vk):
    for kind in ('keyDown', 'keyUp'):
        await page.call('Input.dispatchKeyEvent', type=kind, key=name, code=code,
                        windowsVirtualKeyCode=vk, nativeVirtualKeyCode=vk)


async def shot(page, shots, name):
    if not shots:
        return
    data = (await page.call('Page.captureScreenshot', format='png'))['data']
    with open(os.path.join(shots, f'{name}.png'), 'wb') as f:
        f.write(base64.b64decode(data))


async def until(page, expr, timeout=30):
    for _ in range(timeout * 4):
        if await value(page, expr):
            return True
        await asyncio.sleep(0.25)
    return False


async def check(origin, cdp_port, state, shots):
    url, user, password = subprocess.run(
        [sys.executable, os.path.join(HERE, 'rc_fixture.py'), 'creds', state, '0', 'app1'],
        check=True, capture_output=True, text=True).stdout.split('\n')[:3]
    with urllib.request.urlopen(f'http://127.0.0.1:{cdp_port}/json/version') as r:
        browser_ws = json.load(r)['webSocketDebuggerUrl']
    results = []

    def ok(name, cond, detail=''):
        results.append((name, bool(cond), json.dumps(detail, ensure_ascii=False)))

    async with websockets.connect(browser_ws, max_size=None) as bws:
        browser = Page(bws)
        await browser.call('Browser.grantPermissions', origin=origin,
                           permissions=['notifications'])
        target = (await browser.call('Target.createTarget', url='about:blank'))['targetId']
        pws = await websockets.connect(
            f'ws://127.0.0.1:{cdp_port}/devtools/page/{target}', max_size=None)
        page = Page(pws)
        await page.call('Runtime.enable')
        await page.call('Page.enable')
        await page.call('Emulation.setDeviceMetricsOverride', width=1200, height=800,
                        deviceScaleFactor=1, mobile=False)
        await page.call('Page.addScriptToEvaluateOnNewDocument', source=WRAPPER)
        await page.call('Page.navigate', url=origin + '/')
        await asyncio.sleep(8)
        await page.call('Input.insertText', text=url)
        await key(page, 'Enter', 'Enter', 13)
        await asyncio.sleep(4)
        await page.call('Input.insertText', text=user)
        await key(page, 'Tab', 'Tab', 9)
        await page.call('Input.insertText', text=password)
        await key(page, 'Enter', 'Enter', 13)
        logged = await until(page, "location.pathname !== '/' && "
                             "!location.pathname.includes('logowanie')", 30)
        await asyncio.sleep(4)
        await shot(page, shots, 'web-1-po-logowaniu')
        title = await value(page, 'document.title')
        ok('logowanie, tytuł karty bez licznika', logged and title == 'flutchat',
           [title, await value(page, 'location.pathname')])

        hidden = await value(page, HIDE)
        await asyncio.sleep(1)
        subprocess.run([sys.executable, os.path.join(HERE, 'rc_fixture.py'), 'burst', state,
                        '1', '0.2'], check=True, capture_output=True)
        shown = await until(page, 'window.__f36.created.length > 0', 20)
        created = await value(page, 'window.__f36.created')
        ok('karta schowana: powiadomienie systemowe', hidden == 'hidden' and shown
           and created and 'wzmianka' in (created[-1]['body'] or ''), created)
        ok('powiadomienie bez pola odpowiedzi', created and created[-1]['actions'] == 0,
           created)
        counted = await until(page, "/^\\(\\d+\\) /.test(document.title)", 10)
        ok('licznik w tytule karty', counted, await value(page, 'document.title'))

        await value(page, 'window.__f36.items.at(-1).onclick(new Event("click"))')
        await value(page, SHOW)
        opened = await until(page, "location.pathname.startsWith('/pokoj/')", 15)
        await asyncio.sleep(3)
        await shot(page, shots, 'web-2-po-kliknieciu')
        ok('kliknięcie: karta na wierzchu i otwarty pokój',
           opened and await value(page, 'window.__f36.focused') >= 1,
           [await value(page, 'location.pathname'), await value(page, 'window.__f36.focused')])
        cleared = await until(page, "document.title === 'flutchat'", 15)
        ok('po otwarciu pokoju licznik w tytule znika', cleared,
           await value(page, 'document.title'))
        page.task.cancel()
        browser.task.cancel()
        await pws.close()

    width = max(len(n) for n, _, _ in results)
    for name, passed, detail in results:
        print(f'{name:<{width}}  {"OK" if passed else "BŁĄD"}  {"" if passed else detail}')
    return all(p for _, p, _ in results)


def main():
    build = os.path.abspath(sys.argv[1])
    state = os.path.abspath(sys.argv[2])
    shots = os.path.abspath(sys.argv[3]) if len(sys.argv) > 3 else None
    http_port = free_port()

    class Spa(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def send_head(self):
            path = self.translate_path(self.path)
            if not os.path.exists(path):
                self.path = '/index.html'
            return super().send_head()

    handler = functools.partial(Spa, directory=build)
    server = http.server.ThreadingHTTPServer(('127.0.0.1', http_port), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    cdp_port = free_port()
    profile = tempfile.mkdtemp(prefix='f36-chrome-')
    chrome = subprocess.Popen([
        'google-chrome', '--headless=new', f'--remote-debugging-port={cdp_port}',
        f'--user-data-dir={profile}', '--no-first-run', '--no-default-browser-check',
        '--window-size=1200,800', 'about:blank',
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(100):
            try:
                urllib.request.urlopen(f'http://127.0.0.1:{cdp_port}/json/version').close()
                break
            except OSError:
                time.sleep(0.1)
        passed = asyncio.run(check(f'http://127.0.0.1:{http_port}', cdp_port, state, shots))
    finally:
        chrome.terminate()
        chrome.wait(10)
        server.shutdown()
        shutil.rmtree(profile, ignore_errors=True)
    sys.exit(0 if passed else 1)


if __name__ == '__main__':
    main()
