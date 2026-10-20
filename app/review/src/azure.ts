// Production's store (design sections 5.1-5.5): SQL for sessions, coding
// and the audit ledger; the matter account for document content. Every
// call signs in with a Microsoft Entra token (src/tokens.ts) - there is no
// password, key or connection string anywhere.

import { createHash } from 'node:crypto';

import tedious from 'tedious';

import type { DocumentRecord } from './data.ts';
import {
  type AuditRecord,
  type CodingRecord,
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

  async createSession(personaId: string): Promise<SessionRecord> {
    const id = newSessionId();
    await this.#query(
      `DELETE FROM dbo.sessions WHERE expires_at < SYSUTCDATETIME();
       INSERT INTO dbo.sessions (id_hash, persona, expires_at)
       VALUES (@key, @persona, DATEADD(second, @lifetime, SYSUTCDATETIME()));`,
      [
        { name: 'key', type: TYPES.Char, value: sessionKey(id) },
        { name: 'persona', type: TYPES.VarChar, value: personaId },
        { name: 'lifetime', type: TYPES.Int, value: SESSION_LIFETIME_MS / 1000 },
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

  // ---- Storage ---------------------------------------------------------

  // A document's content, read from its matter's container with the app's
  // identity, and checked against the SHA-256 recorded when the matter was
  // registered: a document changed in storage is refused, never shown.
  async documentText(doc: DocumentRecord): Promise<string> {
    const path = doc.file.split('/').map(encodeURIComponent).join('/');
    const url = `https://${this.#o.storageAccount}.blob.core.windows.net/matter-${doc.matterId}/${path}`;
    const token = await this.#o.getToken(STORAGE_RESOURCE);
    const res = await fetch(url, { headers: { Authorization: `Bearer ${token}`, 'x-ms-version': '2023-11-03' } });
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
