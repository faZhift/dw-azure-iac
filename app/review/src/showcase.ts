// The showcase's live content (S-4c; design docs/design-showcase.md section
// 8, ADR-0015): the nightly posture and the newest public edition of the
// compliance site, read from this region's public-showcase container in
// the evidence account (stiaclabevidencewus / -cnc) with the app's own
// identity - Storage Blob Data Reader on that container alone (S-4b).
//
// Everything in that container is write-once for 365 days, so a file is
// never changed after it is written: the newest name wins, and a file read
// once is cached for good. Nothing is invented - a failed read keeps the
// last good copy, and no copy at all says so on the page.
//
//   posture/<yyyy-MM-dd>-build<id>.json        nightly (PublicPosture job)
//   site/<snapshot>.json                       a deploy's manifest: every
//   site/<snapshot>/<path>                     file's SHA-256, checked here

import { createHash } from 'node:crypto';

import { esc } from './html.ts';
import { type Site, type SitePage, pageCsp } from './site.ts';
import { type GetToken, STORAGE_RESOURCE } from './tokens.ts';

const STORAGE_VERSION = '2023-11-03';

export interface PostureCheck {
  name: string;
  result: string; // Succeeded, SucceededWithIssues, Failed, Skipped, Canceled
}

export interface PostureAssignment {
  name: string;
  compliant: number;
  nonCompliant: number;
  exempt: number;
}

export interface PostureFinding {
  policy: string;
  nonCompliant: number;
}

export interface Posture {
  schema: 1;
  run: string;
  commit: string;
  generatedAt: string;
  policy: {
    ours: PostureAssignment[];
    // Assigned above this subscription (the hosting tenant) or by the
    // Azure platform: shown, never exempted (exemptions.tf records why).
    notOursAssignments: number;
    notOurs: PostureFinding[];
  };
  checks: PostureCheck[];
}

export interface PostureFile {
  name: string;
  sha256: string;
  posture: Posture;
}

// Newer first: by date, then by build number as a number (a string sort
// would put build999 after build1000).
function order(name: string): [string, number] {
  const m = name.match(/(\d{4}-\d\d-\d\d)-build(\d+)/);
  return m ? [m[1]!, Number(m[2])] : ['', 0];
}
export function newestFirst(a: string, b: string): number {
  const [da, ba] = order(a);
  const [db, bb] = order(b);
  return da === db ? bb - ba : da < db ? 1 : -1;
}

function isPosture(value: unknown): value is Posture {
  const p = value as Posture;
  return (
    !!p && p.schema === 1 && typeof p.run === 'string' && typeof p.generatedAt === 'string' &&
    Array.isArray(p.policy?.ours) && Array.isArray(p.policy?.notOurs) && Array.isArray(p.checks)
  );
}

interface Manifest {
  snapshot: string;
  edition: string;
  files: { path: string; sha256: string }[];
}

const TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.json': 'application/json',
  '.svg': 'image/svg+xml',
  '.css': 'text/css; charset=utf-8',
};

export interface ShowcaseFeedOptions {
  account: string;
  container: string;
  getToken: GetToken;
  fetchImpl?: typeof fetch;
  now?: () => number;
  ttlMs?: number; // how long a listing is trusted (default 10 minutes)
  log?: (line: string) => void;
}

export class ShowcaseFeed {
  readonly #o: Required<Omit<ShowcaseFeedOptions, 'log'>> & { log: (line: string) => void };
  readonly #postures = new Map<string, PostureFile>(); // immutable: cached for good
  #postureNames: string[] = [];
  #site: { snapshot: string; site: Site } | undefined;
  #checkedAt = -Infinity;
  #refreshing: Promise<void> | undefined;

