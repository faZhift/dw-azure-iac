// Where the app keeps what changes: sessions, coding and the audit ledger,
// and where it reads document content from (design sections 5.1-5.5).
//   MemoryStore - test (STORE=memory) and local runs: the bundled files,
//                 everything else in memory.
//   AzureStore  - production (src/azure.ts): SQL for sessions, coding,
//                 audit events and productions (append-only ledger
//                 tables), the matter account for document content and
//                 produced files.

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

// The auditor's view of the audit ledger (PR 07-8e): newest first.
export interface AuditFilter {
  limit: number;
  matter?: string | undefined;
  event?: string | undefined;
}

// A matter container's hold, read live from Azure (PR 07-8e).
export type HoldState = { exists: boolean; legalHold: boolean; immutabilityPolicy: boolean } | { error: string };

// A production and its files (src/productions.ts, migration 002).
export interface ProductionFile {
  fileName: string;
  documentId: string | null; // null for the privilege log and the manifest
  bates: string | null;
  sha256: string;
  bytes: number;
}

export interface ProductionRecord {
  productionId: string;
  matterId: string;
  batesFirst: number;
  batesLast: number;
  documents: number;
  withheld: number;
  manifestSha256: string;
  builtBy: string;
  sessionRef: string;
  at: string;
  files: ProductionFile[];
}

export interface ApprovalRecord {
  productionId: string;
  manifestSha256: string;
  approvedBy: string;
  sessionRef: string;
  at: string;
}

export interface LinkInput {
  linkId: string;
  productionId: string;
  codeSha256: string; // the access code itself is never stored
  expiresAt: string;
  issuedBy: string;
  sessionRef: string;
}

// A link as read back: its revocation (a row of its own) and how many
// downloads it has had (a count of rows).
export interface LinkRecord extends LinkInput {
  at: string;
  revokedAt: string | null;
  revokedBy: string | null;
  downloads: number;
}

export interface DownloadInput {
  linkId: string;
  fileName: string;
  sha256: string;
  clientAddress: string | null;
}

// A write refused because the thing already exists: a production number
// or file taken by a build at the same moment.
export class ConflictError extends Error {}

export interface Store {
  readonly kind: 'memory' | 'azure';
  documentText(doc: DocumentRecord): Promise<string>;
  // lifetimeMs: a persona's session lasts SESSION_LIFETIME_MS; a
  // receiving party's is shorter (src/productions.ts).
  createSession(personaId: string, lifetimeMs?: number): Promise<SessionRecord>;
  getSession(id: string | undefined): Promise<SessionRecord | undefined>;
  endSession(id: string | undefined): Promise<void>;
  // Every coding of one document, oldest first: the history is never
  // rewritten, a change is a new row (append-only ledger in SQL).
  codingHistory(matterId: string, documentId: string): Promise<CodingRecord[]>;
  latestCodings(matterId: string): Promise<Map<string, CodingRecord>>;
  recordCoding(record: CodingRecord): Promise<void>;
  recordAudit(record: AuditRecord): Promise<void>;
  auditEvents(filter: AuditFilter): Promise<AuditRecord[]>;
  // Each matter container's hold in Azure; undefined where there is no
  // Azure storage (test's memory store).
  containerHolds(matterIds: string[]): Promise<Map<string, HoldState> | undefined>;
  // Productions: every record append-only, files create-only.
  productions(matterId: string): Promise<ProductionRecord[]>;
  production(productionId: string): Promise<ProductionRecord | undefined>;
  allProductions(): Promise<ProductionRecord[]>;
  recordProduction(record: ProductionRecord): Promise<void>;
  writeProductionFile(matterId: string, productionId: string, fileName: string, bytes: Buffer, contentType: string): Promise<void>;
  readProductionFile(matterId: string, productionId: string, fileName: string): Promise<Buffer>;
  approvals(productionId: string): Promise<ApprovalRecord[]>;
  allApprovals(): Promise<ApprovalRecord[]>;
  recordApproval(record: Omit<ApprovalRecord, 'at'>): Promise<void>;
  links(productionId: string): Promise<LinkRecord[]>;
  link(linkId: string): Promise<LinkRecord | undefined>;
  allLinks(): Promise<LinkRecord[]>;
  recordLink(record: LinkInput): Promise<void>;
  recordRevocation(linkId: string, revokedBy: string, sessionRef: string): Promise<void>;
  recordDownload(record: DownloadInput): Promise<void>;
}

