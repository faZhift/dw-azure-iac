// The session cookie (design section 5.1): the browser holds only a random
// session ID; the persona lives on the server (src/store.ts), so there is
// no signing key to keep secret.

import { createHash } from 'node:crypto';

import { SESSION_LIFETIME_MS } from './store.ts';

export const COOKIE = 'dw_session';

// What audit events and coding rows carry instead of the session ID
// itself: enough to follow one session through the log, useless for
// taking it over.
export function sessionRef(id: string): string {
  return createHash('sha256').update(id).digest('hex').slice(0, 12);
}

export function cookieHeader(id: string): string {
  return `${COOKIE}=${id}; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=${SESSION_LIFETIME_MS / 1000}`;
}

export function clearedCookieHeader(): string {
  return `${COOKIE}=; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=0`;
}

export function readSessionCookie(header: string | undefined, cookie = COOKIE): string | undefined {
  for (const part of (header ?? '').split(';')) {
    const [name, ...value] = part.trim().split('=');
    if (name === cookie) return value.join('=') || undefined;
  }
  return undefined;
}

// A receiving party's session (PR 07-8d2): its own cookie, sent only to
// /receive/ pages, so it never replaces a persona's session in the same
// browser - and a persona's cookie never opens a production.
export const RECEIVE_COOKIE = 'dw_receive';

export function receiveCookieHeader(id: string, lifetimeMs: number): string {
  return `${RECEIVE_COOKIE}=${id}; Path=/receive/; HttpOnly; Secure; SameSite=Strict; Max-Age=${Math.floor(lifetimeMs / 1000)}`;
}