  constructor(options: ShowcaseFeedOptions) {
    this.#o = {
      fetchImpl: fetch,
      now: Date.now,
      ttlMs: 10 * 60 * 1000,
      log: (line) => process.stderr.write(line + '\n'),
      ...options,
    };
  }

  async #get(path: string): Promise<Response> {
    const token = await this.#o.getToken(STORAGE_RESOURCE);
    const res = await this.#o.fetchImpl(`https://${this.#o.account}.blob.core.windows.net/${this.#o.container}${path}`, {
      headers: { Authorization: `Bearer ${token}`, 'x-ms-version': STORAGE_VERSION },
      signal: AbortSignal.timeout(10_000),
    });
    if (!res.ok) throw new Error(`storage answered ${res.status} for ${path.split('?')[0]}`);
    return res;
  }

  // Blob names under a prefix, one level deep (delimiter /), every page.
  async #list(prefix: string): Promise<string[]> {
    const names: string[] = [];
    let marker = '';
    do {
      const q = `?restype=container&comp=list&delimiter=%2F&prefix=${encodeURIComponent(prefix)}${marker ? `&marker=${encodeURIComponent(marker)}` : ''}`;
      const xml = await (await this.#get(q)).text();
      for (const m of xml.matchAll(/<Blob>\s*<Name>([^<]+)<\/Name>/g)) names.push(m[1]!);
      marker = xml.match(/<NextMarker>([^<]+)<\/NextMarker>/)?.[1] ?? '';
    } while (marker);
    return names;
  }

  async #posture(name: string): Promise<PostureFile | undefined> {
    const hit = this.#postures.get(name);
    if (hit) return hit;
    const body = Buffer.from(await (await this.#get(`/${name}`)).arrayBuffer());
    const parsed: unknown = JSON.parse(body.toString('utf8'));
    if (!isPosture(parsed)) throw new Error(`${name} is not a posture file (schema 1)`);
    const file = { name, sha256: createHash('sha256').update(body).digest('hex'), posture: parsed };
    this.#postures.set(name, file);
    return file;
  }

  // A deploy's public edition, all or nothing: every file in the manifest,
  // each matching its SHA-256 - otherwise the previous snapshot stays.
  async #loadSite(manifestName: string): Promise<{ snapshot: string; site: Site }> {
    const manifest = JSON.parse(await (await this.#get(`/${manifestName}`)).text()) as Manifest;
    if (manifest.edition !== 'public' || !manifest.files?.some((f) => f.path === 'index.html')) {
      throw new Error(`${manifestName} is not a complete public edition`);
    }
    const pages = new Map<string, SitePage>();
    for (const f of manifest.files) {
      const type = TYPES[f.path.slice(f.path.lastIndexOf('.'))];
      if (!type || f.path.includes('..')) continue;
      const body = Buffer.from(await (await this.#get(`/site/${manifest.snapshot}/${f.path}`)).arrayBuffer());
      if (createHash('sha256').update(body).digest('hex') !== f.sha256.toLowerCase()) {
        throw new Error(`site/${manifest.snapshot}/${f.path} does not match its manifest`);
      }
      const csp = type.startsWith('text/html') ? pageCsp(body.toString('utf8')) : "default-src 'none'";
      pages.set(f.path, { body, type, csp });
    }
    const index = pages.get('index.html')?.body.toString('utf8');
    return { snapshot: manifest.snapshot, site: { commit: index?.match(/"commit":"([0-9a-f]{40})"/)?.[1], pages } };
  }

  async #refresh(): Promise<void> {
    try {
      this.#postureNames = (await this.#list('posture/')).filter((n) => n.endsWith('.json')).sort(newestFirst);
      const manifests = (await this.#list('site/')).filter((n) => n.endsWith('.json')).sort(newestFirst);
      const newest = manifests[0]?.slice('site/'.length, -'.json'.length);
      if (newest && newest !== this.#site?.snapshot) this.#site = await this.#loadSite(manifests[0]!);
    } catch (err) {
      this.#o.log(JSON.stringify({ time: new Date(this.#o.now()).toISOString(), event: 'showcase.read-failed', reason: err instanceof Error ? err.message : String(err) }));
    }
    this.#checkedAt = this.#o.now();
  }

  // The first call waits for a read; later ones answer from the cache and
  // refresh behind it once the listing is older than the TTL.
  async #fresh(): Promise<void> {
    if (this.#o.now() - this.#checkedAt < this.#o.ttlMs) return;
    const first = this.#checkedAt === -Infinity;
    this.#refreshing ??= this.#refresh().finally(() => (this.#refreshing = undefined));
    if (first) await this.#refreshing;
  }

  async latest(): Promise<PostureFile | undefined> {
    await this.#fresh();
    for (const name of this.#postureNames.slice(0, 3)) {
      try {
        return await this.#posture(name);
      } catch (err) {
        this.#o.log(JSON.stringify({ event: 'showcase.posture-unreadable', name, reason: err instanceof Error ? err.message : String(err) }));
      }
    }
    return undefined;
  }

  async history(count = 30): Promise<PostureFile[]> {
    await this.#fresh();
    const files: PostureFile[] = [];
    for (const name of this.#postureNames.slice(0, count)) {
      const f = await this.#posture(name).catch(() => undefined);
      if (f) files.push(f);
    }
    return files;
  }

  async site(): Promise<Site | undefined> {
    await this.#fresh();
    return this.#site?.site;
  }
}

// ---- Rendering ----------------------------------------------------------

export const STALE_MS = 36 * 60 * 60 * 1000; // design section 8

export interface PolicySummary {
  assignments: number;
  compliant: number;
  nonCompliant: number;
  exempt: number;
  percent: string; // "100%", "98.5%"
}

export function policySummary(p: Posture): PolicySummary {
  const sum = (k: 'compliant' | 'nonCompliant' | 'exempt') => p.policy.ours.reduce((n, a) => n + a[k], 0);
  const compliant = sum('compliant');
  const nonCompliant = sum('nonCompliant');
  // Rounded down, so 99.96% never reads as 100%.
  const pct = compliant + nonCompliant === 0 ? 100 : Math.floor((compliant / (compliant + nonCompliant)) * 1000) / 10;
  return { assignments: p.policy.ours.length, compliant, nonCompliant, exempt: sum('exempt'), percent: `${pct}%` };
}

function utc(iso: string): string {
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? iso : `${d.toISOString().slice(0, 16).replace('T', ' ')} UTC`;
}

const passed = (r: string) => r === 'Succeeded';
function checkResult(p: Posture, name: string): string | undefined {
  return p.checks.find((c) => c.name === name)?.result;
}

// The posture strip (layout C, owner 2026-10-27): on every showcase page.
// Classes only, no style attributes - the site's pages allow no inline
// style beyond their own hashed block, which defines the same classes.
export function postureStrip(file: PostureFile | undefined, now: number): string {
  if (!file) {
    return '<div class="strip" role="status"><span class="attn">Live posture: the first nightly check has not been published yet.</span> <a href="/posture">Live posture</a></div>';
  }
  const p = file.posture;
  const s = policySummary(p);
  const stale = now - new Date(p.generatedAt).getTime() > STALE_MS;
  const drift = checkResult(p, 'Drift Report');
  const holds = checkResult(p, 'Legal holds match the register');
  const ok = p.checks.filter((c) => passed(c.result)).length;
  const items = [
    `<span class="${s.nonCompliant === 0 ? 'ok' : 'bad'}">Azure Policy: ${esc(s.percent)} compliant (our ${s.assignments} assignments)</span>`,
    p.policy.notOurs.length
      ? `<span class="attn"><a href="/posture#inherited">${p.policy.notOurs.reduce((n, f) => n + f.nonCompliant, 0)} inherited finding(s), outside our control</a></span>`
      : '',
    drift ? `<span class="${passed(drift) ? 'ok' : 'bad'}">Drift: ${passed(drift) ? 'none' : 'see the posture page'}</span>` : '',
    holds ? `<span class="${passed(holds) ? 'ok' : 'bad'}">Legal holds: ${passed(holds) ? 'match the register' : 'see the posture page'}</span>` : '',
    `<span class="${ok === p.checks.length ? 'ok' : 'bad'}">Nightly checks: ${ok} of ${p.checks.length} passed</span>`,
    `<span class="${stale ? 'bad' : 'ok'}">Checked ${esc(utc(p.generatedAt))}${stale ? ' - over 36 hours ago' : ''}</span>`,
  ].filter(Boolean);
  return `<div class="strip" role="status">${items.join(' ')} <a href="/posture">Live posture</a></div>`;
}

// The Live posture page: the newest file, every number in it, and the
// last 30 nights.
export function posturePage(file: PostureFile | undefined, history: PostureFile[], now: number): string {
  if (!file) {
    return `<h1>Live posture</h1>
<p>The nightly check publishes a posture file here every morning (07:00 UTC). The first one has not been published yet - this page shows nothing rather than a number it can't back.</p>`;
  }
  const p = file.posture;
  const s = policySummary(p);
  const stale = now - new Date(p.generatedAt).getTime() > STALE_MS;
  const rows = p.policy.ours
    .map((a) => `<tr><td>${esc(a.name)}</td><td>${a.compliant}</td><td>${a.nonCompliant}</td><td>${a.exempt}</td></tr>`)
    .join('\n');
  const inherited = p.policy.notOurs.length
    ? `<ul>${p.policy.notOurs.map((f) => `<li>${esc(f.policy)}: ${f.nonCompliant} resource(s)</li>`).join('')}</ul>`
    : '<p>None.</p>';
  const checks = p.checks.map((c) => `<tr><td>${esc(c.name)}</td><td class="${passed(c.result) ? 'ok' : 'bad'}">${esc(c.result)}</td></tr>`).join('\n');
  const nights = history
    .map((h) => {
      const hs = policySummary(h.posture);
      const ok = h.posture.checks.filter((c) => passed(c.result)).length;
      return `<tr><td>${esc(utc(h.posture.generatedAt))}</td><td>${esc(h.posture.run)}</td><td>${esc(hs.percent)}</td><td>${ok} of ${h.posture.checks.length}</td></tr>`;
    })
    .join('\n');
  return `<h1>Live posture</h1>
<p>From last night's checks, published by the pipeline as a write-once file that can't be changed after it is written.
${stale ? '<strong class="bad">This file is over 36 hours old: the last nightly run did not publish.</strong>' : ''}</p>
<p class="note">File <code>${esc(file.name)}</code>, run ${esc(p.run)}, commit ${esc(p.commit)}, generated ${esc(utc(p.generatedAt))}, SHA-256 <code>${esc(file.sha256)}</code>.</p>
<h2>Azure Policy</h2>
<p><strong>${esc(s.percent)}</strong> of our resources compliant across our ${s.assignments} assignments: ${s.compliant} compliant, ${s.nonCompliant} non-compliant, ${s.exempt} exempt. Every exemption is a pull request with a stated reason and a review date.</p>
<table><thead><tr><th>Assignment</th><th>Compliant</th><th>Non-compliant</th><th>Exempt</th></tr></thead>
<tbody>
${rows}
</tbody></table>
<h2 id="inherited">Inherited policy</h2>
<p>${p.policy.notOursAssignments} assignment(s) apply to this subscription from above it - the hosting tenant or the Azure platform. They are shown, not exempted: exempting another organization's policy isn't ours to do.</p>
${inherited}
<p class="note">For the Activity Log policy: this subscription already streams every Activity Log category to its own workspace for 365 days; the tenant's policy asks for a copy in the tenant's workspace.</p>
<h2>Nightly checks</h2>
<table><thead><tr><th>Check</th><th>Result</th></tr></thead>
<tbody>
${checks}
</tbody></table>
<h2>The last ${history.length} nights</h2>
<table><thead><tr><th>Checked</th><th>Run</th><th>Azure Policy</th><th>Checks passed</th></tr></thead>
<tbody>
${nights}
</tbody></table>`;
}

// The strip into a site page: the builder leaves this marker in every
// public-edition page, outside its hashed script and style blocks, so the
// page's policy is unchanged.
export const STRIP_MARKER = '<!--posture-strip-->';
export function withStrip(page: SitePage, strip: string): Buffer {
  if (!page.type.startsWith('text/html')) return page.body;
  const html = page.body.toString('utf8');
  return html.includes(STRIP_MARKER) ? Buffer.from(html.replace(STRIP_MARKER, strip), 'utf8') : page.body;
}
