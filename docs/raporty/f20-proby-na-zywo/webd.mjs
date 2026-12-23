// Trwały sterownik oryginalnego klienta web: HTTP na 127.0.0.1:PORT, POST {cmd, ...} -> JSON.
// webd.mjs PORT. Sesje = osobne konteksty przeglądarki. Tokeny tylko z plików, nie wypisywane.
import { createRequire } from 'node:module';
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_CORE ?? 'playwright-core');
const port = Number(process.argv[2]);
const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome', headless: true });
const S = new Map();
const cmds = {
  async open({ s, tokfile, base, locale = 'en-US', w = 1280, h = 800 }) {
    const [uid, tok] = fs.readFileSync(tokfile, 'utf8').trim().split(/\s+/);
    const context = await browser.newContext({ locale, viewport: { width: Number(w), height: Number(h) } });
    await context.addInitScript(([u, t]) => {
      if (!sessionStorage.getItem('f20-init')) {
        localStorage.setItem('Meteor.userId', u);
        localStorage.setItem('Meteor.loginToken', t);
        sessionStorage.setItem('f20-init', '1');
      }
    }, [uid, tok]);
    const page = await context.newPage();
    const log = [];
    page.on('pageerror', (e) => log.push('ERR ' + String(e.message).slice(0, 200)));
    page.on('console', (m) => { if (m.type() === 'error') log.push('CON ' + m.text().slice(0, 200)); });
    page.on('request', (r) => { if (r.method() !== 'GET' && /\/api\//.test(r.url())) log.push(`REQ ${r.method()} ${new URL(r.url()).pathname} ${(r.postData() || '').slice(0, 3000)}`); });
    page.on('websocket', (ws) => ws.on('framesent', (f) => { const p = String(f.payload); if (/method/.test(p)) log.push('WS> ' + p.slice(0, 3000)); }));
    S.set(s, { context, page, log, base });
    await page.goto(`${base}/home`, { waitUntil: 'domcontentloaded' });
    return true;
  },
  async goto({ s, url }) { const x = S.get(s); await x.page.goto(url.startsWith('http') ? url : x.base + url, { waitUntil: 'domcontentloaded' }); return true; },
  async eval({ s, js }) { return S.get(s).page.evaluate(js); },
  async shot({ s, file, full }) { await S.get(s).page.screenshot({ path: file, fullPage: !!full }); return file; },
  async text({ s, n = 4000 }) { return S.get(s).page.evaluate((k) => document.body.innerText.slice(-k), Number(n)); },
  async clickText({ s, text, exact = 'true', nth = -1, timeout = 15000 }) {
    const loc = S.get(s).page.getByText(text, { exact: exact === 'true' || exact === true });
    await loc.first().waitFor({ timeout: Number(timeout) });
    const n = await loc.count();
    await loc.nth(nth < 0 ? n + nth : nth).click({ timeout: Number(timeout) });
    return n;
  },
  async clickRole({ s, role, name, nth = 0, timeout = 15000 }) { await S.get(s).page.getByRole(role, { name, exact: false }).nth(nth).click({ timeout: Number(timeout) }); return true; },
  async click({ s, sel, nth = 0, timeout = 15000, button = 'left' }) { await S.get(s).page.locator(sel).nth(nth).click({ timeout: Number(timeout), button }); return true; },
  async hover({ s, sel, nth = 0 }) { await S.get(s).page.locator(sel).nth(nth).hover(); return true; },
  async fill({ s, sel, value, nth = 0 }) { await S.get(s).page.locator(sel).nth(nth).fill(value); return true; },
  async fillSecret({ s, sel, file, nth = 0 }) { await S.get(s).page.locator(sel).nth(nth).fill(fs.readFileSync(file, 'utf8').trim()); return true; },
  async press({ s, key, sel }) { const p = S.get(s).page; if (sel) await p.locator(sel).press(key); else await p.keyboard.press(key); return true; },
  async type({ s, text }) { await S.get(s).page.keyboard.type(text); return true; },
  async typeSecret({ s, file }) { await S.get(s).page.keyboard.type(fs.readFileSync(file, 'utf8').trim(), { delay: 20 }); return true; },
  // prawy przycisk w (x, y); wynik: czy zdarzenie contextmenu dotarło i czy strona je zablokowała
  async ctx({ s, x, y }) {
    const p = S.get(s).page;
    await p.evaluate(() => {
      window.__ctx = 'brak';
      if (!window.__ctxHook) {
        window.__ctxHook = true;
        window.addEventListener('contextmenu', (e) => { setTimeout(() => { window.__ctx = e.defaultPrevented ? 'zablokowane' : 'menu przeglądarki'; }, 0); }, true);
      }
    });
    await p.mouse.click(Number(x), Number(y), { button: 'right' });
    await p.waitForTimeout(300);
    return p.evaluate(() => window.__ctx);
  },
  async newPage({ s, url, locale = 'pl-PL', w = 1400, h = 900 }) {
    const context = await browser.newContext({ locale, viewport: { width: Number(w), height: Number(h) } });
    const page = await context.newPage();
    const log = [];
    page.on('pageerror', (e) => log.push('ERR ' + String(e.message).slice(0, 200)));
    S.set(s, { context, page, log, base: url });
    await page.goto(url, { waitUntil: 'domcontentloaded' });
    return true;
  },
  async mouse({ s, x, y, button = 'left' }) { await S.get(s).page.mouse.click(Number(x), Number(y), { button }); return true; },
  async waitText({ s, text, timeout = 60000 }) { await S.get(s).page.waitForFunction((t) => document.body.innerText.includes(t), text, { timeout: Number(timeout), polling: 250 }); return true; },
  async send({ s, text }) {
    const c = S.get(s).page.locator('textarea[name="msg"]');
    await c.fill(text); await c.press('Enter'); return true;
  },
  async log({ s, clear }) { const x = S.get(s); const l = x.log.slice(); if (clear) x.log.length = 0; return l; },
  async close({ s }) { const x = S.get(s); if (x) await x.context.close(); S.delete(s); return true; },
  async quit() { setTimeout(async () => { await browser.close(); process.exit(0); }, 50); return true; },
};
http.createServer(async (req, res) => {
  let b = ''; for await (const c of req) b += c;
  let out;
  try { const { cmd, ...a } = JSON.parse(b); out = { ok: true, v: await cmds[cmd](a) }; }
  catch (e) { out = { ok: false, e: String(e?.message ?? e).slice(0, 600) }; }
  res.end(JSON.stringify(out));
}).listen(port, '127.0.0.1');
console.log('webd gotowy', port);
