// The audit workspace (PR 07-8e, design section 5.6): the auditor's view.
//
//   GET /audit                the workspace: the compliance site, and live
//                             evidence from this platform next to the
//                             controls it supports
//   GET /audit/events         audit events, metadata only, newest first
//   GET /audit/site/<page>    the compliance site of this build (src/site.ts)
//
// Only the auditor persona; anyone else gets 404, like any page outside
// their scope. No document content is ever shown here: IDs and hashes
// only. Every view is itself an audit event (audit.viewed).

import { existsSync, readFileSync } from 'node:fs';

import type { Audit, AuditEvent } from './audit.ts';
import type { Matter } from './data.ts';
import { esc } from './html.ts';
import { linkState } from './production-pages.ts';
import type { Persona } from './personas.ts';
import type { Site } from './site.ts';
import type { ApprovalRecord, AuditRecord, HoldState, LinkRecord, ProductionRecord, Store } from './store.ts';

// ---- What the package brings (the pipeline's build stage) -----------------

// The matter register (terraform/environments/prod-matters.json): what
// the code says each matter's hold is.
export interface RegisterEntry {
  status: string;
  hold: boolean;
  tag: string | undefined;
}

export function loadRegister(file: string): Map<string, RegisterEntry> | undefined {
  if (!existsSync(file)) return undefined;
  const raw = JSON.parse(readFileSync(file, 'utf8')) as { matters?: Record<string, { status?: string; legal_hold?: { on?: boolean; tag?: string } }> };
  return new Map(
    Object.entries(raw.matters ?? {}).map(([id, m]) => [id, { status: String(m.status ?? 'open'), hold: m.legal_hold?.on === true, tag: m.legal_hold?.tag }]),
  );
}

// The build's test results (scripts/test-evidence.ts).
export interface TestEvidence {
  at: string;
  files: Record<string, { passed: number; failed: number; skipped: number; tests: { name: string; result: string }[] }>;
}

export function loadTestEvidence(file: string): TestEvidence | undefined {
  return existsSync(file) ? (JSON.parse(readFileSync(file, 'utf8')) as TestEvidence) : undefined;
}

export interface WorkspaceData {
  site: Site;
  register: Map<string, RegisterEntry> | undefined;
  tests: TestEvidence | undefined;
}

// ---- Routes ---------------------------------------------------------------

export interface WorkspaceContext {
  method: string;
  parts: string[];
  query: URLSearchParams;
  persona: Persona | undefined;
  ref: string | undefined;
  store: Store;
  log: Audit;
  matters: Matter[];
  buildId: string;
  data: WorkspaceData;
  page: (status: number, title: string, body: string, persona?: Persona) => void;
  send: (status: number, type: string, body: string | Buffer, extra?: Record<string, string>) => void;
  redirect: (to: string) => void;
  notFound: () => void;
}

export const EVENT_LIMIT = 200;

// Returns true when the request was the workspace's.
export async function handleWorkspaceRoutes(ctx: WorkspaceContext): Promise<boolean> {
  const { parts, persona } = ctx;
  if (parts[0] !== 'audit') return false;
  if (ctx.method !== 'GET') {
    ctx.send(405, 'text/plain', 'Method not allowed', { Allow: 'GET' });
    return true;
  }
  if (!persona) {
    ctx.redirect('/');
    return true;
  }
  if (persona.role !== 'auditor') {
    ctx.notFound();
    return true;
  }
  const viewed = (detail: string) => ctx.log('audit.viewed', { persona: persona.id, session: ctx.ref, detail });

  if (parts.length === 1) {
    const matterIds = ctx.matters.map((m) => m.id);
    const [holds, productions, links, approvals] = await Promise.all([
      ctx.store.containerHolds(matterIds),
      ctx.store.allProductions(),
      ctx.store.allLinks(),
      ctx.store.allApprovals(),
    ]);
    viewed('workspace');
    ctx.page(200, 'Audit workspace', workspacePage(ctx, holds, productions, links, approvals), persona);
    return true;
  }

  if (parts.length === 2 && parts[1] === 'events') {
    const known = new Set(ctx.matters.map((m) => m.id));
    const matter = ctx.query.get('matter') ?? '';
    const event = ctx.query.get('event') ?? '';
    const filter = {
      limit: EVENT_LIMIT,
      matter: known.has(matter) ? matter : undefined,
      event: AUDIT_EVENTS.includes(event as AuditEvent) ? event : undefined,
    };
    const events = await ctx.store.auditEvents(filter);
    viewed(`events${filter.matter ? ` matter=${filter.matter}` : ''}${filter.event ? ` event=${filter.event}` : ''}`);
    ctx.page(200, 'Audit events', eventsPage(ctx.matters, filter, events), persona);
    return true;
  }

  if (parts[1] === 'site') {
    // Only the pages the package holds: the map is the allow-list, so a
    // ".." or an encoded path simply isn't in it.
    const key = parts.length === 2 ? 'index.html' : parts.slice(2).join('/');
    const p = ctx.data.site.pages.get(key);
    if (!p) {
      ctx.notFound();
      return true;
    }
    viewed(`site ${key}`);
    ctx.send(200, p.type, p.body, { 'Content-Security-Policy': p.csp });
    return true;
  }

  ctx.notFound();
  return true;
}

