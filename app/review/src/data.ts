// The matters and their documents. In test (STORE=memory) they are the
// synthetic files bundled in the package (app/review/data/matters); from
// PR 07-8c, production reads them from the matter account instead.

import { createHash } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

export interface DocumentRecord {
  id: string;
  matterId: string;
  file: string;
  type: string;
  date: string;
  custodian: string;
  title: string;
  dataElements: string[];
  sha256: string;
  text: string;
}

export interface Matter {
  id: string;
  client: string;
  caption: string;
  caseType: string;
  opened: string;
  dataClasses: string[];
  frameworks: string[];
  documents: DocumentRecord[];
}

const BANNER = '[SYNTHETIC - DW Security Services lab';

export function loadMatters(dataDir: string): Matter[] {
  const matters: Matter[] = [];
  for (const dir of readdirSync(dataDir, { withFileTypes: true })) {
    if (!dir.isDirectory()) continue;
    const root = join(dataDir, dir.name);
    const raw = JSON.parse(readFileSync(join(root, 'matter.json'), 'utf8'));
    // Refuse anything not marked synthetic: this app only ever holds the
    // lab's made-up data (app/review/data/README.md).
    if (raw.synthetic !== true || raw.id !== dir.name) {
      throw new Error(`${root}: not a synthetic matter, or its id is not its folder name`);
    }
    const documents: DocumentRecord[] = raw.documents.map((d: Record<string, unknown>) => {
      const bytes = readFileSync(join(root, String(d.file)));
      const text = bytes.toString('utf8');
      if (!text.startsWith(BANNER)) throw new Error(`${root}/${d.file}: no synthetic banner`);
      return {
        id: String(d.id),
        matterId: raw.id,
        file: String(d.file),
        type: String(d.type),
        date: String(d.date),
        custodian: String(d.custodian),
        title: String(d.title),
        dataElements: (d.data_elements as string[]) ?? [],
        sha256: createHash('sha256').update(bytes).digest('hex'),
        text,
      };
    });
    matters.push({
      id: raw.id,
      client: raw.client,
      caption: raw.caption,
      caseType: raw.case_type,
      opened: raw.opened,
      dataClasses: raw.data_classes ?? [],
      frameworks: Object.keys(raw.frameworks ?? {}),
      documents,
    });
  }
  return matters.sort((a, b) => a.id.localeCompare(b.id));
}
