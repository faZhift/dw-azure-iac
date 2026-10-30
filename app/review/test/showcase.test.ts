// The showcase's live content (src/showcase.ts; S-4c, design section 8):
// the newest posture and the newest public edition from the
// public-showcase container - all or nothing, each file checked against its
// manifest's SHA-256 - and, over HTTP, the posture strip on every page, the
// posture page, and /site/ from the container before the package. Frozen
// (wind-down W-2): the same checks over the package's frozen/ folder, the
// final measurement labelled as such and never stale.

import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { loadConfig } from '../src/config.ts';
import { loadMatters } from '../src/data.ts';
import { createReviewServer } from '../src/server.ts';
import { DirSource, type Posture, ShowcaseFeed, STRIP_MARKER, newestFirst, policySummary, posturePage, postureStrip, withStrip } from '../src/showcase.ts';

const NOW = Date.parse('2026-10-27T08:00:00Z');

function posture(over: Partial<Posture> = {}): Posture {
  return {
    schema: 1,
    run: '20261027.11',
    commit: 'abc1234',
    generatedAt: '2026-10-27T07:25:00Z',
    policy: {
      ours: [
        { name: 'Audit only: ISO/IEC 27001:2022', compliant: 124, nonCompliant: 0, exempt: 23 },
        { name: 'Deny: iaclab guardrails', compliant: 120, nonCompliant: 0, exempt: 0 },
      ],
      notOursAssignments: 1,
      notOurs: [{ policy: 'Configure Azure Activity logs to stream to specified Log Analytics workspace', nonCompliant: 1 }],
    },
    checks: [
      { name: 'Drift Report', result: 'Succeeded' },
      { name: 'Legal holds match the register', result: 'Succeeded' },
    ],
    ...over,
  };
}

// A fake public-showcase container: blob name -> body, answering List
// Blobs (one level, delimiter /) and Get Blob like Azure Storage.
function fakeContainer(blobs: Map<string, Buffer>, seen: string[] = []): typeof fetch {
  return (async (input: string | URL | Request) => {
    const url = new URL(String(input));
    seen.push(url.pathname + url.search);
    assert.equal(url.host, 'stiaclabevidencewus.blob.core.windows.net');
    const path = decodeURIComponent(url.pathname.replace(/^\/public-showcase\/?/, ''));
    if (url.searchParams.get('comp') === 'list') {
      const prefix = url.searchParams.get('prefix') ?? '';
      const names = [...blobs.keys()].filter((n) => n.startsWith(prefix) && !n.slice(prefix.length).includes('/'));
      return new Response(`<?xml version="1.0"?><EnumerationResults><Blobs>${names.map((n) => `<Blob><Name>${n}</Name></Blob>`).join('')}</Blobs><NextMarker/></EnumerationResults>`);
    }
    const body = blobs.get(path);
    return body ? new Response(new Uint8Array(body)) : new Response('', { status: 404 });
  }) as typeof fetch;
}

function sha(b: Buffer): string {
  return createHash('sha256').update(b).digest('hex');
}

function publish(blobs: Map<string, Buffer>, snapshot: string, files: Record<string, string>, tamper?: string) {
  const list = Object.entries(files).map(([path, text]) => {
    const body = Buffer.from(text);
    blobs.set(`site/${snapshot}/${path}`, tamper === path ? Buffer.from(text + 'changed') : body);
    return { path, sha256: sha(body) };
  });
  blobs.set(`site/${snapshot}.json`, Buffer.from(JSON.stringify({ snapshot, edition: 'public', files: list })));
}

function feedOver(blobs: Map<string, Buffer>, seen?: string[]) {
  return new ShowcaseFeed({
    account: 'stiaclabevidencewus',
    container: 'public-showcase',
    getToken: async () => 'token',
    fetchImpl: fakeContainer(blobs, seen),
    now: () => NOW,
    log: () => {},
  });
}

// The same layout as the container, on disk: the package's frozen/ folder.
function frozenFolder(blobs: Map<string, Buffer>): string {
  const dir = mkdtempSync(join(tmpdir(), 'frozen-'));
  for (const [name, body] of blobs) {
    mkdirSync(dirname(join(dir, name)), { recursive: true });
    writeFileSync(join(dir, name), body);
  }
  return dir;
}

test('newest first: by date, then build number as a number', () => {
  const names = ['posture/2026-10-26-build999.json', 'posture/2026-10-27-build1000.json', 'posture/2026-10-27-build999.json'];
  assert.deepEqual([...names].sort(newestFirst), ['posture/2026-10-27-build1000.json', 'posture/2026-10-27-build999.json', 'posture/2026-10-26-build999.json']);
});

test('the policy percentage is rounded down: 99.96% never reads as 100%', () => {
  assert.equal(policySummary(posture()).percent, '100%');
  const almost = posture({ policy: { ours: [{ name: 'a', compliant: 2499, nonCompliant: 1, exempt: 0 }], notOursAssignments: 0, notOurs: [] } });
  assert.equal(policySummary(almost).percent, '99.9%');
});