// Every event the app writes (src/audit.ts), for the filter.
export const AUDIT_EVENTS: AuditEvent[] = [
  'persona.selected',
  'session.ended',
  'matter.viewed',
  'document.viewed',
  'document.coded',
  'wall.denied',
  'production.built',
  'production.viewed',
  'production.approved',
  'link.issued',
  'link.revoked',
  'link.expired',
  'link.denied',
  'link.opened',
  'production.downloaded',
  'audit.viewed',
];

// ---- Pages ----------------------------------------------------------------

function when(iso: string): string {
  return `${esc(iso.replace('T', ' ').slice(0, 19))} UTC`;
}

function controls(...ids: string[]): string {
  return `<p class="note">Supports ${ids.map((id) => `<code>${esc(id)}</code>`).join(', ')}</p>`;
}

function siteSection(ctx: WorkspaceContext): string {
  const { site } = ctx.data;
  if (!site.pages.has('index.html')) {
    return '<h2>The compliance site</h2><p class="warn">Not in this package (a local run): the pipeline packages it with every build.</p>';
  }
  // The build ID ends with the commit's first seven characters.
  const buildCommit = ctx.buildId.split('-').at(-1) ?? '';
  const same = site.commit !== undefined && buildCommit.length === 7 && site.commit.startsWith(buildCommit);
  return `<h2>The compliance site</h2>
<p><a href="/audit/site/index.html">Open the compliance site</a>: choose a framework, then its matrix, each control, its
implementation statement, policies, procedures and evidence.</p>
<p class="note">Built from commit <code>${esc(site.commit?.slice(0, 7) ?? 'unknown')}</code>${same ? ', the same commit as this build of the app' : ''}.
${site.pages.size} pages.</p>`;
}

function testsSection(tests: TestEvidence | undefined, buildId: string): string {
  if (!tests) return '<h2>This build\'s tests</h2><p class="warn">No test evidence in this package (a local run).</p>';
  const rows = Object.entries(tests.files)
    .map(([file, f]) => {
      const total = f.passed + f.failed + f.skipped;
      return `<tr><td><code>${esc(file)}</code></td><td>${esc(f.passed)} of ${esc(total)}</td><td>${esc(f.failed)}</td><td>${esc(f.skipped)}</td></tr>`;
    })
    .join('\n');
  const wall = tests.files['wall.test.ts'];
  const wallLine = wall
    ? `<p>The ethical-wall test - every persona against every document of every matter: <strong>${esc(wall.passed)} passed, ${esc(wall.failed)} failed</strong>.</p>`
    : '<p class="warn">The ethical-wall test is missing from this build\'s results.</p>';
  return `<h2>This build's tests</h2>
${wallLine}
<p class="note">Build <code>${esc(buildId)}</code>, tested ${when(tests.at)}. A build with a failed test is never packaged, so a running build's tests all passed. Skipped: the integration tests, which run against Azure after each deploy.</p>
<table><thead><tr><th>Test file</th><th>Passed</th><th>Failed</th><th>Skipped</th></tr></thead><tbody>
${rows}
</tbody></table>
${controls('AC-3', 'AC-4', 'SOD-09')}`;
}

