// The productions' routes (PR 07-8d2, design section 5.4).
//
//   GET  /matters/<m>/productions           case manager, the client's attorney
//   POST /matters/<m>/productions           case manager: build
//   GET  /productions/<id>                  case manager, the client's attorney
//   POST /productions/<id>/approval         the client's attorney (SOD-06)
//   POST /productions/<id>/links            case manager, once approved: issue
//   POST /links/<link>/revocation           case manager
//   GET  /receive/<link>                    anyone with the link: the access-code form
//   POST /receive/<link>                    the access code -> a receiving session
//   GET  /receive/<link>/files/<file>       a download, checked against its SHA-256
//
// The access code never appears in a URL: App Service's request log
// records every path and query (PR 07-8d1 pre-flight). It travels in a
// form body, and is stored only as its SHA-256.

import type { IncomingMessage, ServerResponse } from 'node:http';

import type { Audit } from './audit.ts';
import type { DrMode } from './config.ts';
import type { Matter } from './data.ts';
import { notFoundPage } from './html.ts';
import {
  type ProductionAccess,
  isApproved,
  linkGonePage,
  linkIssuedPage,
  linkState,
  productionPage,
  productionsOffPage,
  productionsPage,
  receiveCodePage,
  receiveFilesPage,
} from './production-pages.ts';
import {
  LINK_DEFAULT_DAYS,
  LINK_MAX_DAYS,
  ProductionError,
  RECEIVING_SESSION_MS,
  buildProduction,
  codeMatches,
  newAccessCode,
  newLinkId,
  planProduction,
  producedSoFar,
  sha256,
} from './productions.ts';
import type { Persona } from './personas.ts';
import { RECEIVE_COOKIE, readSessionCookie, receiveCookieHeader, sessionRef } from './sessions.ts';
import { ConflictError, type Store } from './store.ts';
import { matterAccess } from './wall.ts';

export interface ProductionContext {
  req: IncomingMessage;
  res: ServerResponse;
  method: string;
  parts: string[];
  persona: Persona | undefined;
  ref: string | undefined;
  store: Store;
  log: Audit;
  matterById: Map<string, Matter>;
  drMode: DrMode;
  page: (status: number, title: string, body: string, persona?: Persona) => void;
  send: (status: number, type: string, body: string | Buffer, extra?: Record<string, string>) => void;
  redirect: (to: string, extra?: Record<string, string>) => void;
  sameOrigin: () => boolean;
  readForm: () => Promise<URLSearchParams | undefined>;
}

export function productionAccess(p: Persona, matterId: string): ProductionAccess | undefined {
  const access = matterAccess(p, matterId);
  if (p.role === 'case-manager' && access !== 'none') return 'manage';
  if (p.role === 'client-attorney' && access === 'full') return 'approve';
  return undefined;
}

// The receiving party's address as App Service passes it on
// (X-Forwarded-For: "address:port"), kept only in the downloads ledger.
// The LAST entry: a client may send its own X-Forwarded-For, which App
// Service's front end keeps and appends the real address to, so the first
// entry is whatever the client chose (found 2026-10-26, showcase
// pre-flight). Nothing else sits in front of the app, so the last entry is
// always the front end's own.
export function clientAddress(req: Pick<IncomingMessage, 'headers' | 'socket'>): string | null {
  const forwarded = String(req.headers['x-forwarded-for'] ?? '').split(',').at(-1)?.trim();
  const raw = forwarded || req.socket.remoteAddress || '';
  const address = raw
    .replace(/^(\d+\.\d+\.\d+\.\d+):\d+$/, '$1') // 203.0.113.5:51234
    .replace(/^\[([0-9a-fA-F:.]+)\]:\d+$/, '$1'); // [2001:db8::5]:51234
  return address ? address.slice(0, 64) : null;
}

function isProductionPath(parts: string[]): boolean {
  const [a, , c] = parts;
  return (
    (a === 'matters' && parts.length === 3 && c === 'productions') ||
    (a === 'productions' && (parts.length === 2 || (parts.length === 3 && (c === 'approval' || c === 'links')))) ||
    (a === 'links' && parts.length === 3 && c === 'revocation') ||
    (a === 'receive' && (parts.length === 2 || (parts.length === 4 && c === 'files')))
  );
}

