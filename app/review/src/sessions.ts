// Server-side sessions (design section 5.1): the browser holds only a
// random session ID; the persona lives on the server, so there is no
// signing key to keep secret. In memory for test; SQL from PR 07-8c.

import { createHash, randomBytes } from 'node:crypto';

export interface Session {
  id: string;
  personaId: string;
  created: number;
}

const LIFETIME_MS = 8 * 60 * 60 * 1000;
export const COOKIE = 'dw_session';

export class MemorySessions {
  #sessions = new Map<string, Session>();

  create(personaId: string): Session {
    const s = { id: randomBytes(32).toString('hex'), personaId, created: Date.now() };
    this.#sessions.set(s.id, s);
    return s;
  }

  get(id: string | undefined): Session | undefined {
    if (!id) return undefined;
    const s = this.#sessions.get(id);
    if (s && Date.now() - s.created > LIFETIME_MS) {
      this.#sessions.delete(id);
      return undefined;
    }
    return s;
  }

  end(id: string | undefined): void {
    if (id) this.#sessions.delete(id);
  }
}

// What audit events carry instead of the session ID itself: enough to
// follow one session through the log, useless for taking it over.
export function sessionRef(id: string): string {
  return createHash('sha256').update(id).digest('hex').slice(0, 12);
}

export function cookieHeader(id: string): string {
  return `${COOKIE}=${id}; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=${LIFETIME_MS / 1000}`;
}

export function clearedCookieHeader(): string {
  return `${COOKIE}=; Path=/; HttpOnly; Secure; SameSite=Strict; Max-Age=0`;
}

export function readSessionCookie(header: string | undefined): string | undefined {
  for (const part of (header ?? '').split(';')) {
    const [name, ...value] = part.trim().split('=');
    if (name === COOKIE) return value.join('=') || undefined;
  }
  return undefined;
}
