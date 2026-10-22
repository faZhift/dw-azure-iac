// Productions (design section 5.4, PR 07-8d2): what a production holds,
// how its files are made, and the link's access code. Owner decisions
// (2026-10-21): a native production - one Bates number per document, the
// file named by its number - with card numbers redacted to their last
// four digits as in review, and a privilege log for what is withheld.
//
// A production is built from each document's LATEST coding:
//   responsive, not privileged -> produced, numbered DW000001 onwards
//                                 (per matter, continuing across productions)
//   ... already produced       -> left out: a later production carries only
//                                 what earlier ones didn't
//   responsive, privileged     -> withheld, listed in the privilege log
//                                 (cumulative: each production's log lists
//                                 every privileged document so far)
//   not responsive             -> left out
//   not coded yet              -> left out, and counted, so the case
//                                 manager sees what review hasn't reached

import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';

import type { DocumentRecord, Matter } from './data.ts';
import { maskCardNumbers } from './mask.ts';
import type { CodingRecord, ProductionFile, ProductionRecord, Store } from './store.ts';

// Decision D7: 7 days by default, 14 at most.
export const LINK_DEFAULT_DAYS = 7;
export const LINK_MAX_DAYS = 14;
// A receiving party's session after the access code (owner, 2026-10-21):
// an hour at most, and never past the link's expiry.
export const RECEIVING_SESSION_MS = 60 * 60 * 1000;

export const PRIVILEGE_LOG = 'privilege-log.csv';
export const MANIFEST = 'manifest.sha256';

export class ProductionError extends Error {}

export function batesLabel(n: number): string {
  return `DW${String(n).padStart(6, '0')}`;
}

export function productionIdFor(matterId: string, sequence: number): string {
  return `${matterId}-P${String(sequence).padStart(3, '0')}`;
}

export function sha256(data: string | Buffer): string {
  return createHash('sha256').update(data).digest('hex');
}

export interface ProductionPlan {
  produced: DocumentRecord[];
  withheld: { doc: DocumentRecord; coding: CodingRecord }[];
  alreadyProduced: number;
  notResponsive: number;
  notReviewed: number;
}

// The documents earlier productions of the matter carried.
export function producedSoFar(earlier: ProductionRecord[]): Set<string> {
  return new Set(earlier.flatMap((p) => p.files.map((f) => f.documentId).filter((id): id is string => id !== null)));
}

export function planProduction(matter: Matter, latest: Map<string, CodingRecord>, alreadyProduced = new Set<string>()): ProductionPlan {
  const plan: ProductionPlan = { produced: [], withheld: [], alreadyProduced: 0, notResponsive: 0, notReviewed: 0 };
  for (const doc of matter.documents) {
    const c = latest.get(doc.id);
    if (!c || c.responsive === null) plan.notReviewed++;
    else if (c.responsive === 'not-responsive') plan.notResponsive++;
    else if (c.privileged) plan.withheld.push({ doc, coding: c });
    else if (alreadyProduced.has(doc.id)) plan.alreadyProduced++;
    else plan.produced.push(doc);
  }
  return plan;
}

// The produced file: the document as reviewed (card numbers masked), with
// its Bates number and legend at the foot - the synthetic banner stays the
// first line, as on every lab document.
export function stampDocument(text: string, bates: string, productionId: string, confidential: boolean): string {
  const legend = confidential ? ' | CONFIDENTIAL - SUBJECT TO PROTECTIVE ORDER' : '';
  const body = maskCardNumbers(text).replace(/\s+$/, '');
  return `${body}\n\n----\n${bates} | Produced in ${productionId}${legend}\n`;
}

// One CSV cell: always quoted, quotes doubled, and a leading = + - @ or
// control character defused, so a spreadsheet never runs it as a formula.
function cell(value: string): string {
  const safe = /^[=+\-@\t\r]/.test(value) ? `'${value}` : value;
  return `"${safe.replace(/"/g, '""')}"`;
}

export function privilegeLogCsv(productionId: string, withheld: ProductionPlan['withheld']): string {
  const rows = [
    `# [SYNTHETIC - DW Security Services lab] Privilege log for ${productionId}`,
    ['Document ID', 'Date', 'Type', 'Custodian', 'Privilege', 'Description'].map(cell).join(','),
    ...withheld.map(({ doc, coding }) =>
      [doc.id, doc.date, doc.type, doc.custodian, 'Withheld: privileged', maskCardNumbers(coding.note) || '(no description recorded)']
        .map(cell)
        .join(','),
    ),
  ];
  return rows.join('\r\n') + '\r\n';
}

// sha256sum's own format, so the receiving party can check the files with
// `sha256sum -c manifest.sha256`.
export function manifestText(files: { fileName: string; sha256: string }[]): string {
  return files.map((f) => `${f.sha256}  ${f.fileName}\n`).join('');
}

// The link's ID is public (it is in the link); the access code is the
// secret: 256 random bits, shown once, stored only as its SHA-256.
export function newLinkId(): string {
  return randomBytes(8).toString('hex');
}

export function newAccessCode(): string {
  return randomBytes(32).toString('base64url');
}

export function codeMatches(code: string, storedSha256: string): boolean {
  const given = Buffer.from(sha256(code.trim()), 'hex');
  const stored = Buffer.from(storedSha256, 'hex');
  return given.length === stored.length && timingSafeEqual(given, stored);
}

// Build one production: number the documents, write every file to the
// matter's productions/<production id>/ (create-only: a file that exists
// is never replaced - a held matter refuses overwrites anyway), then
// record it. A clash with a build at the same moment is a ConflictError.
export async function buildProduction(store: Store, matter: Matter, persona: string, sessionRef: string): Promise<ProductionRecord> {
  const latest = await store.latestCodings(matter.id);
  const earlier = await store.productions(matter.id);
  const plan = planProduction(matter, latest, producedSoFar(earlier));
  if (plan.produced.length === 0) {
    throw new ProductionError('Nothing new to produce: no document of this matter is coded responsive and not privileged, or every such document is already produced.');
  }
  const first = Math.max(0, ...earlier.map((p) => p.batesLast)) + 1;
  const productionId = productionIdFor(matter.id, earlier.length + 1);
  const files: ProductionFile[] = [];

  async function write(fileName: string, content: string, contentType: string, documentId: string | null, bates: string | null) {
    const bytes = Buffer.from(content, 'utf8');
    await store.writeProductionFile(matter.id, productionId, fileName, bytes, contentType);
    files.push({ fileName, documentId, bates, sha256: sha256(bytes), bytes: bytes.length });
  }

  for (const [i, doc] of plan.produced.entries()) {
    const bates = batesLabel(first + i);
    const text = await store.documentText(doc); // checked against its registered SHA-256
    const confidential = latest.get(doc.id)?.confidential ?? false;
    await write(`${bates}.txt`, stampDocument(text, bates, productionId, confidential), 'text/plain; charset=utf-8', doc.id, bates);
  }
  await write(PRIVILEGE_LOG, privilegeLogCsv(productionId, plan.withheld), 'text/csv; charset=utf-8', null, null);
  const manifest = manifestText(files);
  await write(MANIFEST, manifest, 'text/plain; charset=utf-8', null, null);

  const record: ProductionRecord = {
    productionId,
    matterId: matter.id,
    batesFirst: first,
    batesLast: first + plan.produced.length - 1,
    documents: plan.produced.length,
    withheld: plan.withheld.length,
    manifestSha256: sha256(manifest),
    builtBy: persona,
    sessionRef,
    at: new Date().toISOString(),
    files,
  };
  await store.recordProduction(record);
  return record;
}