export const SESSION_LIFETIME_MS = 8 * 60 * 60 * 1000;
const MEMORY_AUDIT_LIMIT = 10_000;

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
  #productions: ProductionRecord[] = [];
  #files = new Map<string, Buffer>();
  #approvals: ApprovalRecord[] = [];
  #links: (LinkInput & { at: string })[] = [];
  #revocations: { linkId: string; revokedBy: string; at: string }[] = [];
  readonly downloads: (DownloadInput & { at: string })[] = [];
  readonly audits: AuditRecord[] = [];

  async documentText(doc: DocumentRecord): Promise<string> {
    return doc.text;
  }

  async createSession(personaId: string, lifetimeMs = SESSION_LIFETIME_MS): Promise<SessionRecord> {
    const id = newSessionId();
    this.#sessions.set(sessionKey(id), { personaId, expires: Date.now() + lifetimeMs });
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

  // Bounded: the test app runs for days on the memory store.
  async recordAudit(record: AuditRecord): Promise<void> {
    this.audits.push(record);
    if (this.audits.length > MEMORY_AUDIT_LIMIT) this.audits.splice(0, this.audits.length - MEMORY_AUDIT_LIMIT);
  }

  async auditEvents(filter: AuditFilter): Promise<AuditRecord[]> {
    return this.audits
      .filter((a) => (!filter.matter || a.matter === filter.matter) && (!filter.event || a.event === filter.event))
      .slice(-filter.limit)
      .reverse();
  }

  async containerHolds(_matterIds: string[]): Promise<Map<string, HoldState> | undefined> {
    return undefined;
  }

  async productions(matterId: string): Promise<ProductionRecord[]> {
    return this.#productions.filter((p) => p.matterId === matterId);
  }

  async production(productionId: string): Promise<ProductionRecord | undefined> {
    return this.#productions.find((p) => p.productionId === productionId);
  }

  async allProductions(): Promise<ProductionRecord[]> {
    return [...this.#productions];
  }

  async recordProduction(record: ProductionRecord): Promise<void> {
    const clash = this.#productions.some(
      (p) => p.productionId === record.productionId || (p.matterId === record.matterId && p.batesFirst === record.batesFirst),
    );
    if (clash) throw new ConflictError(`${record.productionId} or its first Bates number is already taken`);
    this.#productions.push({ ...record, files: record.files.map((f) => ({ ...f })) });
  }

  async writeProductionFile(matterId: string, productionId: string, fileName: string, bytes: Buffer, _contentType?: string): Promise<void> {
    const key = `${matterId}/${productionId}/${fileName}`;
    if (this.#files.has(key)) throw new ConflictError(`productions/${productionId}/${fileName} already exists`);
    this.#files.set(key, Buffer.from(bytes));
  }

  async readProductionFile(matterId: string, productionId: string, fileName: string): Promise<Buffer> {
    const bytes = this.#files.get(`${matterId}/${productionId}/${fileName}`);
    if (!bytes) throw new Error(`productions/${productionId}/${fileName} not found`);
    return Buffer.from(bytes);
  }

  async approvals(productionId: string): Promise<ApprovalRecord[]> {
    return this.#approvals.filter((a) => a.productionId === productionId);
  }

  async allApprovals(): Promise<ApprovalRecord[]> {
    return [...this.#approvals];
  }

  async recordApproval(record: Omit<ApprovalRecord, 'at'>): Promise<void> {
    this.#approvals.push({ ...record, at: new Date().toISOString() });
  }

  #withState(l: LinkInput & { at: string }): LinkRecord {
    const r = this.#revocations.find((x) => x.linkId === l.linkId);
    return {
      ...l,
      revokedAt: r?.at ?? null,
      revokedBy: r?.revokedBy ?? null,
      downloads: this.downloads.filter((d) => d.linkId === l.linkId).length,
    };
  }

  async links(productionId: string): Promise<LinkRecord[]> {
    return this.#links.filter((l) => l.productionId === productionId).map((l) => this.#withState(l));
  }

  async link(linkId: string): Promise<LinkRecord | undefined> {
    const l = this.#links.find((x) => x.linkId === linkId);
    return l ? this.#withState(l) : undefined;
  }

  async allLinks(): Promise<LinkRecord[]> {
    return this.#links.map((l) => this.#withState(l));
  }

  async recordLink(record: LinkInput): Promise<void> {
    if (this.#links.some((l) => l.linkId === record.linkId)) throw new ConflictError(`link ${record.linkId} exists`);
    this.#links.push({ ...record, at: new Date().toISOString() });
  }

  async recordRevocation(linkId: string, revokedBy: string): Promise<void> {
    this.#revocations.push({ linkId, revokedBy, at: new Date().toISOString() });
  }

  async recordDownload(record: DownloadInput): Promise<void> {
    this.downloads.push({ ...record, at: new Date().toISOString() });
  }
}
