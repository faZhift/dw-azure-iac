// The review app's HTTP server (stage 07, design section 5). Node's own
// http module, no framework. What changes (sessions, coding, the audit
// ledger) and document content come from a Store (src/store.ts): memory in
// test, SQL and the matter account in production (src/azure.ts).

import { existsSync, readFileSync } from 'node:fs';
import { createServer, type IncomingMessage, type Server, type ServerResponse } from 'node:http';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import { type Audit, type AuditEvent, makeAudit } from './audit.ts';
import { type WorkspaceData, handleWorkspaceRoutes, loadRegister, loadTestEvidence } from './audit-workspace.ts';
import { AzureStore } from './azure.ts';
import { type Config, loadConfig } from './config.ts';
import { type DocumentRecord, type Matter, loadMatters } from './data.ts';
import { documentPage, esc, frontDoor, homePage, layout, matterPage, notFoundPage, signInPage } from './html.ts';
import { type Persona, buildPersonas } from './personas.ts';
import { clientAddress, handleProductionRoutes, productionAccess } from './production-routes.ts';
import { RateLimiter } from './ratelimit.ts';
import { clearedCookieHeader, cookieHeader, readSessionCookie, sessionRef } from './sessions.ts';
import { SandboxFullError, SandboxPool } from './sandbox.ts';
import { DirSource, ShowcaseFeed, postureStrip, posturePage, withStrip } from './showcase.ts';
import { loadSite } from './site.ts';
import { type CodingInput, type CodingRecord, MemoryStore, type Store } from './store.ts';
import { makeTokenProvider } from './tokens.ts';
import { type Coding, canViewDocument, matterAccess } from './wall.ts';

// Editions built before W-2 carry the bar's old label; the app's bar
// (src/html.ts) is the one the site pages match.
const NAV_LABELS: [string, string][] = [['href="/posture">Live posture</a>', 'href="/posture">Posture</a>']];

// The audit events of writes, which a sandbox keeps to itself.
const SANDBOXED = new Set<AuditEvent>(['document.coded', 'production.built', 'production.approved', 'link.issued', 'link.revoked', 'link.opened', 'production.downloaded']);

const CSS = readFileSync(fileURLToPath(new URL('../static/app.css', import.meta.url)), 'utf8');

// The showcase's robots.txt: shared by link, not by search (design section
// 7) - except LinkedIn's crawler, which fetches a shared link's page to
// build its preview card (owner, 2026-11-22). Every response still carries
// X-Robots-Tag noindex, so nothing it reads is indexed.
const ROBOTS ='User-agent: LinkedInBot\nAllow: /\n\nUser-agent: *\nDisallow: /\n';

// Every response: no scripts, no framing, no caching of client data, HTTPS
// only, and the build that answered (the smoke test checks it).
function baseHeaders(buildId: string): Record<string, string> {
  return {
    'Content-Security-Policy':
      "default-src 'none'; style-src 'self'; img-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    // same-origin, not no-referrer: under no-referrer browsers send
    // "Origin: null" on form posts, which the forgery check must refuse.
    'Referrer-Policy': 'same-origin',
    'Cache-Control': 'no-store',
    'Strict-Transport-Security': 'max-age=31536000',
    'X-Build-Id': buildId,
  };
}

const MAX_BODY = 4096;

async function readForm(req: IncomingMessage): Promise<URLSearchParams | undefined> {
  let size = 0;
  const chunks: Buffer[] = [];
  for await (const chunk of req) {
    size += (chunk as Buffer).length;
    if (size > MAX_BODY) return undefined;
    chunks.push(chunk as Buffer);
  }
  return new URLSearchParams(Buffer.concat(chunks).toString('utf8'));
}

// A form post must come from this site's own pages (cross-site request
// forgery). Browsers say so themselves with Sec-Fetch-Site; older ones
// name the page's origin in Origin. Either must match - a missing,
// "null" or foreign origin is refused.
function sameOrigin(req: IncomingMessage): boolean {
  const site = req.headers['sec-fetch-site'];
  if (site !== undefined) return site === 'same-origin';
  const origin = req.headers.origin;
  const host = req.headers.host;
  if (!origin || !host || origin === 'null') return false;
  try {
    return new URL(origin).host === host;
  } catch {
    return false;
  }
}

function parseCoding(form: URLSearchParams): CodingInput | undefined {
  const responsive = form.get('responsive') ?? '';
  if (!['', 'responsive', 'not-responsive'].includes(responsive)) return undefined;
  const note = (form.get('note') ?? '').trim();
  if (note.length > 500) return undefined;
  return {
    responsive: responsive === '' ? null : (responsive as CodingInput['responsive']),
    privileged: form.get('privileged') === '1',
    confidential: form.get('confidential') === '1',
    hot: form.get('hot') === '1',
    note,
  };
}

