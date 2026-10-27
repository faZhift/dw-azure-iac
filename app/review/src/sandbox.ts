// The visitor sandbox (showcase design section 6, ADR-0015, decision
// S-D2): while SHOWCASE is on, every session - the owner's included
// (2026-10-26) - sees the real platform and changes only its own copy.
//
//   reads    the real store: documents (SHA-256 checked), legal holds,
//            the ledger's coding, productions, approvals, links, audit
//            events - with the session's own changes laid over them
//   writes   coding, productions and their files, approvals, links,
//            revocations and downloads: kept in this session's sandbox,
//            in memory, shown to this session only, gone at sign-out,
//            expiry or a restart - never an append-only ledger row or a
//            blob in a held container (risk R-33)
//   always   sessions and audit events go to the real store: a visit is
//            recorded like any other (AU-2), metadata only
//
// Memory is bounded twice: each sandbox has a byte budget (a full one
// refuses further writes with SandboxFullError - the server answers 429),
// and the pool has a total budget and a count limit, evicting the least
// recently used sandbox first. The B1 plan's platform already uses most
// of its memory (76% at peak, 2026-10-26), so the pool stays small.

import type { DocumentRecord } from './data.ts';
import {
  type ApprovalRecord,
  type AuditFilter,
  type AuditRecord,
  type CodingRecord,
  type DownloadInput,
  type HoldState,
  type LinkInput,
  type LinkRecord,
  MemoryStore,
  type ProductionRecord,
  type SessionRecord,
  type Store,
  sessionKey,
} from './store.ts';

export interface SandboxLimits {
  bytesPerSandbox: number;
  totalBytes: number;
  maxSandboxes: number;
}

export const DEFAULT_SANDBOX_LIMITS: SandboxLimits = {
  bytesPerSandbox: 2 * 1024 * 1024,
  totalBytes: 48 * 1024 * 1024,
  maxSandboxes: 500,
};

export class SandboxFullError extends Error {
  constructor() {
    super('This sandbox is full');
  }
}

// What a write costs against the budgets: its bytes as stored.
function size(value: unknown): number {
  return Buffer.isBuffer(value) ? value.length : Buffer.byteLength(JSON.stringify(value));
}

export class SandboxStore implements Store {
  readonly kind: Store['kind'];
  readonly sandboxed = true;
  #real: Store;
  #own = new MemoryStore();
  #limit: number;
  #onGrow: (bytes: number) => void;
  // A real link's state as this session changed it (never the real one).
  #revoked = new Map<string, { revokedBy: string; at: string }>();
  #downloads = new Map<string, number>();
  bytes = 0;

  constructor(real: Store, bytesPerSandbox: number, onGrow: (bytes: number) => void = () => {}) {
    this.#real = real;
    this.kind = real.kind;
    this.#limit = bytesPerSandbox;
    this.#onGrow = onGrow;
  }

  #charge(...values: unknown[]): void {
    const cost = values.reduce<number>((n, v) => n + size(v), 0);
    if (this.bytes + cost > this.#limit) throw new SandboxFullError();
    this.bytes += cost;
    this.#onGrow(cost);
  }

  // ---- Always real: content, sessions, the audit trail, holds ----------
  documentText(doc: DocumentRecord): Promise<string> {
    return this.#real.documentText(doc);
  }
  createSession(personaId: string, lifetimeMs?: number): Promise<SessionRecord> {
    return this.#real.createSession(personaId, lifetimeMs);
  }
  getSession(id: string | undefined): Promise<SessionRecord | undefined> {
    return this.#real.getSession(id);
  }
  endSession(id: string | undefined): Promise<void> {
    return this.#real.endSession(id);
  }
  recordAudit(record: AuditRecord): Promise<void> {
    return this.#real.recordAudit(record);
  }
  auditEvents(filter: AuditFilter): Promise<AuditRecord[]> {
    return this.#real.auditEvents(filter);
  }
  containerHolds(matterIds: string[]): Promise<Map<string, HoldState> | undefined> {
    return this.#real.containerHolds(matterIds);
  }

