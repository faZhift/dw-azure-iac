// A production end to end over real HTTP (design section 5.4): review ->
// build -> the client's approval -> a link -> the access code -> downloads
// -> revocation. With who may and may not do each step (SOD-06), and what
// the audit log may and may not contain.

import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { loadConfig } from '../src/config.ts';
import { loadMatters } from '../src/data.ts';
import { clientAddress } from '../src/production-routes.ts';
import { createReviewServer } from '../src/server.ts';
import { MemoryStore } from '../src/store.ts';
import { sha256 } from '../src/productions.ts';

const DATA = fileURLToPath(new URL('../data/matters', import.meta.url));
const matters = loadMatters(DATA);
const matter = matters.find((m) => m.id === 'dw-2026-0003')!; // a "cardholder" matter
const ATTORNEY = 'client-attorney-corvane-retail-group';
const OTHER_ATTORNEY = 'client-attorney-mercyvale-health-system';
const auditLines: string[] = [];
const store = new MemoryStore();
const config = { ...loadConfig({ BUILD_ID: 'test-build', DATA_DIR: DATA }), port: 0 };
const server = createReviewServer({ config, matters, store, audit: (event, fields) => auditLines.push(JSON.stringify({ audit: event, ...fields })) });
const drill = createReviewServer({ config: { ...config, drMode: 'drill' }, matters, store: new MemoryStore(), audit: () => {} });
const failover = createReviewServer({ config: { ...config, drMode: 'failover' }, matters, store: new MemoryStore(), audit: () => {} });
let base = '';
let drillBase = '';
let failoverBase = '';
const secrets: string[] = [];