function holdCell(state: HoldState | undefined, live: boolean): string {
  if (!live) return '<span class="note">no Azure storage in this environment</span>';
  if (!state) return '<span class="warn">not read</span>';
  if ('error' in state) return `<span class="warn">${esc(state.error)}</span>`;
  if (!state.exists) return 'container gone (disposed)';
  return state.legalHold ? '<strong>held</strong>' : 'not held';
}

function holdsMatch(entry: RegisterEntry | undefined, state: HoldState | undefined): boolean | undefined {
  if (!entry || !state || 'error' in state) return undefined;
  if (entry.status === 'disposed') return !state.exists;
  return state.exists && state.legalHold === entry.hold;
}

function holdsSection(matters: Matter[], register: WorkspaceData['register'], holds: Map<string, HoldState> | undefined): string {
  if (!register) return '<h2>Legal holds</h2><p class="warn">No matter register in this package (a local run).</p>';
  const live = holds !== undefined;
  const ids = [...new Set([...register.keys(), ...matters.map((m) => m.id)])].sort();
  const rows = ids
    .map((id) => {
      const entry = register.get(id);
      const match = holdsMatch(entry, holds?.get(id));
      const matchCell = !live ? '' : `<td>${match === undefined ? '<span class="warn">unknown</span>' : match ? 'yes' : '<strong class="warn">NO</strong>'}</td>`;
      return `<tr><td>${esc(id)}</td><td>${esc(entry?.status ?? 'not registered')}</td><td>${entry?.hold ? `on (<code>${esc(entry.tag ?? '')}</code>)` : 'off'}</td><td>${holdCell(holds?.get(id), live)}</td>${matchCell}</tr>`;
    })
    .join('\n');
  return `<h2>Legal holds</h2>
<p>The register (<code>terraform/environments/prod-matters.json</code>, changed only by pull request on the client's instruction) next to each
matter container's hold as Azure reports it now. A hold is enforced by Azure, not by this app.</p>
<table><thead><tr><th>Matter</th><th>Status</th><th>Register: hold</th><th>Azure, now</th>${live ? '<th>Match</th>' : ''}</tr></thead><tbody>
${rows}
</tbody></table>
${controls('SI-12', 'SOD-07')}`;
}

function productionsSection(productions: ProductionRecord[], links: LinkRecord[], approvals: ApprovalRecord[]): string {
  if (productions.length === 0) {
    return `<h2>Productions</h2><p>No productions yet.</p>${controls('SOD-06')}`;
  }
  const now = Date.now();
  const rows = productions
    .map((p) => {
      const approval = approvals.find((a) => a.productionId === p.productionId && a.manifestSha256 === p.manifestSha256);
      const own = links.filter((l) => l.productionId === p.productionId);
      const count = (s: string) => own.filter((l) => linkState(l, now) === s).length;
      const downloads = own.reduce((n, l) => n + l.downloads, 0);
      const files = p.files.map((f) => `<li><code>${esc(f.fileName)}</code> <span class="hash">${esc(f.sha256)}</span></li>`).join('');
      return `<tr><td>${esc(p.productionId)}</td><td>${esc(p.batesFirst)}-${esc(p.batesLast)}</td><td>${esc(p.documents)} / ${esc(p.withheld)}</td>
<td>${esc(p.builtBy)}, ${when(p.at)}</td><td>${approval ? `${esc(approval.approvedBy)}, ${when(approval.at)}` : '<span class="warn">not approved</span>'}</td>
<td>${esc(own.length)} issued: ${esc(count('active'))} active, ${esc(count('revoked'))} revoked, ${esc(count('expired'))} expired</td><td>${esc(downloads)}</td>
<td><details><summary>${esc(p.files.length)} files</summary><p>Manifest <span class="hash">${esc(p.manifestSha256)}</span></p><ul>${files}</ul></details></td></tr>`;
    })
    .join('\n');
  return `<h2>Productions</h2>
<p>Every production: who built it (the case manager), who approved that exact manifest (the client's attorney - never the same
person), its links and downloads. From the append-only ledger: no row here can have been changed. Numbers are Bates numbers
(<code>DW000001</code> onwards per matter).</p>
<table><thead><tr><th>Production</th><th>Bates</th><th>Produced / withheld</th><th>Built</th><th>Approved</th><th>Links</th><th>Downloads</th><th>Files and SHA-256</th></tr></thead><tbody>
${rows}
</tbody></table>
${controls('SOD-06')}`;
}