// What the wall needs to know about a document's current coding.
function wallCoding(latest: CodingRecord | undefined): Coding | undefined {
  return latest ? { privileged: latest.privileged, by: latest.persona } : undefined;
}

export interface AppOptions {
  config: Config;
  matters: Matter[];
  store?: Store;
  audit?: Audit;
  workspace?: WorkspaceData; // default: read from the package (config's paths)
  feed?: ShowcaseFeed | undefined; // default: config.posture's container (S-4c), else the package's frozen/ folder (W-2)
  now?: () => number;
}

export function createReviewServer({ config, matters, store = new MemoryStore(), audit, workspace, feed, now = Date.now }: AppOptions): Server {
  // Every store keeps the audit trail: the auditor reads it back (PR 07-8e).
  const log = audit ?? makeAudit(config.buildId, store);
  const workspaceData = workspace ?? {
    site: loadSite(config.siteDir),
    register: loadRegister(config.registerFile),
    tests: loadTestEvidence(config.testEvidenceFile),
  };
  const personas = buildPersonas(matters);
  const personaById = new Map(personas.map((p) => [p.id, p]));
  const matterById = new Map(matters.map((m) => [m.id, m]));
  const headers = baseHeaders(config.buildId);
  // The showcase (ADR-0015): every session works in its own sandbox.
  const sandboxes = config.showcase ? new SandboxPool(store) : undefined;
  const limiter = config.showcase ? new RateLimiter() : undefined;
  // Shared by link, not by search (design section 7).
  if (config.showcase) headers['X-Robots-Tag'] = 'noindex, nofollow';
  // The live posture and the newest public edition (S-4c): this region's
  // public-showcase container, read with the app's own identity. Once the
  // platform is wound down (W-2, ADR-0016) no storage is configured and the
  // package's frozen/ folder takes its place: the final measurement.
  const showcaseFeed =
    feed ??
    (!config.showcase
      ? undefined
      : config.posture && config.azure
        ? new ShowcaseFeed({ ...config.posture, getToken: makeTokenProvider(config.azure.tokenSource) })
        : existsSync(config.frozenDir)
          ? new ShowcaseFeed({ source: new DirSource(config.frozenDir), frozen: true })
          : undefined);
  const frozen = showcaseFeed?.frozen ?? false;
  // Each response's posture strip (layout C): set once per request, so
  // every page on it carries the same one.
  const strips = new WeakMap<ServerResponse, string>();
  // Warm it at start, so the first visitor doesn't wait for the read.
  void showcaseFeed?.latest();

  function send(res: ServerResponse, status: number, type: string, body: string | Buffer, extra: Record<string, string> = {}) {
    res.writeHead(status, { ...headers, 'Content-Type': type, ...extra });
    res.end(body);
  }

  function page(res: ServerResponse, status: number, title: string, body: string, persona?: Persona) {
    send(res, status, 'text/html; charset=utf-8', layout({ title, body, persona, drMode: config.drMode, showcase: config.showcase, strip: strips.get(res) }));
  }

  function redirect(res: ServerResponse, to: string, extra: Record<string, string> = {}) {
    res.writeHead(303, { ...headers, Location: to, ...extra });
    res.end();
  }

  // One answer for "doesn't exist" and "not yours" (design section 5.2):
  // a 404 never confirms that a matter or document exists.
  function notFound(res: ServerResponse, persona?: Persona) {
    page(res, 404, 'Not found', notFoundPage(), persona);
  }

  async function handle(req: IncomingMessage, res: ServerResponse): Promise<void> {
    const url = new URL(req.url ?? '/', 'http://localhost');
    const path = url.pathname;
    const method = req.method ?? 'GET';

    if (method === 'GET' && path === '/health') {
      send(res, 200, 'application/json', JSON.stringify({ status: 'ok', build: config.buildId, matters: matters.length }));
      return;
    }
    // Rate limits (showcase): every request but the health check counts.
    const wait = limiter?.take(clientAddress(req), method === 'POST');
    if (wait !== undefined) return send(res, 429, 'text/plain', 'Too many requests: slow down and try again shortly.', { 'Retry-After': String(wait) });
    if (config.showcase && method === 'GET' && path === '/robots.txt') {
      return send(res, 200, 'text/plain', ROBOTS);
    }
    if (method === 'GET' && path === '/static/app.css') {
      send(res, 200, 'text/css; charset=utf-8', CSS, { 'Cache-Control': 'public, max-age=3600' });
      return;
    }

    if (config.showcase) strips.set(res, postureStrip(await showcaseFeed?.latest(), now(), frozen));

    const sid = readSessionCookie(req.headers.cookie);
    const session = await store.getSession(sid);
    const persona = session ? personaById.get(session.personaId) : undefined;
    const ref = session ? sessionRef(session.id) : undefined;
    // What this request reads and writes: the real store, or - in the
    // showcase - this session's sandbox over it. Its writes are logged as
    // "sandbox", so the audit trail says what was real.
    const view: Store = sandboxes ? sandboxes.view(session?.id) : store;
    const audit: Audit = sandboxes ? (event, fields) => log(event, SANDBOXED.has(event) ? { ...fields, detail: fields.detail ? `sandbox; ${fields.detail}` : 'sandbox' } : fields) : log;

    if (method === 'POST' && path === '/session') {
      if (!sameOrigin(req)) return send(res, 403, 'text/plain', 'Forbidden');
      const form = await readForm(req);
      const chosen = form ? personaById.get(form.get('persona') ?? '') : undefined;
      if (!chosen) return send(res, 400, 'text/plain', 'Unknown persona');
      // A new persona is always a new session (and a fresh sandbox).
      sandboxes?.drop(sid);
      await store.endSession(sid);
      const fresh = await store.createSession(chosen.id);
      log('persona.selected', { persona: chosen.id, session: sessionRef(fresh.id) });
      return redirect(res, '/', { 'Set-Cookie': cookieHeader(fresh.id) });
    }
    if (method === 'POST' && path === '/session/end') {
      if (!sameOrigin(req)) return send(res, 403, 'text/plain', 'Forbidden');
      if (session) log('session.ended', { persona: session.personaId, session: ref });
      sandboxes?.drop(sid);
      await store.endSession(sid);
      return redirect(res, '/', { 'Set-Cookie': clearedCookieHeader() });
    }

    const parts = path.split('/').filter(Boolean);

    // The showcase's public pages (S-3b): the compliance site's public
    // edition, to everyone. The package's page map is the allow-list, as
    // for the auditor's /audit/site; each page keeps its own hash-based
    // policy. Not audited per view: the request log has every request.
    // From S-4c the newest verified snapshot in the evidence account comes
    // first (every deploy refreshes it), the packaged copy as the fallback;
    // the posture strip goes into the page's marker.
    if (config.showcase && parts[0] === 'site' && method === 'GET') {
      const site = (await showcaseFeed?.site()) ?? workspaceData.site;
      const p = site.pages.get(parts.length === 1 ? 'index.html' : parts.slice(1).join('/'));
      if (!p) return notFound(res, persona);
      return send(res, 200, p.type, withStrip(p, strips.get(res) ?? '', NAV_LABELS), { 'Content-Security-Policy': p.csp });
    }
    if (config.showcase && method === 'GET' && path === '/posture') {
      const latest = await showcaseFeed?.latest();
      return page(res, 200, 'Posture', posturePage(latest, latest ? await showcaseFeed!.history(30) : [], now(), frozen), persona);
    }

    // Productions and the receiving party's link (src/production-routes.ts).
    const handled = await handleProductionRoutes({
      req,
      res,
      method,
      parts,
      persona,
      ref,
      store: view,
      log: audit,
      matterById,
      drMode: config.drMode,
      page: (status, title, body, p) => page(res, status, title, body, p),
      send: (status, type, body, extra) => send(res, status, type, body, extra),
      redirect: (to, extra) => redirect(res, to, extra),
      sameOrigin: () => sameOrigin(req),
      readForm: () => readForm(req),
    });
    if (handled) return;

    // The audit workspace (src/audit-workspace.ts): the auditor only.
    const audited = await handleWorkspaceRoutes({
      method,
      parts,
      query: url.searchParams,
      persona,
      ref,
      store: view,
      log: audit,
      matters,
      buildId: config.buildId,
      data: workspaceData,
      page: (status, title, body, p) => page(res, status, title, body, p),
      send: (status, type, body, extra) => send(res, status, type, body, extra),
      redirect: (to) => redirect(res, to),
      notFound: () => notFound(res, persona),
    });
    if (audited) return;
    const isCoding = method === 'POST' && parts.length === 5 && parts[0] === 'matters' && parts[2] === 'documents' && parts[4] === 'coding';
    if (method !== 'GET' && !isCoding) return send(res, 405, 'text/plain', 'Method not allowed', { Allow: 'GET, POST' });

    if (path === '/' && method === 'GET') {
      if (!persona) return page(res, 200, config.showcase ? 'DW Security Services' : 'Sign in', (config.showcase ? frontDoor() : '') + signInPage(personas, config.showcase));
      const visible = matters.filter((m) => matterAccess(persona, m.id) !== 'none');
      return page(res, 200, 'Matters', homePage(persona, visible), persona);
    }

    const isMatter = parts.length === 2;
    const isDocument = parts.length === 4 && parts[2] === 'documents';
    if (parts[0] !== 'matters' || !(isMatter || isDocument || isCoding)) return notFound(res, persona);
    if (!persona) return redirect(res, '/');

    const matter = matterById.get(parts[1] ?? '');
    const access = matter ? matterAccess(persona, matter.id) : 'none';
    if (!matter || access === 'none') {
      if (matter) log('wall.denied', { persona: persona.id, session: ref, matter: matter.id });
      return notFound(res, persona);
    }

    if (isMatter) {
      const latest = await view.latestCodings(matter.id);
      // A reviewer's list leaves out what the wall hides from them
      // (a document coded privileged by someone else).
      const docs =
        access === 'full' ? matter.documents.filter((d) => canViewDocument(persona, d, wallCoding(latest.get(d.id)))) : matter.documents;
      log('matter.viewed', { persona: persona.id, session: ref, matter: matter.id });
      const productions = productionAccess(persona, matter.id)
        ? `<p><a href="/matters/${esc(matter.id)}/productions">Productions</a></p>`
        : '';
      const latestShown = access === 'full' || persona.role === 'case-manager' ? latest : new Map();
      return page(res, 200, matter.id, matterPage(matter, access, docs, latestShown) + productions, persona);
    }

    const doc: DocumentRecord | undefined = matter.documents.find((d) => d.id === parts[3]);
    const history = doc ? await view.codingHistory(matter.id, doc.id) : [];
    if (!doc || !canViewDocument(persona, doc, wallCoding(history.at(-1)))) {
      if (doc) log('wall.denied', { persona: persona.id, session: ref, matter: matter.id, document: doc.id });
      return notFound(res, persona);
    }

    if (isCoding) {
      if (!sameOrigin(req)) return send(res, 403, 'text/plain', 'Forbidden');
      const form = await readForm(req);
      const input = form ? parseCoding(form) : undefined;
      if (!input) return send(res, 400, 'text/plain', 'Invalid coding');
      await view.recordCoding({
        ...input,
        matterId: matter.id,
        documentId: doc.id,
        persona: persona.id,
        sessionRef: ref ?? '',
        at: new Date().toISOString(),
      });
      const flags = [input.responsive ?? 'no-call', input.privileged ? 'privileged' : '', input.confidential ? 'confidential' : '', input.hot ? 'hot' : '']
        .filter(Boolean)
        .join(',');
      audit('document.coded', { persona: persona.id, session: ref, matter: matter.id, document: doc.id, detail: flags });
      return redirect(res, `/matters/${matter.id}/documents/${doc.id}`);
    }

    const text = await view.documentText(doc);
    log('document.viewed', { persona: persona.id, session: ref, matter: matter.id, document: doc.id });
    return page(res, 200, doc.id, documentPage(matter, doc, text, history, true), persona);
  }

  return createServer((req, res) => {
    handle(req, res).catch((err: unknown) => {
      if (err instanceof SandboxFullError && !res.headersSent) {
        return page(res, 429, 'Sandbox full', '<h1>This sandbox is full</h1><p>Your changes are kept only in your own sandbox, which has a fixed size. Sign out to start a fresh one.</p>');
      }
      // Never the error's details to the client; the log has them.
      process.stderr.write(`request failed: ${err instanceof Error ? err.stack : String(err)}\n`);
      if (!res.headersSent) send(res, 500, 'text/plain', 'Internal error');
      else res.end();
    });
  });
}

export function storeFor(config: Config): Store {
  if (config.store === 'memory' || !config.azure) return new MemoryStore();
  return new AzureStore({
    sqlServer: config.azure.sqlServer,
    sqlDatabase: config.azure.sqlDatabase,
    storageAccount: config.azure.storageAccount,
    getToken: makeTokenProvider(config.azure.tokenSource),
  });
}

// Started directly (npm start, or App Service's startup command).
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const config = loadConfig();
  const matters = loadMatters(config.dataDir);
  createReviewServer({ config, matters, store: storeFor(config) }).listen(config.port, () => {
    process.stdout.write(
      JSON.stringify({ time: new Date().toISOString(), event: 'started', build: config.buildId, store: config.store, matters: matters.length }) + '\n',
    );
  });
}