before(async () => {
  await new Promise<void>((r) => server.listen(0, '127.0.0.1', r));
  await new Promise<void>((r) => drill.listen(0, '127.0.0.1', r));
  await new Promise<void>((r) => failover.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  drillBase = `http://127.0.0.1:${(drill.address() as AddressInfo).port}`;
  failoverBase = `http://127.0.0.1:${(failover.address() as AddressInfo).port}`;
});
after(() => {
  server.close();
  drill.close();
  failover.close();
});

async function post(path: string, form: Record<string, string>, cookie = '', origin = base) {
  const res = await fetch(`${base}${path}`, {
    method: 'POST',
    redirect: 'manual',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', Origin: origin, Cookie: cookie },
    body: new URLSearchParams(form),
  });
  return { status: res.status, location: res.headers.get('location') ?? '', setCookie: res.headers.get('set-cookie') ?? '', text: await res.text() };
}

async function get(path: string, cookie = '') {
  const res = await fetch(`${base}${path}`, { headers: { Cookie: cookie }, redirect: 'manual' });
  return { status: res.status, headers: res.headers, text: await res.text() };
}

async function signIn(persona: string): Promise<string> {
  const r = await post('/session', { persona });
  assert.equal(r.status, 303);
  const cookie = r.setCookie.split(';')[0]!;
  secrets.push(cookie.split('=')[1]!);
  return cookie;
}

let pid = '';
let linkId = '';
let code = '';
let receiveCookie = '';

test('review first: the attorney codes three documents (produce, produce confidential, withhold)', async () => {
  const attorney = await signIn(ATTORNEY);
  const [a, b, c] = matter.documents;
  const card = matter.documents.find((d) => d.id === 'DW0003-000002')!;
  for (const [doc, form] of [
    [card, { responsive: 'responsive' }],
    [a!.id === card.id ? b! : a!, { responsive: 'responsive', confidential: '1' }],
    [c!.id === card.id ? b! : c!, { responsive: 'responsive', privileged: '1', note: 'Counsel advice on breach notice' }],
  ] as const) {
    const r = await post(`/matters/${matter.id}/documents/${doc.id}/coding`, form, attorney);
    assert.equal(r.status, 303);
  }
});

test('only the case manager and the client attorney see productions; a reviewer gets 404', async () => {
  assert.equal((await get(`/matters/${matter.id}/productions`, await signIn(`reviewer-${matter.id}`))).status, 404);
  assert.equal((await get(`/matters/${matter.id}/productions`, await signIn(OTHER_ATTORNEY))).status, 404);
  assert.equal((await get(`/matters/${matter.id}/productions`, await signIn('auditor'))).status, 404);
  const page = await get(`/matters/${matter.id}/productions`, await signIn('case-manager'));
  assert.equal(page.status, 200);
  assert.match(page.text, /would hold <strong>2<\/strong> document/);
  assert.match(page.text, /<strong>1<\/strong> withheld/);
});

test('the client attorney cannot build; the case manager builds', async () => {
  assert.equal((await post(`/matters/${matter.id}/productions`, {}, await signIn(ATTORNEY))).status, 404);
  const r = await post(`/matters/${matter.id}/productions`, {}, await signIn('case-manager'));
  assert.equal(r.status, 303);
  assert.match(r.location, /^\/productions\/dw-2026-0003-P001$/);
  pid = 'dw-2026-0003-P001';
  const p = (await store.production(pid))!;
  assert.equal(p.documents, 2);
  assert.equal(p.withheld, 1);
  const stamped = (await store.readProductionFile(matter.id, pid, 'DW000001.txt')).toString('utf8');
  assert.doesNotMatch(stamped, /\b\d{13,19}\b/, 'no full card number leaves in a production');
});

test('no link before the client approves, and the case manager cannot approve (SOD-06)', async () => {
  const manager = await signIn('case-manager');
  assert.equal((await post(`/productions/${pid}/links`, { days: '7' }, manager)).status, 409);
  assert.equal((await post(`/productions/${pid}/approval`, {}, manager)).status, 404);
  assert.equal((await get(`/productions/${pid}`, await signIn(OTHER_ATTORNEY))).status, 404, "another client's attorney");
  const r = await post(`/productions/${pid}/approval`, {}, await signIn(ATTORNEY));
  assert.equal(r.status, 303);
  assert.equal((await store.approvals(pid)).length, 1);
});

test('a link lasts 1 to 14 days; its access code is shown once and never logged', async () => {
  const manager = await signIn('case-manager');
  assert.equal((await post(`/productions/${pid}/links`, { days: '15' }, manager)).status, 400);
  assert.equal((await post(`/productions/${pid}/links`, { days: '0' }, manager)).status, 400);
  const r = await post(`/productions/${pid}/links`, { days: '7' }, manager);
  assert.equal(r.status, 200);
  linkId = r.text.match(/\/receive\/([0-9a-f]{16})/)![1]!;
  code = r.text.match(/Access code<\/dt><dd><code>([A-Za-z0-9_-]{43})<\/code>/)![1]!;
  secrets.push(code);
  const link = (await store.link(linkId))!;
  assert.equal(link.codeSha256, sha256(code), 'only the hash is stored');
  const days = (Date.parse(link.expiresAt) - Date.now()) / 86_400_000;
  assert.ok(days > 6.99 && days <= 7, `expires in 7 days (${days})`);
  assert.ok(!(await get(`/productions/${pid}`, manager)).text.includes(code), 'never shown again');
});

test('the link asks for the code; a wrong code or another site is refused', async () => {
  const form = await get(`/receive/${linkId}`);
  assert.equal(form.status, 200);
  assert.match(form.text, /name="code"/);
  assert.equal((await post(`/receive/${linkId}`, { code: 'not-the-code' })).status, 403);
  assert.equal((await post(`/receive/${linkId}`, { code }, '', 'https://elsewhere.example')).status, 403);
  // A persona's own session cookie opens nothing here.
  const manager = await signIn('case-manager');
  assert.match((await get(`/receive/${linkId}`, manager)).text, /name="code"/);
  assert.equal((await get(`/receive/${linkId}/files/DW000001.txt`, manager)).status, 303);
});

test('the right code opens a short receiving session, sent only to /receive/', async () => {
  const r = await post(`/receive/${linkId}`, { code });
  assert.equal(r.status, 303);
  assert.match(r.setCookie, /^dw_receive=[0-9a-f]{64}; Path=\/receive\/; HttpOnly; Secure; SameSite=Strict; Max-Age=3600$/);
  receiveCookie = r.setCookie.split(';')[0]!;
  secrets.push(receiveCookie.split('=')[1]!);
  const files = await get(`/receive/${linkId}`, receiveCookie);
  assert.match(files.text, /DW000001\.txt/);
  assert.match(files.text, /privilege-log\.csv/);
});

test('downloads: an attachment, exactly the recorded bytes, and counted', async () => {
  const p = (await store.production(pid))!;
  for (const f of p.files) {
    const res = await fetch(`${base}/receive/${linkId}/files/${f.fileName}`, { headers: { Cookie: receiveCookie } });
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('content-disposition'), `attachment; filename="${f.fileName}"`);
    assert.equal(sha256(Buffer.from(await res.arrayBuffer())), f.sha256);
  }
  assert.equal((await get(`/receive/${linkId}/files/not-a-file.txt`, receiveCookie)).status, 404);
  assert.equal((await store.link(linkId))!.downloads, p.files.length);
  assert.equal(store.downloads.length, p.files.length);
});

