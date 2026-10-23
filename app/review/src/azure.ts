// Production's store (design sections 5.1-5.5): SQL for sessions, coding,
// the audit ledger and productions; the matter account for document
// content and produced files. Every
// call signs in with a Microsoft Entra token (src/tokens.ts) - there is no
// password, key or connection string anywhere.

import { createHash } from 'node:crypto';

import tedious from 'tedious';

import type { DocumentRecord } from './data.ts';
import {
  type ApprovalRecord,
  type AuditFilter,
  type AuditRecord,
  type CodingRecord,
  ConflictError,
  type DownloadInput,
  type HoldState,
  type LinkInput,
  type LinkRecord,
  type ProductionRecord,
  type Responsive,
  SESSION_LIFETIME_MS,
  type SessionRecord,
  type Store,
  newSessionId,
  sessionKey,
} from './store.ts';
import { type GetToken, SQL_RESOURCE, STORAGE_RESOURCE } from './tokens.ts';

const { Connection, Request, TYPES } = tedious;
type DataType = (typeof TYPES)[keyof typeof TYPES];

export interface AzureStoreOptions {
  sqlServer: string; // e.g. sql-iaclab-dev-wus.database.windows.net, or the SQL alias
  sqlDatabase: string;
  storageAccount: string; // stiaclabmatter<env>wus
  getToken: GetToken;
  // A serverless database (dev) pauses when idle and refuses connections
  // while it wakes (error 40613): keep trying this long.
  connectRetrySeconds?: number;
}

interface Param {
  name: string;
  type: DataType;
  value: unknown;
}

type Row = Record<string, unknown>;

// Errors worth retrying: the database is waking up or busy.
const TRANSIENT = [40613, 40197, 40501, 49918, 49919, 49920, 4221];
// Unique constraint or unique index violated.
const DUPLICATE = [2627, 2601];
const STORAGE_VERSION = '2023-11-03';

export class IntegrityError extends Error {}

export class AzureStore implements Store {
  readonly kind = 'azure' as const;
  readonly #o: AzureStoreOptions;

  constructor(options: AzureStoreOptions) {
    this.#o = options;
  }

  // ---- SQL -------------------------------------------------------------

  async #connect(): Promise<InstanceType<typeof Connection>> {
    const deadline = Date.now() + (this.#o.connectRetrySeconds ?? 20) * 1000;
    for (;;) {
      const token = await this.#o.getToken(SQL_RESOURCE);
      const connection = new Connection({
        server: this.#o.sqlServer,
        authentication: { type: 'azure-active-directory-access-token', options: { token } },
        options: {
          database: this.#o.sqlDatabase,
          encrypt: true,
          trustServerCertificate: false,
          connectTimeout: 30_000,
          requestTimeout: 30_000,
        },
      });
      try {
        await new Promise<void>((resolve, reject) => connection.connect((err) => (err ? reject(err) : resolve())));
        return connection;
      } catch (err) {
        connection.close();
        const code = Number((err as { cause?: { number?: number } }).cause?.number ?? NaN);
        const message = err instanceof Error ? err.message : String(err);
        const transient = TRANSIENT.includes(code) || /not currently available|try again/i.test(message);
        if (!transient || Date.now() > deadline) throw err;
        await new Promise((r) => setTimeout(r, 10_000));
      }
    }
  }