// Handles the request if it is one of the routes above; false otherwise.
export async function handleProductionRoutes(ctx: ProductionContext): Promise<boolean> {
  const { parts, method } = ctx;
  if (!isProductionPath(parts)) return false;
  if (ctx.drMode !== 'off') {
    ctx.page(503, 'Productions are off', productionsOffPage(ctx.drMode), ctx.persona);
    return true;
  }
  if (parts[0] === 'receive') {
    await receive(ctx);
    return true;
  }
  if (method !== 'GET' && method !== 'POST') {
    ctx.send(405, 'text/plain', 'Method not allowed', { Allow: 'GET, POST' });
    return true;
  }
  if (method === 'POST' && !ctx.sameOrigin()) {
    ctx.send(403, 'text/plain', 'Forbidden');
    return true;
  }
  const persona = ctx.persona;
  if (!persona) {
    ctx.redirect('/');
    return true;
  }
  const notFound = () => ctx.page(404, 'Not found', notFoundPage(), persona);

  // ---- A matter's productions ------------------------------------------
  if (parts[0] === 'matters') {
    const matter = ctx.matterById.get(parts[1] ?? '');
    const access = matter ? productionAccess(persona, matter.id) : undefined;
    if (!matter || !access) {
      if (matter) ctx.log('wall.denied', { persona: persona.id, session: ctx.ref, matter: matter.id, detail: 'productions' });
      notFound();
      return true;
    }
    if (method === 'POST') {
      if (access !== 'manage') return (notFound(), true);
      try {
        const p = await buildProduction(ctx.store, matter, persona.id, ctx.ref ?? '');
        ctx.log('production.built', {
          persona: persona.id,
          session: ctx.ref,
          matter: matter.id,
          detail: `${p.productionId} ${p.documents} produced ${p.withheld} withheld manifest ${p.manifestSha256}`,
        });
        ctx.redirect(`/productions/${p.productionId}`);
      } catch (err) {
        if (err instanceof ProductionError) ctx.send(400, 'text/plain', err.message);
        else if (err instanceof ConflictError) ctx.send(409, 'text/plain', 'Another production of this matter was built at the same moment. Build again.');
        else throw err;
      }
      return true;
    }
    if (method !== 'GET') return (ctx.send(405, 'text/plain', 'Method not allowed', { Allow: 'GET, POST' }), true);
    const earlier = await ctx.store.productions(matter.id);
    const plan = planProduction(matter, await ctx.store.latestCodings(matter.id), producedSoFar(earlier));
    const rows = [];
    for (const production of earlier) {
      const approved = isApproved(production, await ctx.store.approvals(production.productionId));
      rows.push({ production, approved, links: (await ctx.store.links(production.productionId)).length });
    }
    ctx.page(200, `${matter.id} productions`, productionsPage(matter, access, plan, rows), persona);
    return true;
  }

  // ---- One production --------------------------------------------------
  if (parts[0] === 'productions') {
    const production = await ctx.store.production(parts[1] ?? '');
    const access = production ? productionAccess(persona, production.matterId) : undefined;
    if (!production || !access) {
      if (production) {
        ctx.log('wall.denied', { persona: persona.id, session: ctx.ref, matter: production.matterId, detail: production.productionId });
      }
      notFound();
      return true;
    }
    const pid = production.productionId;
    const approvals = await ctx.store.approvals(pid);
    if (parts.length === 2) {
      if (method !== 'GET') return (ctx.send(405, 'text/plain', 'Method not allowed', { Allow: 'GET' }), true);
      ctx.log('production.viewed', { persona: persona.id, session: ctx.ref, matter: production.matterId, detail: pid });
      ctx.page(200, pid, productionPage(production, access, approvals, await ctx.store.links(pid)), persona);
      return true;
    }
    if (method !== 'POST') return (ctx.send(405, 'text/plain', 'Method not allowed', { Allow: 'POST' }), true);
    if (parts[2] === 'approval') {
      // SOD-06: only the client's attorney approves; the case manager builds.
      if (access !== 'approve') return (notFound(), true);
      if (!isApproved(production, approvals)) {
        await ctx.store.recordApproval({
          productionId: pid,
          manifestSha256: production.manifestSha256,
          approvedBy: persona.id,
          sessionRef: ctx.ref ?? '',
        });
        ctx.log('production.approved', {
          persona: persona.id,
          session: ctx.ref,
          matter: production.matterId,
          detail: `${pid} manifest ${production.manifestSha256}`,
        });
      }
      ctx.redirect(`/productions/${pid}`);
      return true;
    }
    // Issue a link.
    if (access !== 'manage') return (notFound(), true);
    if (!isApproved(production, approvals)) {
      ctx.send(409, 'text/plain', 'Not approved by the client yet: a link can be issued only after the approval (SOD-06).');
      return true;
    }
    const form = await ctx.readForm();
    const days = Number(form?.get('days') ?? LINK_DEFAULT_DAYS);
    if (!Number.isInteger(days) || days < 1 || days > LINK_MAX_DAYS) {
      ctx.send(400, 'text/plain', `A link lasts 1 to ${LINK_MAX_DAYS} days.`);
      return true;
    }
    const linkId = newLinkId();
    const code = newAccessCode();
    const expiresAt = new Date(Date.now() + days * 24 * 60 * 60 * 1000).toISOString();
    await ctx.store.recordLink({ linkId, productionId: pid, codeSha256: sha256(code), expiresAt, issuedBy: persona.id, sessionRef: ctx.ref ?? '' });
    ctx.log('link.issued', { persona: persona.id, session: ctx.ref, matter: production.matterId, detail: `${linkId} for ${pid}, expires ${expiresAt}` });
    const url = `https://${ctx.req.headers.host ?? 'localhost'}/receive/${linkId}`;
    ctx.page(200, 'Link issued', linkIssuedPage(production, url, code, expiresAt), persona);
    return true;
  }

  // ---- Revoke a link ---------------------------------------------------
  const link = await ctx.store.link(parts[1] ?? '');
  const production = link ? await ctx.store.production(link.productionId) : undefined;
  if (!link || !production || productionAccess(persona, production.matterId) !== 'manage' || method !== 'POST') {
    notFound();
    return true;
  }
  if (!link.revokedAt) {
    await ctx.store.recordRevocation(link.linkId, persona.id, ctx.ref ?? '');
    ctx.log('link.revoked', { persona: persona.id, session: ctx.ref, matter: production.matterId, detail: `${link.linkId} for ${production.productionId}` });
  }
  ctx.redirect(`/productions/${production.productionId}`);
  return true;
}

