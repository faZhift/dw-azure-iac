// Where the app keeps what changes: sessions, coding and the audit ledger,
// and where it reads document content from (design sections 5.1-5.5).
//   MemoryStore - test (STORE=memory) and local runs: the bundled files,
//                 everything else in memory.
//   AzureStore  - production (src/azure.ts): SQL for sessions, coding and
//                 audit events (append-only ledger tables), the matter
//                 account for document content.

import { createHash, randomBytes } from 'node:crypto';

import type { DocumentRecord } from './data.ts';

export type Responsive = 'responsive' | 'not-responsive';

export interface CodingInput {
  responsive: Responsive | null;
  privileged: boolean;
  confidential: boolean;
  hot: boolean;
  note: string;
}

export interface CodingRecord extends CodingInput {
  matterId: string;
  documentId: string;
  persona: string;
  sessionRef: string;
  at: string; // ISO 8601, UTC
}

export interface SessionRecord {
  id: string;
  personaId: string;
}

export interface AuditRecord {
  at: string;
  event: string;
  persona?: string | undefined;
  session?: string | undefined;
  matter?: string | undefined;
  document?: string | undefined;
  detail?: string | undefined;
}

export interface Store {
  readonly kind: 'memory' | 'azure';
  documentText(doc: DocumentRecord): Promise<string>;
  createSession(personaId: string): Promise<SessionRecord>;
  getSession(id: string | undefined): Promise<SessionRecord | undefined>;
  endSession(id: string | undefined): Promise<void>;
  // Every coding of one document, oldest first: the history is never
  // rewritten, a change is a new row (append-only ledger in SQL).
  codingHistory(matterId: string, documentId: string): Promise<CodingRecord[]>;
  latestCodings(matterId: string): Promise<Map<string, CodingRecord>>;
  recordCoding(record: CodingRecord): Promise<void>;
  recordAudit(record: AuditRecord): Promise<void>;
}

export const SESSION_LIFETIME_MS = 8 * 60 * 60 * 1000;

export function newSessionId(): string {
  return randomBytes(32).toString('hex');
}

// What is stored for a session: a hash of its ID, so a copy of the table
// (a backup, a geo-restored database) can't be used to take one over.
export function sessionKey(id: string): string {
  return createHash('sha256').update(id).digest('hex');
}

export class MemoryStore implements Store {
  readonly kind = 'memory' as const;
  #sessions = new Map<string, { personaId: string; expires: number }>();
  #coding: CodingRecord[] = [];
  readonly audits: AuditRecord[] = [];

  async documentText(doc: DocumentRecord): Promise<string> {
    return doc.text;
  }

  async createSession(personaId: string): Promise<SessionRecord> {
    const id = newSessionId();
    this.#sessions.set(sessionKey(id), { personaId, expires: Date.now() + SESSION_LIFETIME_MS });
    return { id, personaId };
  }

  async getSession(id: string | undefined): Promise<SessionRecord | undefined> {
    if (!id) return undefined;
    const s = this.#sessions.get(sessionKey(id));
    if (!s) return undefined;
    if (s.expires < Date.now()) {
      this.#sessions.delete(sessionKey(id));
      return undefined;
    }
    return { id, personaId: s.personaId };
  }

  async endSession(id: string | undefined): Promise<void> {
    if (id) this.#sessions.delete(sessionKey(id));
  }

  async codingHistory(matterId: string, documentId: string): Promise<CodingRecord[]> {
    return this.#coding.filter((c) => c.matterId === matterId && c.documentId === documentId);
  }

  async latestCodings(matterId: string): Promise<Map<string, CodingRecord>> {
    const latest = new Map<string, CodingRecord>();
    for (const c of this.#coding) if (c.matterId === matterId) latest.set(c.documentId, c);
    return latest;
  }

  async recordCoding(record: CodingRecord): Promise<void> {
    this.#coding.push({ ...record });
  }

  async recordAudit(record: AuditRecord): Promise<void> {
    this.audits.push(record);
  }
}
