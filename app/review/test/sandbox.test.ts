// The visitor sandbox (src/sandbox.ts; showcase design section 6): real
// reads, private writes, bounded memory - and, over real HTTP with
// SHOWCASE=on, that one visitor's coding never reaches another visitor or
// the real store, while the audit trail still records it, marked sandbox.

import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { loadConfig } from '../src/config.ts';
import { loadMatters } from '../src/data.ts';
import { buildPersonas } from '../src/personas.ts';
import { SandboxFullError, SandboxPool, SandboxStore } from '../src/sandbox.ts';
import { createReviewServer } from '../src/server.ts';
import { type CodingRecord, MemoryStore } from '../src/store.ts';
import { matterAccess } from '../src/wall.ts';

const DATA = fileURLToPath(new URL('../data/matters', import.meta.url));
const matters = loadMatters(DATA);
const personas = buildPersonas(matters);

function coding(matterId: string, documentId: string, persona: string): CodingRecord {
  return { matterId, documentId, persona, sessionRef: 'ref', at: new Date().toISOString(), responsive: 'responsive', privileged: false, confidential: false, hot: false, note: '' } as CodingRecord;
}

test('a sandbox reads the real store and keeps its own writes', async () => {
  const real = new MemoryStore();
  await real.recordCoding(coding('m1', 'd1', 'real-reviewer'));
  const box = new SandboxStore(real, 1024 * 1024);
  await box.recordCoding(coding('m1', 'd2', 'visitor'));
  assert.deepEqual([...(await box.latestCodings('m1')).keys()].sort(), ['d1', 'd2'], 'real and own, together');
  assert.deepEqual([...(await real.latestCodings('m1')).keys()], ['d1'], 'the real store never sees the visitor');
  await box.recordCoding(coding('m1', 'd1', 'visitor'));
  assert.equal((await box.codingHistory('m1', 'd1')).length, 2, 'history: the real row, then the sandbox row');
  assert.equal((await real.codingHistory('m1', 'd1')).length, 1);
});

test('a full sandbox refuses further writes', async () => {
  const box = new SandboxStore(new MemoryStore(), 600);
  await box.recordCoding(coding('m1', 'd1', 'visitor'));
  await assert.rejects(async () => {
    for (let i = 0; i < 10; i++) await box.recordCoding(coding('m1', `d${i}`, 'visitor'));
  }, SandboxFullError);
});

test('the pool: one sandbox per session, hashed keys, oldest evicted, signed-out requests throw away', async () => {
  const real = new MemoryStore();
  const pool = new SandboxPool(real, { bytesPerSandbox: 1024 * 1024, totalBytes: 10 * 1024 * 1024, maxSandboxes: 2 });
  const a = pool.view('a'.repeat(64));
  assert.equal(pool.view('a'.repeat(64)), a, 'the same session gets the same sandbox');
  await a.recordCoding(coding('m1', 'd1', 'visitor-a'));
  const b = pool.view('b'.repeat(64));
  assert.equal((await b.latestCodings('m1')).size, 0, "another session doesn't see it");
  pool.view('c'.repeat(64)); // a third: the least recently used (a) goes
  assert.equal(pool.size, 2);
  assert.notEqual(pool.view('a'.repeat(64)), a, 'a evicted: a fresh sandbox');
  assert.notEqual(pool.view(undefined), pool.view(undefined), 'no session: a new throwaway sandbox each time');
  pool.drop('a'.repeat(64));
  assert.equal(pool.size, 1);
});

// ---- Over HTTP, as a visitor would use it --------------------------------

const auditLines: string[] = [];
const real = new MemoryStore();
const config = { ...loadConfig({ BUILD_ID: 'test-build', DATA_DIR: DATA, SHOWCASE: 'on' }), port: 0 };
// A one-page public edition, as the package would bring it (S-3b).
const site = { commit: undefined, pages: new Map([['index.html', { body: Buffer.from('<p>public edition</p>'), type: 'text/html; charset=utf-8', csp: "default-src 'none'" }]]) };
const server = createReviewServer({
  config,
  matters,
  store: real,
  audit: (event, fields) => auditLines.push(JSON.stringify({ audit: event, ...fields })),
  workspace: { site, register: undefined, tests: undefined },
});
let base = '';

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
  return (res.headers.get('set-cookie') ?? '').split(';')[0]!;
}

