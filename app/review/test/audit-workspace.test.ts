// The audit workspace (PR 07-8e, design section 5.6) over real HTTP: only
// the auditor gets in; the compliance site is served with a policy that
// lets exactly its own scripts run; the evidence shows holds, productions
// and test results - never document content or a receiving party's
// address; and every view is itself an audit event.

import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { makeAudit } from '../src/audit.ts';
import { loadRegister, loadTestEvidence } from '../src/audit-workspace.ts';
import { loadConfig } from '../src/config.ts';
import { loadMatters } from '../src/data.ts';
import { createReviewServer } from '../src/server.ts';
import { loadSite, pageCsp } from '../src/site.ts';
import { type HoldState, MemoryStore } from '../src/store.ts';
import testEvidence from '../scripts/test-evidence.ts';

const DATA = fileURLToPath(new URL('../data/matters', import.meta.url));
const matters = loadMatters(DATA);
const COMMIT = 'abcdef0123456789abcdef0123456789abcdef01';
const SCRIPT = "var D={\"commit\":\"" + COMMIT + "\"};document.title='x'";
const STYLE = 'body{margin:0}';

// A small compliance site, shaped like Build-ComplianceSite.ps1's.
const dir = mkdtempSync(join(tmpdir(), 'dw-audit-'));
mkdirSync(join(dir, 'site', 'docs'), { recursive: true });
writeFileSync(join(dir, 'site', 'index.html'), `<!doctype html><html><head><style>${STYLE}</style></head><body><script>${SCRIPT}</script><a href="docs/GEN-SSP.html">SSP</a></body></html>`);
writeFileSync(join(dir, 'site', 'docs', 'GEN-SSP.html'), `<!doctype html><html><head><style>${STYLE}</style></head><body><h1>System security plan</h1></body></html>`);
writeFileSync(
  join(dir, 'register.json'),
  JSON.stringify({
    matters: Object.fromEntries(matters.map((m, i) => [m.id, { status: 'open', legal_hold: { on: i !== 1, tag: m.id.replace(/-/g, '').toUpperCase() } }])),
  }),
);
writeFileSync(
  join(dir, 'tests.json'),
  JSON.stringify({ at: '2026-10-23T03:00:00.000Z', files: { 'wall.test.ts': { passed: 5, failed: 0, skipped: 0, tests: [] }, 'integration.test.ts': { passed: 0, failed: 0, skipped: 4, tests: [] } } }),
);

// A memory store that answers for Azure's holds the way the matter account
// would: every matter held except the second, which the register says is
// not held - and one where Azure disagrees with the register.
class HeldStore extends MemoryStore {
  override async containerHolds(ids: string[]): Promise<Map<string, HoldState>> {
    return new Map(ids.map((id, i) => [id, { exists: true, legalHold: i !== 1 && i !== 2, immutabilityPolicy: false }]));
  }
}

const auditLines: string[] = [];
const store = new HeldStore();
const config = {
  ...loadConfig({ BUILD_ID: '20261023.1-abcdef0', DATA_DIR: DATA, SITE_DIR: join(dir, 'site'), REGISTER_FILE: join(dir, 'register.json'), TEST_EVIDENCE_FILE: join(dir, 'tests.json') }),
  port: 0,
};
// The app's own audit (log line + store), with the lines kept for the checks.
const server = createReviewServer({ config, matters, store, audit: makeAudit(config.buildId, store, (line) => auditLines.push(line)) });
let base = '';