  // ---- Coding: the real history, then this session's -------------------
  async codingHistory(matterId: string, documentId: string): Promise<CodingRecord[]> {
    return [...(await this.#real.codingHistory(matterId, documentId)), ...(await this.#own.codingHistory(matterId, documentId))];
  }
  async latestCodings(matterId: string): Promise<Map<string, CodingRecord>> {
    const latest = await this.#real.latestCodings(matterId);
    for (const [doc, c] of await this.#own.latestCodings(matterId)) latest.set(doc, c);
    return latest;
  }
  async recordCoding(record: CodingRecord): Promise<void> {
    this.#charge(record);
    await this.#own.recordCoding(record);
  }

  // ---- Productions: the real ones, then this session's -----------------
  async productions(matterId: string): Promise<ProductionRecord[]> {
    return [...(await this.#real.productions(matterId)), ...(await this.#own.productions(matterId))];
  }
  async production(productionId: string): Promise<ProductionRecord | undefined> {
    return (await this.#own.production(productionId)) ?? this.#real.production(productionId);
  }
  async allProductions(): Promise<ProductionRecord[]> {
    return [...(await this.#real.allProductions()), ...(await this.#own.allProductions())];
  }
  async recordProduction(record: ProductionRecord): Promise<void> {
    this.#charge(record);
    await this.#own.recordProduction(record);
  }
  async writeProductionFile(matterId: string, productionId: string, fileName: string, bytes: Buffer, contentType: string): Promise<void> {
    this.#charge(bytes);
    await this.#own.writeProductionFile(matterId, productionId, fileName, bytes, contentType);
  }
  async readProductionFile(matterId: string, productionId: string, fileName: string): Promise<Buffer> {
    if (await this.#own.production(productionId)) return this.#own.readProductionFile(matterId, productionId, fileName);
    return this.#real.readProductionFile(matterId, productionId, fileName);
  }

  // ---- Approvals ---------------------------------------------------------
  async approvals(productionId: string): Promise<ApprovalRecord[]> {
    return [...(await this.#real.approvals(productionId)), ...(await this.#own.approvals(productionId))];
  }
  async allApprovals(): Promise<ApprovalRecord[]> {
    return [...(await this.#real.allApprovals()), ...(await this.#own.allApprovals())];
  }
  async recordApproval(record: Omit<ApprovalRecord, 'at'>): Promise<void> {
    this.#charge(record);
    await this.#own.recordApproval(record);
  }

  // ---- Links: this session's own, and real ones as this session changed them
  #overlay(l: LinkRecord): LinkRecord {
    const r = this.#revoked.get(l.linkId);
    return {
      ...l,
      revokedAt: l.revokedAt ?? r?.at ?? null,
      revokedBy: l.revokedBy ?? r?.revokedBy ?? null,
      downloads: l.downloads + (this.#downloads.get(l.linkId) ?? 0),
    };
  }
  async links(productionId: string): Promise<LinkRecord[]> {
    return [...(await this.#real.links(productionId)).map((l) => this.#overlay(l)), ...(await this.#own.links(productionId))];
  }
  async link(linkId: string): Promise<LinkRecord | undefined> {
    const own = await this.#own.link(linkId);
    if (own) return own;
    const real = await this.#real.link(linkId);
    return real ? this.#overlay(real) : undefined;
  }
  async allLinks(): Promise<LinkRecord[]> {
    return [...(await this.#real.allLinks()).map((l) => this.#overlay(l)), ...(await this.#own.allLinks())];
  }
  async recordLink(record: LinkInput): Promise<void> {
    this.#charge(record);
    await this.#own.recordLink(record);
  }
  async recordRevocation(linkId: string, revokedBy: string, _sessionRef: string): Promise<void> {
    this.#charge(linkId, revokedBy);
    if (await this.#own.link(linkId)) return this.#own.recordRevocation(linkId, revokedBy);
    this.#revoked.set(linkId, { revokedBy, at: new Date().toISOString() });
  }
  async recordDownload(record: DownloadInput): Promise<void> {
    this.#charge(record);
    if (await this.#own.link(record.linkId)) return this.#own.recordDownload(record);
    this.#downloads.set(record.linkId, (this.#downloads.get(record.linkId) ?? 0) + 1);
  }
}

// One sandbox per session, keyed by the SHA-256 of the session's ID (as
// SQL stores it: the pool never holds a usable session ID). A request without a session gets a throwaway
// sandbox: nothing a signed-out request does can reach the ledger either.
export class SandboxPool {
  #real: Store;
  #limits: SandboxLimits;
  #byId = new Map<string, SandboxStore>(); // insertion order = least recently used first
  #total = 0;

  constructor(real: Store, limits: SandboxLimits = DEFAULT_SANDBOX_LIMITS) {
    this.#real = real;
    this.#limits = limits;
  }

  get size(): number {
    return this.#byId.size;
  }
  get totalBytes(): number {
    return this.#total;
  }

  view(sessionId: string | undefined): SandboxStore {
    if (!sessionId) return new SandboxStore(this.#real, this.#limits.bytesPerSandbox);
    const key = sessionKey(sessionId);
    let box = this.#byId.get(key);
    if (box) {
      this.#byId.delete(key); // move to most recently used
    } else {
      box = new SandboxStore(this.#real, this.#limits.bytesPerSandbox, (grew) => {
        this.#total += grew;
        this.#evict(key);
      });
    }
    this.#byId.set(key, box);
    this.#evict(key);
    return box;
  }

  drop(sessionId: string | undefined): void {
    if (!sessionId) return;
    const key = sessionKey(sessionId);
    const box = this.#byId.get(key);
    if (box) this.#total -= box.bytes;
    this.#byId.delete(key);
  }

  // Oldest first, never the sandbox in use right now.
  #evict(keep: string): void {
    for (const [id, box] of this.#byId) {
      if (this.#byId.size <= this.#limits.maxSandboxes && this.#total <= this.#limits.totalBytes) return;
      if (id === keep) continue;
      this.#total -= box.bytes;
      this.#byId.delete(id);
    }
  }
}
