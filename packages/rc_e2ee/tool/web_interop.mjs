// Sterowanie ORYGINALNYM klientem web Rocket.Chat w headless Chrome (test zgodności E2EE).
//
// Protokół: jedno polecenie JSON na linię stdin, jedna odpowiedź JSON na linię stdout
// (`{"ok": true, "value": ...}` albo `{"ok": false, "error": "..."}`). Uruchamia go test
// `live_e2e_web_test.dart`. Wymaga Node ≥ 22 i `playwright-core` (ścieżka w PLAYWRIGHT_CORE,
// domyślnie ~/.claude/skills/run-web/node_modules/playwright-core) oraz Chrome (CHROME,
// domyślnie /usr/bin/google-chrome). Niczego nie zapisuje na dysku (bez zrzutów, bez kluczy).

import { createRequire } from 'node:module';
import readline from 'node:readline';
import os from 'node:os';
import path from 'node:path';

const require = createRequire(import.meta.url);
const { chromium } = require(
  process.env.PLAYWRIGHT_CORE ?? path.join(os.homedir(), '.claude/skills/run-web/node_modules/playwright-core'),
);

const base = process.env.RC_E2E_URL;
const browser = await chromium.launch({
  executablePath: process.env.CHROME ?? '/usr/bin/google-chrome',
  headless: true,
});
const sessions = new Map();

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function waitFor(page, fn, arg, timeout = 60000) {
  await page.waitForFunction(fn, arg, { timeout, polling: 250 });
}

