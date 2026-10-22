// Productions without HTTP (src/productions.ts): what is produced, withheld
// and left out; Bates numbers across productions; the stamped files, the
// privilege log and the manifest; the access code.

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { loadMatters } from '../src/data.ts';
import {
  MANIFEST,
  PRIVILEGE_LOG,
  ProductionError,
  batesLabel,
  buildProduction,
  codeMatches,
  manifestText,
  newAccessCode,
  newLinkId,
  planProduction,
  privilegeLogCsv,
  productionIdFor,
  sha256,
  stampDocument,
} from '../src/productions.ts';
import { type CodingRecord, ConflictError, MemoryStore } from '../src/store.ts';

const matters = loadMatters(fileURLToPath(new URL('../data/matters', import.meta.url)));
const byId = new Map(matters.map((m) => [m.id, m]));

function coding(matterId: string, documentId: string, over: Partial<CodingRecord>): CodingRecord {
  return {
    matterId,
    documentId,
    responsive: 'responsive',
    privileged: false,
    confidential: false,
    hot: false,
    note: '',
    persona: `reviewer-${matterId}`,
    sessionRef: 'test00000000',
    at: new Date().toISOString(),
    ...over,
  };
}

test('Bates numbers and production IDs', () => {
  assert.equal(batesLabel(1), 'DW000001');
  assert.equal(batesLabel(123456), 'DW123456');
  assert.equal(productionIdFor('dw-2026-0001', 2), 'dw-2026-0001-P002');
});

test('the plan: responsive produced, privileged withheld, the rest left out and counted', () => {
  const m = byId.get('dw-2026-0001')!;
  const [a, b, c, d] = m.documents;
  const latest = new Map([
    [a!.id, coding(m.id, a!.id, {})],
    [b!.id, coding(m.id, b!.id, { privileged: true, note: 'Advice of counsel' })],
    [c!.id, coding(m.id, c!.id, { responsive: 'not-responsive' })],
    [d!.id, coding(m.id, d!.id, { responsive: null })],
  ]);
  const plan = planProduction(m, latest);
  assert.deepEqual(plan.produced.map((x) => x.id), [a!.id]);
  assert.deepEqual(plan.withheld.map((x) => x.doc.id), [b!.id]);
  assert.equal(plan.notResponsive, 1);
  assert.equal(plan.notReviewed, m.documents.length - 3);
});

test('a produced file keeps the synthetic banner first, masks card numbers, and ends with its Bates number', () => {
  const doc = byId.get('dw-2026-0003')!.documents.find((x) => x.id === 'DW0003-000002')!;
  const out = stampDocument(doc.text, 'DW000007', 'dw-2026-0003-P001', true);
  assert.ok(out.startsWith('[SYNTHETIC - DW Security Services lab'));
  assert.ok(out.trimEnd().endsWith('DW000007 | Produced in dw-2026-0003-P001 | CONFIDENTIAL - SUBJECT TO PROTECTIVE ORDER'));
  assert.notEqual(out.slice(0, doc.text.length), doc.text, 'the card number was masked');
  assert.doesNotMatch(out, /\b\d{13,19}\b/);
});