// ---- The receiving party ---------------------------------------------------

async function receive(ctx: ProductionContext): Promise<void> {
  const { parts, method, store } = ctx;
  const link = await store.link(parts[1] ?? '');
  const production = link ? await store.production(link.productionId) : undefined;
  if (!link || !production) {
    ctx.page(404, 'Not found', notFoundPage());
    return;
  }
  const matter = production.matterId;
  const state = linkState(link);
  if (state !== 'active') {
    ctx.log('link.expired', { matter, detail: `${link.linkId} ${state}` });
    ctx.page(410, 'Link no longer valid', linkGonePage(state));
    return;
  }

  const sid = readSessionCookie(ctx.req.headers.cookie, RECEIVE_COOKIE);
  const session = await store.getSession(sid);
  const opened = session?.personaId === `receiving:${link.linkId}`;
  const ref = session ? sessionRef(session.id) : undefined;

  if (parts.length === 2 && method === 'POST') {
    if (!ctx.sameOrigin()) return ctx.send(403, 'text/plain', 'Forbidden');
    const form = await ctx.readForm();
    if (!codeMatches(form?.get('code') ?? '', link.codeSha256)) {
      ctx.log('link.denied', { matter, detail: link.linkId });
      ctx.page(403, 'Access code', receiveCodePage(link.linkId, true));
      return;
    }
    const lifetime = Math.min(RECEIVING_SESSION_MS, Date.parse(link.expiresAt) - Date.now());
    const fresh = await store.createSession(`receiving:${link.linkId}`, lifetime);
    ctx.log('link.opened', { persona: `receiving:${link.linkId}`, session: sessionRef(fresh.id), matter, detail: link.linkId });
    ctx.redirect(`/receive/${link.linkId}`, { 'Set-Cookie': receiveCookieHeader(fresh.id, lifetime) });
    return;
  }
  if (method !== 'GET') return ctx.send(405, 'text/plain', 'Method not allowed', { Allow: 'GET, POST' });

  if (parts.length === 2) {
    if (opened) ctx.page(200, `Production ${production.productionId}`, receiveFilesPage(link.linkId, production, link));
    else ctx.page(200, 'Access code', receiveCodePage(link.linkId, false));
    return;
  }

  // A download.
  if (!opened) return ctx.redirect(`/receive/${link.linkId}`);
  const file = production.files.find((f) => f.fileName === decodeURIComponent(parts[3] ?? ''));
  if (!file) {
    ctx.page(404, 'Not found', notFoundPage());
    return;
  }
  const bytes = await store.readProductionFile(matter, production.productionId, file.fileName);
  if (sha256(bytes) !== file.sha256) {
    // Never hand over a file that changed after it was recorded.
    throw new Error(`${production.productionId}/${file.fileName}: SHA-256 differs from the one recorded when it was produced`);
  }
  await store.recordDownload({ linkId: link.linkId, fileName: file.fileName, sha256: file.sha256, clientAddress: clientAddress(ctx.req) });
  ctx.log('production.downloaded', {
    persona: `receiving:${link.linkId}`,
    session: ref,
    matter,
    detail: `${link.linkId} ${production.productionId}/${file.fileName} ${file.sha256}`,
  });
  const type = file.fileName.endsWith('.csv') ? 'text/csv; charset=utf-8' : 'text/plain; charset=utf-8';
  ctx.send(200, type, bytes, { 'Content-Disposition': `attachment; filename="${file.fileName}"` });
}
