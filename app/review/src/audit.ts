// Audit events (design section 5.5): one JSON line per event on standard
// output, which App Service sends to Log Analytics (AppServiceConsoleLogs).
// Never a session ID, a link token or document text.

export type AuditEvent = 'persona.selected' | 'session.ended' | 'matter.viewed' | 'document.viewed' | 'wall.denied';

export interface AuditFields {
  persona?: string;
  session?: string;
  matter?: string;
  document?: string;
  [key: string]: string | number | boolean | undefined;
}

export type AuditSink = (line: string) => void;
export type Audit = (event: AuditEvent, fields: AuditFields) => void;

export function makeAudit(buildId: string, sink: AuditSink = (l) => process.stdout.write(l + '\n')): Audit {
  return (event, fields) => {
    sink(JSON.stringify({ time: new Date().toISOString(), audit: event, build: buildId, ...fields }));
  };
}