// The certificates themselves are a register in the compliance site
// (REG-DISPOSITION), for every environment: dev's canary was the first.
const CERTIFICATES = 'docs/REG-DISPOSITION.html';

function certificatesSection(register: WorkspaceData['register'], site: Site): string {
  const disposed = register ? [...register].filter(([, e]) => e.status === 'disposed').map(([id]) => id) : [];
  const where = site.pages.has(CERTIFICATES)
    ? `<a href="/audit/site/${CERTIFICATES}">the certificate register</a>`
    : 'the certificate register (REG-DISPOSITION, in the compliance site)';
  const body = disposed.length
    ? `<p>Disposed matters: ${disposed.map((id) => `<code>${esc(id)}</code>`).join(', ')}. Their certificates are in ${where}.</p>`
    : `<p>No matter in this register has been disposed. Certificates from every environment are in ${where}: the first, DW-CERT-0001, is for dev's canary matter.</p>`;
  return `<h2>Destruction certificates</h2>${body}${controls('MP-6', 'SOD-08')}`;
}

function workspacePage(
  ctx: WorkspaceContext,
  holds: Map<string, HoldState> | undefined,
  productions: ProductionRecord[],
  links: LinkRecord[],
  approvals: ApprovalRecord[],
): string {
  return `<h1>Audit workspace</h1>
<p>Pick a standard in the compliance site and follow it down to each control; the evidence below comes live from this platform.
No document content is shown to the auditor: document IDs and SHA-256s only (open one and you get 404, and an audit event).
Everything you view here is logged too.</p>
${siteSection(ctx)}
<h2>Audit events</h2>
<p><a href="/audit/events">Who saw what, and every refused attempt</a>: persona, matter, document ID and time - never content.</p>
${controls('AU-2', 'AU-12', 'HIPAA access logging', 'FERPA disclosure records')}
${testsSection(ctx.data.tests, ctx.buildId)}
${holdsSection(ctx.matters, ctx.data.register, holds)}
${productionsSection(productions, links, approvals)}
${certificatesSection(ctx.data.register, ctx.data.site)}`;
}

function eventsPage(matters: Matter[], filter: { matter?: string | undefined; event?: string | undefined }, events: AuditRecord[]): string {
  const option = (value: string, label: string, selected: boolean) => `<option value="${esc(value)}"${selected ? ' selected' : ''}>${esc(label)}</option>`;
  const matterOptions = [option('', 'All matters', !filter.matter), ...matters.map((m) => option(m.id, m.id, filter.matter === m.id))].join('');
  const eventOptions = [option('', 'All events', !filter.event), ...AUDIT_EVENTS.map((e) => option(e, e, filter.event === e))].join('');
  const rows = events
    .map(
      (e) => `<tr><td>${when(e.at)}</td><td><code>${esc(e.event)}</code></td><td>${esc(e.persona ?? '')}</td><td>${esc(e.matter ?? '')}</td><td>${esc(e.document ?? '')}</td><td>${esc(e.detail ?? '')}</td><td class="hash">${esc(e.session ?? '')}</td></tr>`,
    )
    .join('\n');
  return `<p><a href="/audit">Audit workspace</a></p>
<h1>Audit events</h1>
<form class="filter" method="get" action="/audit/events">
  <label>Matter <select name="matter">${matterOptions}</select></label>
  <label>Event <select name="event">${eventOptions}</select></label>
  <button type="submit">Show</button>
</form>
<p class="note">The newest ${EVENT_LIMIT} at most, from the append-only ledger. "Session" is a short reference to a sign-in, never its ID.</p>
${events.length ? `<table><thead><tr><th>When</th><th>Event</th><th>Persona</th><th>Matter</th><th>Document</th><th>Detail</th><th>Session</th></tr></thead><tbody>
${rows}
</tbody></table>` : '<p>No events match.</p>'}`;
}
