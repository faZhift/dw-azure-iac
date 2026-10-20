// The app through real HTTP requests: sign-in, the wall on every route,
// the security headers, and what the audit log may and may not contain.

import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { loadConfig } from '../src/config.ts';
import { loadMatters } from '../src/data.ts';
import { buildPersonas } from '../src/personas.ts';
import { createReviewServer } from '../src/server.ts';
import { canViewDocument } from '../src/wall.ts';

const DATA = fileURLToPath(new URL('../data/matters', import.meta.url));
const matters = loadMatters(DATA);
const personas = buildPersonas(matters);
const auditLines: string[] = [];
const config = { ...loadConfig({ BUILD_ID: 'test-build', DATA_DIR: DATA }), port: 0 };
const server = createReviewServer({
  config,
  matters,
  audit: (event, fields) => auditLines.push(JSON.stringify({ audit: event, ...fields })),
});
let base = '';
const sessionIds: string[] = [];

before(async () => {
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});
after(() => server.close());

async function signIn(personaId: string): Promise<string> {
  const res = await fetch(`${base}/session`, {
    method: 'POST',
    redirect: 'manual',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', Origin: base },
    body: new URLSearchParams({ persona: personaId }),
  });
  assert.equal(res.status, 303);
  const cookie = (res.headers.get('set-cookie') ?? '').split(';')[0]!;
  assert.match(cookie, /^dw_session=[0-9a-f]{64}$/);
  sessionIds.push(cookie.split('=')[1]!);
  return cookie;
}

test('health answers with the build ID', async () => {
  const res = await fetch(`${base}/health`);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('x-build-id'), 'test-build');
  assert.deepEqual(await res.json(), { status: 'ok', build: 'test-build', matters: matters.length });
});

test('every page carries the security headers', async () => {
  const res = await fetch(`${base}/`);
  assert.match(res.headers.get('content-security-policy') ?? '', /default-src 'none'/);
  assert.equal(res.headers.get('x-frame-options'), 'DENY');
  assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(res.headers.get('cache-control'), 'no-store');
});

test('the first page offers every persona, under the synthetic-data banner', async () => {
  const html = await (await fetch(`${base}/`)).text();
  assert.match(html, /Synthetic data, simulated accounts/);
  for (const p of personas) assert.ok(html.includes(`value="${p.id}"`), `missing persona ${p.id}`);
});

async function postSignIn(headers: Record<string, string>): Promise<number> {
  const res = await fetch(`${base}/session`, {
    method: 'POST',
    redirect: 'manual',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', ...headers },
    body: 'persona=auditor',
  });
  await res.arrayBuffer();
  return res.status;
}

test('a sign-in from another site is refused (cross-site request forgery)', async () => {
  assert.equal(await postSignIn({}), 403, 'no origin at all');
  assert.equal(await postSignIn({ Origin: 'https://attacker.example' }), 403);
  assert.equal(await postSignIn({ Origin: 'null' }), 403, 'an opaque origin');
  assert.equal(await postSignIn({ 'Sec-Fetch-Site': 'cross-site', Origin: base }), 403, 'the browser says cross-site');
});

test("a sign-in from the app's own page is accepted, as a browser sends it", async () => {
  // What a current browser sends for its own form: Sec-Fetch-Site, and an
  // Origin that may be "null" depending on the referrer policy.
  assert.equal(await postSignIn({ 'Sec-Fetch-Site': 'same-origin', Origin: 'null' }), 303);
  assert.equal(await postSignIn({ 'Sec-Fetch-Site': 'same-origin', Origin: base }), 303);
  assert.equal(await postSignIn({ Origin: base }), 303, 'an older browser: Origin only');
});

test('the referrer policy keeps form posts able to prove their origin', async () => {
  const res = await fetch(`${base}/`);
  assert.equal(res.headers.get('referrer-policy'), 'same-origin');
});

test('the wall over HTTP: every persona against every document of every matter', async () => {
  for (const p of personas) {
    const cookie = await signIn(p.id);
    // What this persona gets for things that don't exist at all...
    const missing = new Set<string>();
    for (const url of [`/matters/dw-2099-0000`, `/matters/${matters[0]!.id}/documents/DW0000-999999`]) {
      const res = await fetch(`${base}${url}`, { headers: { Cookie: cookie } });
      if (url.includes('documents') && p.matterIds.includes(matters[0]!.id)) {
        assert.equal(res.status, 404);
      }
      missing.add(await res.text());
    }
    for (const m of matters) {
      for (const d of m.documents) {
        const res = await fetch(`${base}/matters/${m.id}/documents/${d.id}`, { headers: { Cookie: cookie }, redirect: 'manual' });
        const allowed = canViewDocument(p, d);
        assert.equal(res.status, allowed ? 200 : 404, `${p.id} -> ${m.id}/${d.id}`);
        const body = await res.text();
        // ...is exactly what it gets for a document it may not see: a 404
        // never confirms that a matter or document exists.
        if (!allowed) assert.ok(missing.has(body), `${p.id}: the refusal of ${m.id}/${d.id} differs from "not found"`);
      }
    }
  }
});

test('a reviewer sees only their own matter in the list', async () => {
  const cookie = await signIn(`reviewer-${matters[0]!.id}`);
  const html = await (await fetch(`${base}/`, { headers: { Cookie: cookie } })).text();
  assert.ok(html.includes(matters[0]!.id));
  for (const m of matters.slice(1)) assert.ok(!html.includes(m.id), `list leaks ${m.id}`);
});

test('card numbers are masked: only the last four digits show', async () => {
  const cardholder = matters.find((m) => m.dataClasses.includes('cardholder'));
  assert.ok(cardholder, 'a cardholder matter exists');
  const cookie = await signIn(`reviewer-${cardholder.id}`);
  let masked = 0;
  for (const d of cardholder.documents) {
    const html = await (await fetch(`${base}/matters/${cardholder.id}/documents/${d.id}`, { headers: { Cookie: cookie } })).text();
    for (const pan of d.text.match(/\b(?:4\d{15}|5[1-5]\d{14}|3[47]\d{13})\b/g) ?? []) {
      assert.ok(!html.includes(pan), `full card number shown in ${d.id}`);
      masked++;
    }
  }
  assert.ok(masked > 0, 'the cardholder matter holds test card numbers to mask');
});

test('the audit log names personas and matters, never a session ID', async () => {
  assert.ok(auditLines.some((l) => l.includes('"wall.denied"')));
  assert.ok(auditLines.some((l) => l.includes('"document.viewed"')));
  for (const id of sessionIds) {
    assert.ok(!auditLines.some((l) => l.includes(id)), 'a session ID reached the audit log');
  }
});