test('a revoked link is gone (410); so is an expired one', async () => {
  const r = await post(`/links/${linkId}/revocation`, {}, await signIn('case-manager'));
  assert.equal(r.status, 303);
  assert.equal((await get(`/receive/${linkId}`, receiveCookie)).status, 410);
  assert.equal((await get(`/receive/${linkId}/files/DW000001.txt`, receiveCookie)).status, 410);
  await store.recordLink({
    linkId: '00000000000000ee',
    productionId: pid,
    codeSha256: sha256('x'),
    expiresAt: new Date(Date.now() - 1000).toISOString(),
    issuedBy: 'case-manager',
    sessionRef: 'test00000000',
  });
  assert.equal((await get('/receive/00000000000000ee')).status, 410);
  assert.equal((await get('/receive/0123456789abcdef')).status, 404, 'an unknown link is simply not found');
});

test('during a disaster-recovery drill, productions are off', async () => {
  const res = await fetch(`${drillBase}/receive/${linkId}`);
  assert.equal(res.status, 503);
  const html = await res.text();
  assert.match(html, /Disaster-recovery drill/);
  assert.match(html, /During a disaster-recovery drill nothing is produced/);
});

test('during a regional failover, productions are paused and the banner says so', async () => {
  const res = await fetch(`${failoverBase}/receive/${linkId}`);
  assert.equal(res.status, 503);
  const html = await res.text();
  assert.match(html, /Regional failover: review continues from Canada Central/);
  assert.match(html, /read-only copy/);
  const home = await fetch(`${failoverBase}/`);
  assert.match(await home.text(), /Regional failover/, 'every page carries the banner');
});

test('DR_MODE accepts only off, drill or failover', () => {
  assert.equal(loadConfig({}).drMode, 'off');
  assert.equal(loadConfig({ DR_MODE: 'failover' }).drMode, 'failover');
  assert.throws(() => loadConfig({ DR_MODE: 'true' }), /DR_MODE must be off, drill or failover/);
});

test('the audit log has every step, by link ID - never a code or session ID', async () => {
  for (const event of ['production.built', 'production.approved', 'link.issued', 'link.denied', 'link.opened', 'production.downloaded', 'link.revoked', 'link.expired']) {
    assert.ok(auditLines.some((l) => l.includes(`"${event}"`)), `no ${event} event`);
  }
  assert.ok(auditLines.some((l) => l.includes('"production.downloaded"') && l.includes(linkId)));
  for (const s of secrets) assert.ok(!auditLines.some((l) => l.includes(s)), 'a secret reached the audit log');
});

// The downloads ledger records the front end's address, never one the
// client chose: App Service appends the real address to a client's own
// X-Forwarded-For, so only the last entry can be trusted (2026-10-26).
test("a download is recorded with the front end's address, not a forged one", () => {
  const req = (forwarded: string | undefined) => ({ headers: forwarded === undefined ? {} : { 'x-forwarded-for': forwarded }, socket: { remoteAddress: '::1' } }) as never;
  assert.equal(clientAddress(req('[2001:db8::bad]:1234, [2001:db8::5]:51234')), '2001:db8::5', 'forged first entry ignored');
  assert.equal(clientAddress(req('[2001:db8::5]:51234')), '2001:db8::5', 'port removed');
  assert.equal(clientAddress(req('2001:db8::5')), '2001:db8::5', 'bare address kept');
  assert.equal(clientAddress(req(undefined)), '::1', 'no header: the socket address');
});
