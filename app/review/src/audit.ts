// Audit events (design section 5.5): one JSON line per event on standard
// output, which App Service sends to Log Analytics (AppServiceConsoleLogs),
// and - in production - a row in the append-only ledger table
// dbo.audit_events. Never a session ID, a link token or document text.

import type { Store } from './store.ts';

export type AuditEvent =
  | 'persona.selected'
  | 'session.ended'
  | 'matter.viewed'
  | 'document.viewed'
  | 'document.coded'
  | 'wall.denied';

export interface AuditFields {
  persona?: string | undefined;
  session?: string | undefined;
  matter?: string | undefined;
  document?: string | undefined;
  detail?: string | undefined;
}

export type AuditSink = (line: string) => void;
export type Audit = (event: AuditEvent, fields: AuditFields) => void;

export function makeAudit(buildId: string, store?: Store, sink: AuditSink = (l) => process.stdout.write(l + '\n')): Audit {
  return (event, fields) => {
    const at = new Date().toISOString();
    sink(JSON.stringify({ time: at, audit: event, build: buildId, ...fields }));
    // The log line is written first and always; a failed ledger write is
    // reported, never allowed to fail the request that caused it.
    store?.recordAudit({ at, event, ...fields }).catch((err: unknown) => {
      process.stderr.write(`audit ledger write failed (${event}): ${err instanceof Error ? err.message : String(err)}\n`);
    });
  };
}