const commands = {
  // Nowy kontekst przeglądarki (osobne localStorage) zalogowany tokenem użytkownika.
  async open({ session, userId, token }) {
    const context = await browser.newContext({ locale: 'en-US' });
    await context.addInitScript(
      ([uid, tok]) => {
        if (!sessionStorage.getItem('f6-init')) {
          localStorage.setItem('Meteor.userId', uid);
          localStorage.setItem('Meteor.loginToken', tok);
          sessionStorage.setItem('f6-init', '1');
        }
      },
      [userId, token],
    );
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', (e) => errors.push(String(e.message).slice(0, 200)));
    // Odpowiedzi HTTP z błędem (ścieżka i kod błędu serwera), np. do rozpoznania
    // odrzuconych obietnic klienta web, których komunikat to samo „Object”.
    const httpErrors = [];
    page.on('response', async (r) => {
      if (r.status() < 400) return;
      let errorType = '';
      try { errorType = (await r.json()).errorType ?? ''; } catch (_) {}
      httpErrors.push(`${r.status()} ${new URL(r.url()).pathname} ${errorType}`);
    });
    await page.goto(`${base}/home`, { waitUntil: 'domcontentloaded' });
    await waitFor(page, () => window.__rocketChatE2E && window.__rocketChatE2E.getState() !== 'NOT_STARTED', null, 90000);
    sessions.set(session, { context, page, errors, httpErrors, userId, token });
    return page.evaluate(() => window.__rocketChatE2E.getState());
  },

  async state({ session }) {
    return sessions.get(session).page.evaluate(() => window.__rocketChatE2E.getState());
  },

  async waitState({ session, states }) {
    const { page } = sessions.get(session);
    await waitFor(page, (s) => s.includes(window.__rocketChatE2E.getState()), states);
    return page.evaluate(() => window.__rocketChatE2E.getState());
  },

  // Losowe hasło utworzone przez klienta web (jego localStorage).
  async randomPassword({ session }) {
    return sessions.get(session).page.evaluate(() => localStorage.getItem('e2e.randomPassword'));
  },

  // Interfejs: baner „Save your new E2EE password”, okno, „I saved my password”.
  async savePassword({ session }) {
    const { page } = sessions.get(session);
    await page.getByText('Save your new E2EE password').first().click({ timeout: 60000 });
    await page.getByRole('dialog').getByRole('button', { name: /I saved my password/i }).click();
    await waitFor(page, () => window.__rocketChatE2E.getState() === 'READY');
    return 'READY';
  },

  // Interfejs: baner „Enter your E2E password”, okno z hasłem, „Enable encryption”.
  async enterPassword({ session, password }) {
    const { page } = sessions.get(session);
    await page.getByText('Enter your E2E password').first().click({ timeout: 60000 });
    const dialog = page.getByRole('dialog');
    await dialog.locator('input[type="password"]').fill(password);
    await dialog.getByRole('button', { name: 'Enable encryption' }).click();
    await waitFor(page, () => ['READY', 'SAVE_PASSWORD'].includes(window.__rocketChatE2E.getState()));
    return page.evaluate(() => window.__rocketChatE2E.getState());
  },

  async roomState({ session, rid }) {
    const { page } = sessions.get(session);
    return page.evaluate(async (r) => {
      const room = await Promise.race([
        window.__rocketChatE2E.getInstanceByRoomId(r),
        new Promise((res) => setTimeout(() => res(null), 3000)),
      ]);
      return room ? room.state : null;
    }, rid);
  },

  async waitRoomReady({ session, rid }) {
    const { page } = sessions.get(session);
    for (let i = 0; i < 120; i++) {
      const state = await commands.roomState({ session, rid });
      if (state === 'READY') return state;
      await sleep(500);
    }
    throw new Error('pokój nie jest gotowy w kliencie web');
  },

  async gotoRoom({ session, name }) {
    const { page } = sessions.get(session);
    await page.goto(`${base}/group/${name}`, { waitUntil: 'domcontentloaded' });
    try {
      await page.locator('textarea[name="msg"]').waitFor({ timeout: 60000 });
    } catch (e) {
      if (process.env.F6_DEBUG_DIR) await page.screenshot({ path: `${process.env.F6_DEBUG_DIR}/goto.png` });
      const info = await page.evaluate(() => ({
        url: location.href,
        fields: [...document.querySelectorAll('textarea,[contenteditable="true"]')].map((t) => `${t.tagName}:${t.getAttribute('name')}:${t.getAttribute('aria-label')}`),
        text: document.body.innerText.slice(0, 300),
      }));
      throw new Error(`brak kompozytora: ${JSON.stringify(info)}`);
    }
    return true;
  },

  // Czy tekst jest widoczny w historii pokoju (odszyfrowany przez klienta web).
  async waitText({ session, text }) {
    const { page } = sessions.get(session);
    await waitFor(page, (t) => document.body.innerText.includes(t), text);
    return true;
  },

  // Wysyła wiadomość kompozytorem klienta web (szyfruje jego kod).
  async send({ session, text }) {
    const { page } = sessions.get(session);
    const composer = page.locator('textarea[name="msg"]');
    await composer.fill(text);
    await composer.press('Enter');
    await waitFor(page, (t) => document.body.innerText.includes(t), text);
    return true;
  },

  // Wysyła plik przez okno wysyłania klienta web.
  async upload({ session, name, contentBase64, mimeType }) {
    const { page } = sessions.get(session);
    await page.locator('input[type="file"]').first().setInputFiles({
      name,
      mimeType,
      buffer: Buffer.from(contentBase64, 'base64'),
    });
    const send = page.getByRole('button', { name: 'Send', exact: true });
    await send.last().click({ timeout: 30000 }).catch(() => {});
    await page.locator('textarea[name="msg"]').press('Enter').catch(() => {});
    await waitFor(page, (n) => document.body.innerText.includes(n), name);
    return true;
  },

  // Odszyfrowanie wiadomości z plikiem kodem klienta web (`decryptMessage`) i pobranie pliku
  // z odszyfrowaniem jak w `enc.js` (AES-CTR, length 64); zwraca nazwę, tekst i SHA-256.
  async readFile({ session, messageId }) {
    const { page, userId, token } = sessions.get(session);
    return page.evaluate(
      async ([id, uid, tok]) => {
        const headers = { 'X-User-Id': uid, 'X-Auth-Token': tok };
        const res = await fetch(`/api/v1/chat.getMessage?msgId=${id}`, { headers });
        const { message } = await res.json();
        const decrypted = await window.__rocketChatE2E.decryptMessage({ ...message, ts: new Date(message.ts) });
        const att = decrypted.attachments.find((a) => a.encryption);
        const file = await (await fetch(att.title_link, { headers })).arrayBuffer();
        const key = await crypto.subtle.importKey('jwk', att.encryption.key, { name: 'AES-CTR' }, true, ['decrypt']);
        const iv = Uint8Array.from(atob(att.encryption.iv), (c) => c.charCodeAt(0));
        const plain = await crypto.subtle.decrypt({ name: 'AES-CTR', counter: iv, length: 64 }, key, file);
        const hash = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', plain)))
          .map((b) => b.toString(16).padStart(2, '0'))
          .join('');
        return { msg: decrypted.msg, title: att.title, sha256: hash, expected: att.hashes?.sha256, e2e: decrypted.e2e };
      },
      [messageId, userId, token],
    );
  },

  async errors({ session }) {
    return sessions.get(session).errors;
  },

  async httpErrors({ session }) {
    return sessions.get(session).httpErrors;
  },

  async close({ session }) {
    const s = sessions.get(session);
    if (s) await s.context.close();
    sessions.delete(session);
    return true;
  },

  async quit() {
    await browser.close();
    process.exit(0);
  },
};

const rl = readline.createInterface({ input: process.stdin });
for await (const line of rl) {
  if (!line.trim()) continue;
  let reply;
  try {
    const { cmd, ...args } = JSON.parse(line);
    reply = { ok: true, value: await commands[cmd](args) };
  } catch (e) {
    reply = { ok: false, error: String(e?.message ?? e).split('\n')[0].slice(0, 300) };
  }
  process.stdout.write(JSON.stringify(reply) + '\n');
}
await browser.close();