test('the strip: says when nothing is published, marks a stale file, and points to the inherited finding', () => {
  assert.match(postureStrip(undefined, NOW), /has not been published yet/);
  const fresh = postureStrip({ name: 'posture/x.json', sha256: 'h', posture: posture() }, NOW);
  assert.match(fresh, /Azure Policy: 100% compliant \(our 2 assignments\)/);
  assert.match(fresh, /href="\/posture#inherited">1 inherited finding\(s\), outside our control/);
  assert.match(fresh, /Nightly checks: 2 of 2 passed/);
  assert.ok(!/style=/.test(fresh), 'classes only: site pages allow no inline style');
  const stale = postureStrip({ name: 'posture/x.json', sha256: 'h', posture: posture() }, NOW + 37 * 3600 * 1000);
  assert.match(stale, /class="bad">Checked 2026-10-27 07:25 UTC - over 36 hours ago/);
});

test('the feed: the newest posture, and the newest public edition only when every file matches its manifest', async () => {
  const blobs = new Map<string, Buffer>();
  blobs.set('posture/2026-10-26-build440.json', Buffer.from(JSON.stringify(posture({ run: 'older' }))));
  blobs.set('posture/2026-10-27-build450.json', Buffer.from(JSON.stringify(posture())));
  publish(blobs, '2026-10-27-build449-abc1234', { 'index.html': '<p>from evidence</p>', 'docs/A.html': '<style>p{}</style><p>a</p>' });
  const seen: string[] = [];
  const feed = feedOver(blobs, seen);
  assert.equal((await feed.latest())?.posture.run, '20261027.11');
  assert.equal((await feed.history()).length, 2);
  const site = await feed.site();
  assert.equal(site?.pages.get('index.html')?.body.toString(), '<p>from evidence</p>');
  assert.match(site!.pages.get('docs/A.html')!.csp, /style-src 'sha256-/, "each page gets its own block's hash");
  assert.ok(seen.every((s) => !s.includes('compliance-evidence')), 'never the private container');

  // A newer snapshot with one altered file is refused as a whole.
  const tampered = new Map(blobs);
  publish(tampered, '2026-10-27-build451-def5678', { 'index.html': '<p>newer</p>' }, 'index.html');
  assert.equal(await feedOver(tampered).site(), undefined, 'nothing verified: the package copy is served');
});

test('frozen: the package folder gets the same checks, read once, and a tampered file is refused', async () => {
  const blobs = new Map<string, Buffer>();
  blobs.set('posture/2026-10-26-build440.json', Buffer.from(JSON.stringify(posture({ run: 'older' }))));
  blobs.set('posture/2026-10-27-build450.json', Buffer.from(JSON.stringify(posture())));
  publish(blobs, '2026-10-27-build449-abc1234', { 'index.html': '<p>final edition</p>' });
  const feed = new ShowcaseFeed({ source: new DirSource(frozenFolder(blobs)), frozen: true, now: () => NOW, log: () => {} });
  assert.equal(feed.frozen, true);
  assert.equal((await feed.latest())?.posture.run, '20261027.11');
  assert.equal((await feed.history()).length, 2);
  assert.equal((await feed.site())?.pages.get('index.html')?.body.toString(), '<p>final edition</p>');

  const tampered = new Map(blobs);
  publish(tampered, '2026-10-27-build449-abc1234', { 'index.html': '<p>final edition</p>' }, 'index.html');
  assert.equal(await new ShowcaseFeed({ source: new DirSource(frozenFolder(tampered)), frozen: true, log: () => {} }).site(), undefined);
  await assert.rejects(new DirSource(frozenFolder(blobs)).get('posture/../../etc'), /leaves the frozen folder/);
});

test('frozen: the final measurement, as operated through its date - never "stale", even a year on', () => {
  const file = { name: 'posture/2026-10-27-build450.json', sha256: 'h', posture: posture() };
  const later = NOW + 365 * 24 * 3600 * 1000;
  const strip = postureStrip(file, later, true);
  assert.match(strip, /class="ok">Final measurement 2026-10-27 07:25 UTC: the platform as operated through 2026-10-27/);
  assert.ok(!/over 36 hours/.test(strip) && !/Checked /.test(strip));
  const page = posturePage(file, [file], later, true);
  assert.match(page, /<h1>Posture<\/h1>/);
  assert.match(page, /The platform as operated through 2026-10-27\./);
  assert.match(page, /<h2>The final nightly checks<\/h2>/);
  assert.match(page, /<h2>The last 1 nights it ran<\/h2>/);
  assert.ok(!/over 36 hours/.test(page));
});

test('a site page built before the label changed gets the bar the app has', () => {
  const body = Buffer.from(`<nav class="shownav"><a href="/posture">Live posture</a></nav>${STRIP_MARKER}<p>x</p>`);
  const out = withStrip({ body, type: 'text/html; charset=utf-8', csp: '' }, '<div class="strip"></div>', [['href="/posture">Live posture</a>', 'href="/posture">Posture</a>']]).toString();
  assert.ok(out.includes('href="/posture">Posture</a>') && !out.includes('Live posture') && out.includes('<div class="strip"></div>'));
});

// ---- Over HTTP -----------------------------------------------------------

const DATA = fileURLToPath(new URL('../data/matters', import.meta.url));
const blobs = new Map<string, Buffer>();
blobs.set('posture/2026-10-27-build450.json', Buffer.from(JSON.stringify(posture())));
publish(blobs, '2026-10-27-build449-abc1234', { 'index.html': `<header></header>${STRIP_MARKER}<p>from evidence</p>` });
const packaged = { commit: undefined, pages: new Map([['index.html', { body: Buffer.from('<p>packaged</p>'), type: 'text/html; charset=utf-8', csp: "default-src 'none'" }]]) };
const server = createReviewServer({
  config: { ...loadConfig({ BUILD_ID: 'test-build', DATA_DIR: DATA, SHOWCASE: 'on' }), port: 0 },
  matters: loadMatters(DATA),
  audit: () => {},
  workspace: { site: packaged, register: undefined, tests: undefined },
  feed: feedOver(blobs),
  now: () => NOW,
});
let base = '';
before(async () => {
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});
after(() => server.close());

test('every page carries the navigation bar and the posture strip; /site/ comes from the evidence account', async () => {
  const home = await (await fetch(`${base}/`)).text();
  assert.match(home, /<nav class="shownav"[^>]*>.*href="\/posture">Posture<\/a>/s);
  assert.match(home, /class="strip"[^>]*>.*Azure Policy: 100% compliant/s);
  assert.ok(home.indexOf('>Compliance<') < home.indexOf('>Architecture<'), 'Compliance first (layout C)');
  const site = await (await fetch(`${base}/site/index.html`)).text();
  assert.ok(site.includes('from evidence') && !site.includes('packaged'), 'the evidence copy, not the package');
  assert.ok(site.includes('Azure Policy: 100% compliant') && !site.includes(STRIP_MARKER), 'the strip in place of the marker');
});

test('the posture page: every number, the inherited finding disclosed, and the file it came from', async () => {
  const res = await fetch(`${base}/posture`);
  assert.equal(res.status, 200, 'no sign-in needed');
  const html = await res.text();
  assert.match(html, /<strong>100%<\/strong> of our resources compliant across our 2 assignments: 244 compliant, 0 non-compliant, 23 exempt/);
  assert.match(html, /id="inherited"/);
  assert.match(html, /Configure Azure Activity logs to stream to specified Log Analytics workspace: 1 resource/);
  assert.match(html, /posture\/2026-10-27-build450\.json/);
  assert.match(html, /SHA-256 <code>[0-9a-f]{64}<\/code>/);
});

test('POSTURE_ACCOUNT and POSTURE_CONTAINER: both or neither, and real names', () => {
  assert.deepEqual(loadConfig({ POSTURE_ACCOUNT: 'stiaclabevidencewus', POSTURE_CONTAINER: 'public-showcase' }).posture, { account: 'stiaclabevidencewus', container: 'public-showcase' });
  assert.equal(loadConfig({}).posture, undefined);
  assert.throws(() => loadConfig({ POSTURE_ACCOUNT: 'stiaclabevidencewus' }), /set together/);
  assert.throws(() => loadConfig({ POSTURE_ACCOUNT: 'Bad.Name', POSTURE_CONTAINER: 'public-showcase' }), /storage account name/);
});

test('with no posture storage configured, the server serves the package frozen/ folder', async () => {
  const blobs = new Map<string, Buffer>();
  blobs.set('posture/2026-10-27-build450.json', Buffer.from(JSON.stringify(posture())));
  publish(blobs, '2026-10-27-build449-abc1234', { 'index.html': `<nav class="shownav"><a href="/posture">Live posture</a></nav>${STRIP_MARKER}<p>final edition</p>` });
  const frozenServer = createReviewServer({
    config: { ...loadConfig({ BUILD_ID: 'test-build', DATA_DIR: DATA, SHOWCASE: 'on', FROZEN_DIR: frozenFolder(blobs) }), port: 0 },
    matters: loadMatters(DATA),
    audit: () => {},
    workspace: { site: packaged, register: undefined, tests: undefined },
    now: () => NOW + 30 * 24 * 3600 * 1000,
  });
  await new Promise<void>((resolve) => frozenServer.listen(0, '127.0.0.1', resolve));
  try {
    const at = `http://127.0.0.1:${(frozenServer.address() as AddressInfo).port}`;
    const page = await (await fetch(`${at}/posture`)).text();
    assert.match(page, /The platform as operated through 2026-10-27\./);
    const site = await (await fetch(`${at}/site/index.html`)).text();
    assert.ok(site.includes('final edition') && site.includes('Final measurement') && site.includes('>Posture</a>') && !site.includes('Live posture'));
  } finally {
    frozenServer.close();
  }
});