test('SHOWCASE accepts only on or off', () => {
  assert.equal(loadConfig({ SHOWCASE: 'on' }).showcase, true);
  assert.equal(loadConfig({}).showcase, false);
  assert.throws(() => loadConfig({ SHOWCASE: 'yes' }), /SHOWCASE must be on or off/);
});

test('in the showcase, a visitor codes privately: not another visitor, not the real store, audited as sandbox', async () => {
  const reviewer = personas.find((p) => p.role === 'reviewer')!;
  const matter = matters.find((m) => matterAccess(reviewer, m.id) === 'full')!;
  const doc = matter.documents[0]!;
  const first = await signIn(reviewer.id);
  const second = await signIn(reviewer.id); // the same persona, another visitor
  const coded = await fetch(`${base}/matters/${matter.id}/documents/${doc.id}/coding`, {
    method: 'POST',
    redirect: 'manual',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', Origin: base, Cookie: first },
    body: new URLSearchParams({ responsive: 'responsive', note: 'a visitor note' }),
  });
  assert.equal(coded.status, 303);
  const mine = await (await fetch(`${base}/matters/${matter.id}/documents/${doc.id}`, { headers: { Cookie: first } })).text();
  const theirs = await (await fetch(`${base}/matters/${matter.id}/documents/${doc.id}`, { headers: { Cookie: second } })).text();
  assert.ok(mine.includes('a visitor note'), 'the visitor sees their own coding, note included');
  assert.equal((await real.codingHistory(matter.id, doc.id)).length, 0, 'nothing reached the real store');
  assert.ok(!theirs.includes('a visitor note') && theirs.includes('No coding yet'), 'another visitor never sees it');
  const line = auditLines.map((l) => JSON.parse(l)).find((a) => a.audit === 'document.coded');
  assert.ok(line, 'the coding is audited');
  assert.match(line.detail, /^sandbox; /, 'marked as a sandbox write');
  assert.ok(!JSON.stringify(auditLines).includes('a visitor note'), 'never the note text');
});

test('the showcase is marked on every page, kept out of search engines', async () => {
  const res = await fetch(`${base}/`);
  assert.equal(res.headers.get('x-robots-tag'), 'noindex, nofollow');
  const html = await res.text();
  assert.match(html, /Public showcase: this is the real platform\. Your coding and productions stay in your own sandbox/);
  const robots = await fetch(`${base}/robots.txt`);
  assert.equal(await robots.text(), 'User-agent: LinkedInBot\nAllow: /\n\nUser-agent: *\nDisallow: /\n', 'only LinkedIn, for link previews');
  // The preview card of a shared link (Open Graph).
  assert.match(html, /<meta property="og:title" content="[^"]+ - DW Review">/);
  assert.match(html, /<meta property="og:description" content="A fictional eDiscovery provider on a real Azure platform/);
});

test('the front door: the tour above the personas, and the public edition at /site/ to anyone', async () => {
  const home = await (await fetch(`${base}/`)).text();
  assert.match(home, /a cloud platform you can inspect/);
  for (const href of ['/site/docs/ARCHITECTURE.html', '/site/index.html', '/site/docs/OPERATIONS.html']) assert.ok(home.includes(`href="${href}"`), href);
  assert.ok(home.indexOf('a cloud platform you can inspect') < home.indexOf('name="persona"'), 'the tour comes first');
  const page = await fetch(`${base}/site/index.html`);
  assert.equal(page.status, 200, 'no sign-in needed');
  assert.equal(page.headers.get('content-security-policy'), "default-src 'none'", "the page's own policy");
  assert.equal(await page.text(), '<p>public edition</p>');
  assert.equal((await fetch(`${base}/site/docs/%2e%2e/%2e%2e/src/server.ts`)).status, 404, 'an encoded path is not a page');
  assert.equal((await fetch(`${base}/site/nothing.html`)).status, 404);
});