test('the privilege log quotes every cell and defuses spreadsheet formulas', () => {
  const m = byId.get('dw-2026-0001')!;
  const doc = m.documents[0]!;
  const csv = privilegeLogCsv('dw-2026-0001-P001', [{ doc, coding: coding(m.id, doc.id, { privileged: true, note: '=HYPERLINK("x") "quoted"' }) }]);
  const lines = csv.trimEnd().split('\r\n');
  assert.match(lines[0]!, /^# \[SYNTHETIC - DW Security Services lab\]/);
  assert.equal(lines[1], '"Document ID","Date","Type","Custodian","Privilege","Description"');
  assert.ok(lines[2]!.startsWith(`"${doc.id}",`));
  assert.ok(lines[2]!.endsWith(`"Withheld: privileged","'=HYPERLINK(""x"") ""quoted"""`));
});

test("the manifest is sha256sum's own format", () => {
  assert.equal(manifestText([{ fileName: 'DW000001.txt', sha256: 'ab'.repeat(32) }]), `${'ab'.repeat(32)}  DW000001.txt\n`);
});

test('access codes: 256 random bits, checked against their hash only', () => {
  const code = newAccessCode();
  assert.equal(Buffer.from(code, 'base64url').length, 32);
  assert.match(newLinkId(), /^[0-9a-f]{16}$/);
  assert.ok(codeMatches(code, sha256(code)));
  assert.ok(codeMatches(` ${code} `, sha256(code)), 'surrounding spaces from a paste are forgiven');
  assert.ok(!codeMatches(newAccessCode(), sha256(code)));
  assert.ok(!codeMatches('', sha256(code)));
});

test('building: files written, recorded with their hashes, and Bates numbers continue in the next production', async () => {
  const store = new MemoryStore();
  const m = byId.get('dw-2026-0002')!;
  const [a, b, c] = m.documents;
  for (const [doc, over] of [
    [a, {}],
    [b, { privileged: true }],
    [c, { confidential: true }],
  ] as const) {
    await store.recordCoding(coding(m.id, doc!.id, over));
  }
  const first = await buildProduction(store, m, 'case-manager', 'ref000000001');
  assert.equal(first.productionId, 'dw-2026-0002-P001');
  assert.equal(first.batesFirst, 1);
  assert.equal(first.batesLast, 2);
  assert.equal(first.withheld, 1);
  assert.deepEqual(
    first.files.map((f) => f.fileName),
    ['DW000001.txt', 'DW000002.txt', PRIVILEGE_LOG, MANIFEST],
  );
  for (const f of first.files) {
    const bytes = await store.readProductionFile(m.id, first.productionId, f.fileName);
    assert.equal(sha256(bytes), f.sha256, `${f.fileName} is what was recorded`);
  }
  const manifest = (await store.readProductionFile(m.id, first.productionId, MANIFEST)).toString('utf8');
  assert.equal(sha256(manifest), first.manifestSha256);
  assert.ok(manifest.includes('  DW000002.txt\n') && manifest.includes(`  ${PRIVILEGE_LOG}\n`));
  const second = (await store.readProductionFile(m.id, first.productionId, 'DW000002.txt')).toString('utf8');
  assert.match(second, /DW000002 \| Produced in dw-2026-0002-P001 \| CONFIDENTIAL/);

  await assert.rejects(buildProduction(store, m, 'case-manager', 'ref000000001'), ProductionError, 'nothing new to produce');
  await store.recordCoding(coding(m.id, m.documents[3]!.id, {}));
  const next = await buildProduction(store, m, 'case-manager', 'ref000000001');
  assert.equal(next.productionId, 'dw-2026-0002-P002');
  assert.equal(next.batesFirst, 3, 'numbers continue across productions of the matter');
  assert.equal(next.batesLast, 3, 'only the newly coded document: the earlier two are already produced');
  assert.equal(next.withheld, 1, 'the privilege log is cumulative');
});

test('nothing to produce is refused; an existing file is never replaced', async () => {
  const store = new MemoryStore();
  const m = byId.get('dw-2026-0004')!;
  await assert.rejects(buildProduction(store, m, 'case-manager', 'ref000000001'), ProductionError);
  await store.writeProductionFile(m.id, 'dw-2026-0004-P001', 'DW000001.txt', Buffer.from('x'), 'text/plain');
  await assert.rejects(store.writeProductionFile(m.id, 'dw-2026-0004-P001', 'DW000001.txt', Buffer.from('y'), 'text/plain'), ConflictError);
  assert.equal((await store.readProductionFile(m.id, 'dw-2026-0004-P001', 'DW000001.txt')).toString(), 'x');
});