  async #query(sql: string, params: Param[] = []): Promise<Row[]> {
    const connection = await this.#connect();
    try {
      return await new Promise<Row[]>((resolve, reject) => {
        const rows: Row[] = [];
        const request = new Request(sql, (err) => (err ? reject(err) : resolve(rows)));
        for (const p of params) request.addParameter(p.name, p.type, p.value);
        request.on('row', (columns: { metadata: { colName: string }; value: unknown }[]) => {
          rows.push(Object.fromEntries(columns.map((c) => [c.metadata.colName, c.value])));
        });
        connection.execSql(request);
      });
    } finally {
      connection.close();
    }
  }

  // A duplicate key (a production number or link ID taken at the same
  // moment) becomes a ConflictError; anything else is rethrown.
  async #insert(sql: string, params: Param[]): Promise<void> {
    try {
      await this.#query(sql, params);
    } catch (err) {
      if (DUPLICATE.includes(Number((err as { number?: number }).number))) throw new ConflictError((err as Error).message);
      throw err;
    }
  }

  async createSession(personaId: string, lifetimeMs = SESSION_LIFETIME_MS): Promise<SessionRecord> {
    const id = newSessionId();
    await this.#query(
      `DELETE FROM dbo.sessions WHERE expires_at < SYSUTCDATETIME();
       INSERT INTO dbo.sessions (id_hash, persona, expires_at)
       VALUES (@key, @persona, DATEADD(second, @lifetime, SYSUTCDATETIME()));`,
      [
        { name: 'key', type: TYPES.Char, value: sessionKey(id) },
        { name: 'persona', type: TYPES.VarChar, value: personaId },
        { name: 'lifetime', type: TYPES.Int, value: Math.max(1, Math.floor(lifetimeMs / 1000)) },
      ],
    );
    return { id, personaId };
  }

  async getSession(id: string | undefined): Promise<SessionRecord | undefined> {
    if (!id || !/^[0-9a-f]{64}$/.test(id)) return undefined;
    const rows = await this.#query(
      'SELECT persona FROM dbo.sessions WHERE id_hash = @key AND expires_at > SYSUTCDATETIME();',
      [{ name: 'key', type: TYPES.Char, value: sessionKey(id) }],
    );
    const persona = rows[0]?.persona;
    return typeof persona === 'string' ? { id, personaId: persona } : undefined;
  }

  async endSession(id: string | undefined): Promise<void> {
    if (!id) return;
    await this.#query('DELETE FROM dbo.sessions WHERE id_hash = @key;', [
      { name: 'key', type: TYPES.Char, value: sessionKey(id) },
    ]);
  }

  async codingHistory(matterId: string, documentId: string): Promise<CodingRecord[]> {
    const rows = await this.#query(
      `SELECT matter_id, document_id, responsive, privileged, confidential, hot, note, persona, session_ref, coded_at
       FROM dbo.coding WHERE matter_id = @matter AND document_id = @document ORDER BY id;`,
      [
        { name: 'matter', type: TYPES.VarChar, value: matterId },
        { name: 'document', type: TYPES.VarChar, value: documentId },
      ],
    );
    return rows.map(toCoding);
  }

  async latestCodings(matterId: string): Promise<Map<string, CodingRecord>> {
    const rows = await this.#query(
      `SELECT c.matter_id, c.document_id, c.responsive, c.privileged, c.confidential, c.hot, c.note, c.persona, c.session_ref, c.coded_at
       FROM dbo.coding AS c
       JOIN (SELECT document_id, MAX(id) AS id FROM dbo.coding WHERE matter_id = @matter GROUP BY document_id) AS latest
         ON latest.id = c.id;`,
      [{ name: 'matter', type: TYPES.VarChar, value: matterId }],
    );
    return new Map(rows.map((r) => [String(r.document_id), toCoding(r)]));
  }

  async recordCoding(c: CodingRecord): Promise<void> {
    await this.#query(
      `INSERT INTO dbo.coding (matter_id, document_id, responsive, privileged, confidential, hot, note, persona, session_ref)
       VALUES (@matter, @document, @responsive, @privileged, @confidential, @hot, @note, @persona, @session);`,
      [
        { name: 'matter', type: TYPES.VarChar, value: c.matterId },
        { name: 'document', type: TYPES.VarChar, value: c.documentId },
        { name: 'responsive', type: TYPES.VarChar, value: c.responsive },
        { name: 'privileged', type: TYPES.Bit, value: c.privileged },
        { name: 'confidential', type: TYPES.Bit, value: c.confidential },
        { name: 'hot', type: TYPES.Bit, value: c.hot },
        { name: 'note', type: TYPES.NVarChar, value: c.note },
        { name: 'persona', type: TYPES.VarChar, value: c.persona },
        { name: 'session', type: TYPES.Char, value: c.sessionRef },
      ],
    );
  }

  // The newest audit events first, metadata only (the table holds nothing
  // else): the auditor's evidence (PR 07-8e).
  async auditEvents(filter: AuditFilter): Promise<AuditRecord[]> {
    const where: string[] = [];
    const params: Param[] = [{ name: 'limit', type: TYPES.Int, value: filter.limit }];
    if (filter.matter) {
      where.push('matter_id = @matter');
      params.push({ name: 'matter', type: TYPES.VarChar, value: filter.matter });
    }
    if (filter.event) {
      where.push('event = @event');
      params.push({ name: 'event', type: TYPES.VarChar, value: filter.event });
    }
    const rows = await this.#query(
      `SELECT TOP (@limit) at, event, persona, session_ref, matter_id, document_id, detail
       FROM dbo.audit_events ${where.length ? `WHERE ${where.join(' AND ')}` : ''} ORDER BY id DESC;`,
      params,
    );
    return rows.map((r) => ({
      at: (r.at as Date).toISOString(),
      event: String(r.event),
      persona: r.persona === null ? undefined : String(r.persona),
      session: r.session_ref === null ? undefined : String(r.session_ref),
      matter: r.matter_id === null ? undefined : String(r.matter_id),
      document: r.document_id === null ? undefined : String(r.document_id),
      detail: r.detail === null ? undefined : String(r.detail),
    }));
  }

  async recordAudit(a: AuditRecord): Promise<void> {
    await this.#query(
      `INSERT INTO dbo.audit_events (event, persona, session_ref, matter_id, document_id, detail)
       VALUES (@event, @persona, @session, @matter, @document, @detail);`,
      [
        { name: 'event', type: TYPES.VarChar, value: a.event },
        { name: 'persona', type: TYPES.VarChar, value: a.persona ?? null },
        { name: 'session', type: TYPES.Char, value: a.session ?? null },
        { name: 'matter', type: TYPES.VarChar, value: a.matter ?? null },
        { name: 'document', type: TYPES.VarChar, value: a.document ?? null },
        { name: 'detail', type: TYPES.NVarChar, value: a.detail ?? null },
      ],
    );
  }

  // ---- Productions (migration 002: append-only ledger tables) ----------

  // One query for the productions, one for their files (two result sets
  // of one batch would need a second row handler; this keeps #query simple).
  // column undefined: every production (the auditor's evidence, PR 07-8e).
  async #productionRows(column: 'matter_id' | 'production_id' | undefined, key = ''): Promise<ProductionRecord[]> {
    const params: Param[] = column ? [{ name: 'key', type: TYPES.VarChar, value: key }] : [];
    const rows = await this.#query(
      `SELECT production_id, matter_id, bates_first, bates_last, documents, withheld, manifest_sha256, built_by, session_ref, built_at
       FROM dbo.productions ${column ? `WHERE ${column} = @key` : ''} ORDER BY id;`,
      params,
    );
    if (rows.length === 0) return [];
    const files = await this.#query(
      `SELECT f.production_id, f.file_name, f.document_id, f.bates, f.sha256, f.bytes
       FROM dbo.production_files AS f JOIN dbo.productions AS p ON p.production_id = f.production_id
       ${column ? `WHERE p.${column} = @key` : ''} ORDER BY f.id;`,
      params,
    );
    const productions = new Map<string, ProductionRecord>();
    for (const r of rows) {
      productions.set(String(r.production_id), {
        productionId: String(r.production_id),
        matterId: String(r.matter_id),
        batesFirst: Number(r.bates_first),
        batesLast: Number(r.bates_last),
        documents: Number(r.documents),
        withheld: Number(r.withheld),
        manifestSha256: String(r.manifest_sha256),
        builtBy: String(r.built_by),
        sessionRef: String(r.session_ref),
        at: (r.built_at as Date).toISOString(),
        files: [],
      });
    }
    for (const f of files) {
      productions.get(String(f.production_id))?.files.push({
        fileName: String(f.file_name),
        documentId: f.document_id === null ? null : String(f.document_id),
        bates: f.bates === null ? null : String(f.bates),
        sha256: String(f.sha256),
        bytes: Number(f.bytes),
      });
    }
    return [...productions.values()];
  }

  async productions(matterId: string): Promise<ProductionRecord[]> {
    return this.#productionRows('matter_id', matterId);
  }

  async production(productionId: string): Promise<ProductionRecord | undefined> {
    return (await this.#productionRows('production_id', productionId))[0];
  }

  async allProductions(): Promise<ProductionRecord[]> {
    return this.#productionRows(undefined);
  }

  // The production and all its files in one transaction: all or nothing.
  async recordProduction(p: ProductionRecord): Promise<void> {
    const params: Param[] = [
      { name: 'pid', type: TYPES.VarChar, value: p.productionId },
      { name: 'matter', type: TYPES.VarChar, value: p.matterId },
      { name: 'first', type: TYPES.Int, value: p.batesFirst },
      { name: 'last', type: TYPES.Int, value: p.batesLast },
      { name: 'documents', type: TYPES.Int, value: p.documents },
      { name: 'withheld', type: TYPES.Int, value: p.withheld },
      { name: 'manifest', type: TYPES.Char, value: p.manifestSha256 },
      { name: 'by', type: TYPES.VarChar, value: p.builtBy },
      { name: 'session', type: TYPES.Char, value: p.sessionRef },
    ];
    const values = p.files.map((f, i) => {
      params.push(
        { name: `n${i}`, type: TYPES.VarChar, value: f.fileName },
        { name: `d${i}`, type: TYPES.VarChar, value: f.documentId },
        { name: `b${i}`, type: TYPES.VarChar, value: f.bates },
        { name: `s${i}`, type: TYPES.Char, value: f.sha256 },
        { name: `y${i}`, type: TYPES.Int, value: f.bytes },
      );
      return `(@pid, @n${i}, @d${i}, @b${i}, @s${i}, @y${i})`;
    });
    await this.#insert(
      `SET XACT_ABORT ON;
       BEGIN TRANSACTION;
       INSERT INTO dbo.productions (production_id, matter_id, bates_first, bates_last, documents, withheld, manifest_sha256, built_by, session_ref)
       VALUES (@pid, @matter, @first, @last, @documents, @withheld, @manifest, @by, @session);
       INSERT INTO dbo.production_files (production_id, file_name, document_id, bates, sha256, bytes) VALUES ${values.join(', ')};
       COMMIT TRANSACTION;`,
      params,
    );
  }

  async approvals(productionId: string): Promise<ApprovalRecord[]> {
    return this.#approvalRows(productionId);
  }

  async allApprovals(): Promise<ApprovalRecord[]> {
    return this.#approvalRows(undefined);
  }

  async #approvalRows(productionId: string | undefined): Promise<ApprovalRecord[]> {
    const rows = await this.#query(
      `SELECT production_id, manifest_sha256, approved_by, session_ref, approved_at FROM dbo.production_approvals
       ${productionId === undefined ? '' : 'WHERE production_id = @pid'} ORDER BY id;`,
      productionId === undefined ? [] : [{ name: 'pid', type: TYPES.VarChar, value: productionId }],
    );
    return rows.map((r) => ({
      productionId: String(r.production_id),
      manifestSha256: String(r.manifest_sha256),
      approvedBy: String(r.approved_by),
      sessionRef: String(r.session_ref),
      at: (r.approved_at as Date).toISOString(),
    }));
  }

  async recordApproval(a: Omit<ApprovalRecord, 'at'>): Promise<void> {
    await this.#query(
      `INSERT INTO dbo.production_approvals (production_id, manifest_sha256, approved_by, session_ref)
       VALUES (@pid, @manifest, @by, @session);`,
      [
        { name: 'pid', type: TYPES.VarChar, value: a.productionId },
        { name: 'manifest', type: TYPES.Char, value: a.manifestSha256 },
        { name: 'by', type: TYPES.VarChar, value: a.approvedBy },
        { name: 'session', type: TYPES.Char, value: a.sessionRef },
      ],
    );
  }

  async #linkRows(column: 'production_id' | 'link_id' | undefined, key = ''): Promise<LinkRecord[]> {
    const rows = await this.#query(
      `SELECT l.link_id, l.production_id, l.code_sha256, l.expires_at, l.issued_by, l.session_ref, l.issued_at,
              r.revoked_at, r.revoked_by,
              (SELECT COUNT(*) FROM dbo.link_downloads AS d WHERE d.link_id = l.link_id) AS downloads
       FROM dbo.production_links AS l
       OUTER APPLY (SELECT TOP (1) x.revoked_at, x.revoked_by FROM dbo.link_revocations AS x WHERE x.link_id = l.link_id ORDER BY x.id) AS r
       ${column ? `WHERE l.${column} = @key` : ''} ORDER BY l.id;`,
      column ? [{ name: 'key', type: TYPES.VarChar, value: key }] : [],
    );
    return rows.map((r) => ({
      linkId: String(r.link_id),
      productionId: String(r.production_id),
      codeSha256: String(r.code_sha256),
      expiresAt: (r.expires_at as Date).toISOString(),
      issuedBy: String(r.issued_by),
      sessionRef: String(r.session_ref),
      at: (r.issued_at as Date).toISOString(),
      revokedAt: r.revoked_at ? (r.revoked_at as Date).toISOString() : null,
      revokedBy: r.revoked_by ? String(r.revoked_by) : null,
      downloads: Number(r.downloads),
    }));
  }

  async links(productionId: string): Promise<LinkRecord[]> {
    return this.#linkRows('production_id', productionId);
  }

  async link(linkId: string): Promise<LinkRecord | undefined> {
    if (!/^[0-9a-f]{16}$/.test(linkId)) return undefined;
    return (await this.#linkRows('link_id', linkId))[0];
  }

  async allLinks(): Promise<LinkRecord[]> {
    return this.#linkRows(undefined);
  }

  async recordLink(l: LinkInput): Promise<void> {
    await this.#insert(
      `INSERT INTO dbo.production_links (link_id, production_id, code_sha256, expires_at, issued_by, session_ref)
       VALUES (@link, @pid, @code, @expires, @by, @session);`,
      [
        { name: 'link', type: TYPES.Char, value: l.linkId },
        { name: 'pid', type: TYPES.VarChar, value: l.productionId },
        { name: 'code', type: TYPES.Char, value: l.codeSha256 },
        { name: 'expires', type: TYPES.DateTime2, value: new Date(l.expiresAt) },
        { name: 'by', type: TYPES.VarChar, value: l.issuedBy },
        { name: 'session', type: TYPES.Char, value: l.sessionRef },
      ],
    );
  }

  async recordRevocation(linkId: string, revokedBy: string, sessionRef: string): Promise<void> {
    await this.#query('INSERT INTO dbo.link_revocations (link_id, revoked_by, session_ref) VALUES (@link, @by, @session);', [
      { name: 'link', type: TYPES.Char, value: linkId },
      { name: 'by', type: TYPES.VarChar, value: revokedBy },
      { name: 'session', type: TYPES.Char, value: sessionRef },
    ]);
  }

  async recordDownload(d: DownloadInput): Promise<void> {
    await this.#query(
      'INSERT INTO dbo.link_downloads (link_id, file_name, sha256, client_address) VALUES (@link, @file, @sha, @address);',
      [
        { name: 'link', type: TYPES.Char, value: d.linkId },
        { name: 'file', type: TYPES.VarChar, value: d.fileName },
        { name: 'sha', type: TYPES.Char, value: d.sha256 },
        { name: 'address', type: TYPES.VarChar, value: d.clientAddress },
      ],
    );
  }

  // ---- Storage ---------------------------------------------------------

  #productionUrl(matterId: string, productionId: string, fileName: string): string {
    const path = ['productions', productionId, fileName].map(encodeURIComponent).join('/');
    return `https://${this.#o.storageAccount}.blob.core.windows.net/matter-${matterId}/${path}`;
  }

  // Create-only (If-None-Match: *): an existing blob is never replaced. The
  // app's role allows creating only under productions/ (tier 0, PR 07-8a).
  async writeProductionFile(matterId: string, productionId: string, fileName: string, bytes: Buffer, contentType: string): Promise<void> {
    const token = await this.#o.getToken(STORAGE_RESOURCE);
    const res = await fetch(this.#productionUrl(matterId, productionId, fileName), {
      method: 'PUT',
      headers: {
        Authorization: `Bearer ${token}`,
        'x-ms-version': STORAGE_VERSION,
        'x-ms-blob-type': 'BlockBlob',
        'If-None-Match': '*',
        'Content-Type': contentType,
      },
      body: new Uint8Array(bytes),
    });
    await res.arrayBuffer();
    if (res.status === 409 || res.status === 412) throw new ConflictError(`productions/${productionId}/${fileName} already exists`);
    if (res.status !== 201) throw new Error(`storage answered ${res.status} writing ${matterId}/productions/${productionId}/${fileName}`);
  }

  async readProductionFile(matterId: string, productionId: string, fileName: string): Promise<Buffer> {
    const token = await this.#o.getToken(STORAGE_RESOURCE);
    const res = await fetch(this.#productionUrl(matterId, productionId, fileName), {
      headers: { Authorization: `Bearer ${token}`, 'x-ms-version': STORAGE_VERSION },
    });
    if (!res.ok) throw new Error(`storage answered ${res.status} for ${matterId}/productions/${productionId}/${fileName}`);
    return Buffer.from(await res.arrayBuffer());
  }

  // Each matter container's hold, live from Azure (Get Container
  // Properties: the role's one read action, PR 07-8e). A container that
  // is gone answers 404 - a disposed matter.
  async containerHolds(matterIds: string[]): Promise<Map<string, HoldState>> {
    const token = await this.#o.getToken(STORAGE_RESOURCE);
    const states = await Promise.all(
      matterIds.map(async (id): Promise<[string, HoldState]> => {
        try {
          const res = await fetch(`https://${this.#o.storageAccount}.blob.core.windows.net/matter-${encodeURIComponent(id)}?restype=container`, {
            method: 'HEAD',
            headers: { Authorization: `Bearer ${token}`, 'x-ms-version': STORAGE_VERSION },
          });
          if (res.status === 404) return [id, { exists: false, legalHold: false, immutabilityPolicy: false }];
          if (res.status !== 200) return [id, { error: `storage answered ${res.status}` }];
          return [
            id,
            {
              exists: true,
              legalHold: res.headers.get('x-ms-has-legal-hold') === 'true',
              immutabilityPolicy: res.headers.get('x-ms-has-immutability-policy') === 'true',
            },
          ];
        } catch (err) {
          return [id, { error: err instanceof Error ? err.message : String(err) }];
        }
      }),
    );
    return new Map(states);
  }

  // A document's content, read from its matter's container with the app's
  // identity, and checked against the SHA-256 recorded when the matter was
  // registered: a document changed in storage is refused, never shown.
  async documentText(doc: DocumentRecord): Promise<string> {
    const path = doc.file.split('/').map(encodeURIComponent).join('/');
    const url = `https://${this.#o.storageAccount}.blob.core.windows.net/matter-${doc.matterId}/${path}`;
    const token = await this.#o.getToken(STORAGE_RESOURCE);
    const res = await fetch(url, { headers: { Authorization: `Bearer ${token}`, 'x-ms-version': STORAGE_VERSION } });
    if (!res.ok) throw new Error(`storage answered ${res.status} for ${doc.matterId}/${doc.id}`);
    const bytes = Buffer.from(await res.arrayBuffer());
    const sha256 = createHash('sha256').update(bytes).digest('hex');
    if (sha256 !== doc.sha256) {
      throw new IntegrityError(`${doc.matterId}/${doc.id}: SHA-256 ${sha256} does not match the recorded ${doc.sha256}`);
    }
    return bytes.toString('utf8');
  }
}

function toCoding(r: Row): CodingRecord {
  return {
    matterId: String(r.matter_id),
    documentId: String(r.document_id),
    responsive: (r.responsive as Responsive | null) ?? null,
    privileged: Boolean(r.privileged),
    confidential: Boolean(r.confidential),
    hot: Boolean(r.hot),
    note: String(r.note ?? ''),
    persona: String(r.persona),
    sessionRef: String(r.session_ref),
    at: (r.coded_at as Date).toISOString(),
  };
}