before(async () => {
  await new Promise<void>((r) => server.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});
after(() => server.close());

async function signIn(persona: string): Promise<string> {
  const res = await fetch(`${base}/session`, {
    method: 'POST',
    redirect: 'manual',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', Origin: base },
    body: new URLSearchParams({ persona }),
  });
  assert.equal(res.status, 303);
  return (res.headers.get('set-cookie') ?? '').split(';')[0]!;
}

async function get(path: string, cookie = '') {
  const res = await fetch(`${base}${path}`, { headers: { Cookie: cookie }, redirect: 'manual' });
  return { status: res.status, headers: res.headers, text: await res.text() };
}

test("a page's policy lists the SHA-256 of exactly its own scripts and styles", () => {
  const csp = pageCsp(`<style>${STYLE}</style><script>${SCRIPT}</script>`);
  const h = (s: string) => `'sha256-${createHash('sha256').update(s).digest('base64')}'`;
  assert.match(csp, new RegExp(`script-src ${h(SCRIPT).replace(/[+/]/g, '\\$&')}(;|$)`));
  assert.match(csp, new RegExp(`style-src ${h(STYLE).replace(/[+/]/g, '\\$&')}(;|$)`));
  assert.doesNotMatch(csp, /unsafe-inline|unsafe-eval|https?:/);
  assert.match(pageCsp('<p>no scripts</p>'), /script-src 'none'/);
  // Windows line endings: the browser hashes the block with LF only.
  assert.equal(pageCsp('<script>a();\r\nb();</script>'), pageCsp('<script>a();\nb();</script>'));
});

test('the site is loaded once, by relative path, with its commit', () => {
  const site = loadSite(join(dir, 'site'));
  assert.deepEqual([...site.pages.keys()].sort(), ['docs/GEN-SSP.html', 'index.html']);
  assert.equal(site.commit, COMMIT);
  assert.equal(loadSite(join(dir, 'absent')).pages.size, 0, 'an absent site is empty, not an error');
  assert.equal(loadRegister(join(dir, 'register.json'))!.get(matters[0]!.id)!.hold, true);
  assert.equal(loadTestEvidence(join(dir, 'absent.json')), undefined);
});

test('only the auditor gets in: everyone else 404, no session goes to sign-in, no writes', async () => {
  for (const persona of [`reviewer-${matters[0]!.id}`, 'case-manager', 'client-attorney-corvane-retail-group']) {
    const cookie = await signIn(persona);
    assert.equal((await get('/audit', cookie)).status, 404, persona);
    assert.equal((await get('/audit/site/index.html', cookie)).status, 404, persona);
    assert.equal((await get('/audit/events', cookie)).status, 404, persona);
  }
  assert.equal((await get('/audit')).status, 303);
  const res = await fetch(`${base}/audit`, { method: 'POST', headers: { Cookie: await signIn('auditor'), Origin: base } });
  assert.equal(res.status, 405);
  await res.arrayBuffer();
});

test('the workspace: the site from the same commit, the tests, holds against the register, certificates', async () => {
  const cookie = await signIn('auditor');
  assert.match((await get('/', cookie)).text, /href="\/audit"/, 'linked from the auditor\'s home');
  const page = await get('/audit', cookie);
  assert.equal(page.status, 200);
  assert.match(page.text, /Built from commit <code>abcdef0<\/code>, the same commit as this build/);
  assert.match(page.text, /ethical-wall test[^<]*: <strong>5 passed, 0 failed<\/strong>/);
  // Register and Azure agree on all but the third matter.
  const mismatches = page.text.match(/<strong class="warn">NO<\/strong>/g) ?? [];
  assert.equal(mismatches.length, 1);
  assert.match(page.text, /No matter in this register has been disposed[^<]*DW-CERT-0001/);
  for (const id of ['AC-3', 'SI-12', 'SOD-06', 'SOD-07', 'MP-6']) assert.ok(page.text.includes(`<code>${id}</code>`), id);
});

test('productions: who built, who approved, links and downloads - never a code or an address', async () => {
  const matter = matters.find((m) => m.id === 'dw-2026-0003')!;
  const doc = matter.documents[0]!;
  await store.recordCoding({ matterId: matter.id, documentId: doc.id, responsive: 'responsive', privileged: false, confidential: false, hot: false, note: '', persona: 'client-attorney-corvane-retail-group', sessionRef: 'test00000000', at: new Date().toISOString() });
  const files = [{ fileName: 'DW000001.txt', documentId: doc.id, bates: 'DW000001', sha256: 'a'.repeat(64), bytes: 10 }];
  await store.recordProduction({ productionId: 'dw-2026-0003-P001', matterId: matter.id, batesFirst: 1, batesLast: 1, documents: 1, withheld: 0, manifestSha256: 'b'.repeat(64), builtBy: 'case-manager', sessionRef: 'test00000000', at: new Date().toISOString(), files });
  await store.recordApproval({ productionId: 'dw-2026-0003-P001', manifestSha256: 'b'.repeat(64), approvedBy: 'client-attorney-corvane-retail-group', sessionRef: 'test00000001' });
  await store.recordLink({ linkId: '0123456789abcdef', productionId: 'dw-2026-0003-P001', codeSha256: 'c'.repeat(64), expiresAt: new Date(Date.now() + 86_400_000).toISOString(), issuedBy: 'case-manager', sessionRef: 'test00000000' });
  await store.recordDownload({ linkId: '0123456789abcdef', fileName: 'DW000001.txt', sha256: 'a'.repeat(64), clientAddress: '2001:db8::10' });
  const page = (await get('/audit', await signIn('auditor'))).text;
  assert.match(page, /dw-2026-0003-P001/);
  assert.match(page, /client-attorney-corvane-retail-group, \d{4}-/);
  assert.match(page, /1 issued: 1 active, 0 revoked, 0 expired/);
  assert.ok(page.includes('a'.repeat(64)), 'file hashes shown');
  assert.ok(!page.includes('c'.repeat(64)), 'never the access code hash');
  assert.ok(!page.includes('2001:db8::10'), "never the receiving party's address");
  for (const d of matter.documents) assert.ok(!page.includes(d.text.slice(60, 120)), 'never document content');
});

test('the site is served with its own policy; anything not in the package is 404', async () => {
  const cookie = await signIn('auditor');
  const index = await get('/audit/site/index.html', cookie);
  assert.equal(index.status, 200);
  assert.equal(index.headers.get('content-type'), 'text/html; charset=utf-8');
  assert.match(index.headers.get('content-security-policy') ?? '', /^default-src 'none'; script-src 'sha256-/);
  assert.equal(index.headers.get('x-frame-options'), 'DENY');
  assert.equal((await get('/audit/site/docs/GEN-SSP.html', cookie)).status, 200);
  for (const path of ['/audit/site/../../src/server.ts', '/audit/site/%2e%2e/register.json', '/audit/site/docs/NOPE.html', '/audit/elsewhere']) {
    assert.equal((await get(path, cookie)).status, 404, path);
  }
});

test('events: newest first, filtered by matter and event; unknown filters are ignored', async () => {
  const cookie = await signIn('auditor');
  await get(`/matters/${matters[0]!.id}`, cookie);
  const all = await get('/audit/events', cookie);
  assert.equal(all.status, 200);
  const one = await get(`/audit/events?matter=${matters[0]!.id}&event=matter.viewed`, cookie);
  assert.match(one.text, /<code>matter\.viewed<\/code>/);
  assert.doesNotMatch(one.text, /<code>persona\.selected<\/code>/);
  const odd = await get('/audit/events?matter=%3Cscript%3E&event=drop', cookie);
  assert.equal(odd.status, 200);
  assert.doesNotMatch(odd.text, /<script>/);
});

test("every view is in the auditor's own audit trail", () => {
  const viewed = auditLines.filter((l) => l.includes('"audit.viewed"')).map((l) => JSON.parse(l).detail);
  assert.ok(viewed.includes('workspace'));
  assert.ok(viewed.includes('site index.html'));
  assert.ok(viewed.some((d: string) => d.startsWith('events')));
});

test("the build's test reporter: results by file, top-level tests only", async () => {
  async function* events() {
    yield { type: 'test:pass', data: { name: 'a', nesting: 0, file: '/x/test/wall.test.ts', details: {} } };
    yield { type: 'test:fail', data: { name: 'b', nesting: 0, file: '/x/test/wall.test.ts', details: {} } };
    yield { type: 'test:pass', data: { name: 'c', nesting: 0, file: '/x/test/integration.test.ts', skip: true, details: {} } };
    yield { type: 'test:pass', data: { name: 'inner', nesting: 1, file: '/x/test/wall.test.ts', details: {} } };
    yield { type: 'test:pass', data: { name: 'file', nesting: 0, details: {} } };
  }
  let out = '';
  for await (const chunk of testEvidence(events())) out += chunk;
  const result = JSON.parse(out);
  assert.deepEqual(result.files['wall.test.ts'], { passed: 1, failed: 1, skipped: 0, tests: [{ name: 'a', result: 'passed' }, { name: 'b', result: 'failed' }] });
  assert.equal(result.files['integration.test.ts'].skipped, 1);
});
