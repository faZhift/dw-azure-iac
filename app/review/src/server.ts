// The review app's HTTP server (stage 07, design section 5). Node's own
// http module: no framework, no runtime dependency in this PR.

import { readFileSync } from 'node:fs';
import { createServer, type IncomingMessage, type Server, type ServerResponse } from 'node:http';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import { type Audit, makeAudit } from './audit.ts';
import { type Config, loadConfig } from './config.ts';
import { type Matter, loadMatters } from './data.ts';
import { documentPage, homePage, layout, matterPage, notFoundPage, signInPage } from './html.ts';
import { type Persona, buildPersonas } from './personas.ts';
import {
  MemorySessions,
  type Session,
  clearedCookieHeader,
  cookieHeader,
  readSessionCookie,
  sessionRef,
} from './sessions.ts';
import { canViewDocument, matterAccess } from './wall.ts';

const CSS = readFileSync(fileURLToPath(new URL('../static/app.css', import.meta.url)), 'utf8');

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

export interface AppOptions {
  config: Config;
  matters: Matter[];
  audit?: Audit;
}

export function createReviewServer({ config, matters, audit = makeAudit(config.buildId) }: AppOptions): Server {
  const personas = buildPersonas(matters);
  const personaById = new Map(personas.map((p) => [p.id, p]));
  const matterById = new Map(matters.map((m) => [m.id, m]));
  const sessions = new MemorySessions();
  const headers = baseHeaders(config.buildId);

  function send(res: ServerResponse, status: number, type: string, body: string, extra: Record<string, string> = {}) {
    res.writeHead(status, { ...headers, 'Content-Type': type, ...extra });
    res.end(body);
  }

  function page(res: ServerResponse, status: number, title: string, body: string, persona?: Persona) {
    send(res, status, 'text/html; charset=utf-8', layout({ title, body, persona, drillMode: config.drillMode }));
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
    if (method === 'GET' && path === '/static/app.css') {
      send(res, 200, 'text/css; charset=utf-8', CSS, { 'Cache-Control': 'public, max-age=3600' });
      return;
    }

    const sid = readSessionCookie(req.headers.cookie);
    const session: Session | undefined = sessions.get(sid);
    const persona = session ? personaById.get(session.personaId) : undefined;
    const ref = session ? sessionRef(session.id) : undefined;

    if (method === 'POST' && path === '/session') {
      if (!sameOrigin(req)) return send(res, 403, 'text/plain', 'Forbidden');
      const form = await readForm(req);
      const chosen = form ? personaById.get(form.get('persona') ?? '') : undefined;
      if (!chosen) return send(res, 400, 'text/plain', 'Unknown persona');
      // A new persona is always a new session.
      sessions.end(sid);
      const fresh = sessions.create(chosen.id);
      audit('persona.selected', { persona: chosen.id, session: sessionRef(fresh.id) });
      return redirect(res, '/', { 'Set-Cookie': cookieHeader(fresh.id) });
    }
    if (method === 'POST' && path === '/session/end') {
      if (!sameOrigin(req)) return send(res, 403, 'text/plain', 'Forbidden');
      if (session) audit('session.ended', { persona: session.personaId, session: ref });
      sessions.end(sid);
      return redirect(res, '/', { 'Set-Cookie': clearedCookieHeader() });
    }
    if (method !== 'GET') return send(res, 405, 'text/plain', 'Method not allowed', { Allow: 'GET, POST' });

    if (path === '/') {
      if (!persona) return page(res, 200, 'Sign in', signInPage(personas));
      const visible = matters.filter((m) => matterAccess(persona, m.id) !== 'none');
      return page(res, 200, 'Matters', homePage(persona, visible), persona);
    }

    const parts = path.split('/').filter(Boolean);
    if (parts[0] !== 'matters' || (parts.length !== 2 && !(parts.length === 4 && parts[2] === 'documents'))) {
      return notFound(res, persona);
    }
    if (!persona) return redirect(res, '/');
    const matterId = parts[1] ?? '';
    const matter = matterById.get(matterId);
    const access = matter ? matterAccess(persona, matter.id) : 'none';
    if (!matter || access === 'none') {
      if (matter) audit('wall.denied', { persona: persona.id, session: ref, matter: matter.id });
      return notFound(res, persona);
    }

    if (parts.length === 2) {
      audit('matter.viewed', { persona: persona.id, session: ref, matter: matter.id });
      return page(res, 200, matter.id, matterPage(matter, access, matter.documents), persona);
    }

    const doc = matter.documents.find((d) => d.id === parts[3]);
    if (!doc || !canViewDocument(persona, doc)) {
      if (doc) audit('wall.denied', { persona: persona.id, session: ref, matter: matter.id, document: doc.id });
      return notFound(res, persona);
    }
    audit('document.viewed', { persona: persona.id, session: ref, matter: matter.id, document: doc.id });
    return page(res, 200, doc.id, documentPage(matter, doc), persona);
  }

  return createServer((req, res) => {
    handle(req, res).catch((err: unknown) => {
      // Never the error's details to the client; the log has them.
      process.stderr.write(`request failed: ${err instanceof Error ? err.stack : String(err)}\n`);
      if (!res.headersSent) send(res, 500, 'text/plain', 'Internal error');
      else res.end();
    });
  });
}

// Started directly (npm start, or App Service's startup command).
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const config = loadConfig();
  const matters = loadMatters(config.dataDir);
  createReviewServer({ config, matters }).listen(config.port, () => {
    process.stdout.write(
      JSON.stringify({ time: new Date().toISOString(), event: 'started', build: config.buildId, matters: matters.length }) + '\n',
    );
  });
}
