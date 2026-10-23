// Integration tests against Azure (design section 9, step 1): the Azure
// store against dev's database and dev's test matter dw-2026-9002, as the
// pipeline identity (TOKEN_SOURCE=azure-cli). Skipped unless INTEGRATION=1
// - the pipeline runs them after dev's database migrations and document
// load, on deploys only.

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { AzureStore } from '../src/azure.ts';
import { loadMatters } from '../src/data.ts';
import { sessionRef } from '../src/sessions.ts';
import { makeTokenProvider } from '../src/tokens.ts';

const enabled = process.env.INTEGRATION === '1';
const store = enabled
  ? new AzureStore({
      sqlServer: process.env.SQL_SERVER ?? '',
      sqlDatabase: process.env.SQL_DATABASE ?? '',
      storageAccount: process.env.STORAGE_ACCOUNT ?? '',
      getToken: makeTokenProvider('azure-cli'),
      connectRetrySeconds: 180, // dev's serverless database may be waking
    })
  : undefined;
const DEV = fileURLToPath(new URL('../data/dev', import.meta.url));

test('documents come from the matter account and match their recorded SHA-256', { skip: !enabled }, async () => {
  const matter = loadMatters(DEV).find((m) => m.id === 'dw-2026-9002');
  assert.ok(matter, 'dev test matter dw-2026-9002 is in app/review/data/dev');
  for (const doc of matter.documents) {
    const text = await store!.documentText(doc);
    assert.equal(text, doc.text, `${doc.id} read from storage equals the repository's copy`);
  }
});

test('sessions: created, found, ended', { skip: !enabled }, async () => {
  const s = await store!.createSession('reviewer-dw-2026-9002');
  assert.equal((await store!.getSession(s.id))?.personaId, 'reviewer-dw-2026-9002');
  await store!.endSession(s.id);
  assert.equal(await store!.getSession(s.id), undefined);
});

test('coding is appended to the ledger and read back in order', { skip: !enabled }, async () => {
  const documentId = 'DW9002-000001';
  const before = (await store!.codingHistory('dw-2026-9002', documentId)).length;
  const at = new Date().toISOString();
  const base = { matterId: 'dw-2026-9002', documentId, confidential: false, hot: false, persona: 'integration-test', sessionRef: sessionRef('integration'), at };
  await store!.recordCoding({ ...base, responsive: 'responsive', privileged: false, note: `integration run ${at}` });
  await store!.recordCoding({ ...base, responsive: null, privileged: true, note: `integration run ${at}, second` });
  const history = await store!.codingHistory('dw-2026-9002', documentId);
  assert.equal(history.length, before + 2);
  assert.equal(history.at(-1)?.privileged, true, 'the latest row is the current coding');
  assert.equal((await store!.latestCodings('dw-2026-9002')).get(documentId)?.note, `integration run ${at}, second`);
  await store!.recordAudit({ at, event: 'integration.test', persona: 'integration-test', detail: 'ledger write check' });
});

// Productions against Azure (PR 07-8d2), with the app's own rights: the
// pipeline identity holds role-iaclab-review-app on dev's resource group
// (PR 07-8d1), so these writes prove exactly the path production uses.
// Store-level, with a production ID and Bates number unique to this run
// (the build logic itself is tested in productions.test.ts): every run
// adds a few hundred bytes to dev's test matter, which can't be deleted -
// they go when dw-2026-9002 is disposed.
test('productions: create-only files, ledger rows, and duplicates refused', { skip: !enabled }, async () => {
  const { ConflictError } = await import('../src/store.ts');
  const { sha256 } = await import('../src/productions.ts');
  const stamp = String(Date.now()).slice(-9);
  const pid = `dw-2026-9002-I${stamp}`;
  const content = Buffer.from(`[SYNTHETIC - DW Security Services lab] integration test file for ${pid}\n`, 'utf8');
  await store!.writeProductionFile('dw-2026-9002', pid, 'DW000001.txt', content, 'text/plain; charset=utf-8');
  await assert.rejects(
    store!.writeProductionFile('dw-2026-9002', pid, 'DW000001.txt', Buffer.from('replaced'), 'text/plain'),
    ConflictError,
    'an existing production file is never replaced',
  );
  assert.equal(sha256(await store!.readProductionFile('dw-2026-9002', pid, 'DW000001.txt')), sha256(content));

  const record = {
    productionId: pid,
    matterId: 'dw-2026-9002',
    batesFirst: Number(stamp),
    batesLast: Number(stamp),
    documents: 1,
    withheld: 0,
    manifestSha256: sha256(`${sha256(content)}  DW000001.txt\n`),
    builtBy: 'integration-test',
    sessionRef: sessionRef('integration'),
    at: new Date().toISOString(),
    files: [{ fileName: 'DW000001.txt', documentId: 'DW9002-000002', bates: 'DW000001', sha256: sha256(content), bytes: content.length }],
  };
  await store!.recordProduction(record);
  await assert.rejects(store!.recordProduction(record), ConflictError, 'the same production twice is refused (unique keys)');
  const back = await store!.production(pid);
  assert.equal(back?.files[0]?.sha256, sha256(content));
  assert.ok((await store!.productions('dw-2026-9002')).some((p) => p.productionId === pid));

  await store!.recordApproval({ productionId: pid, manifestSha256: record.manifestSha256, approvedBy: 'integration-test', sessionRef: record.sessionRef });
  assert.equal((await store!.approvals(pid))[0]?.manifestSha256, record.manifestSha256);
  const linkId = stamp.padStart(16, '0').replace(/[^0-9a-f]/g, '0');
  await store!.recordLink({
    linkId,
    productionId: pid,
    codeSha256: sha256('integration'),
    expiresAt: new Date(Date.now() + 60_000).toISOString(),
    issuedBy: 'integration-test',
    sessionRef: record.sessionRef,
  });
  await store!.recordDownload({ linkId, fileName: 'DW000001.txt', sha256: sha256(content), clientAddress: null });
  await store!.recordRevocation(linkId, 'integration-test', record.sessionRef);
  const link = await store!.link(linkId);
  assert.equal(link?.downloads, 1);
  assert.ok(link?.revokedAt, 'the revocation is read back with the link');
  const short = await store!.createSession('receiving:integration', 60_000);
  assert.equal((await store!.getSession(short.id))?.personaId, 'receiving:integration');
  await store!.endSession(short.id);
});

// The audit workspace's reads (PR 07-8e). Holds come live from the matter
// account through Get Container Properties: dev's test matter is open with
// no hold; the canary dw-2026-9001 was disposed (PR 154), its container
// gone. In dev the pipeline identity could also read container properties
// through its deployer role; prod's smoke test proves the app's own role.
test('the audit workspace: holds live from Azure, and the ledgers read back', { skip: !enabled }, async () => {
  const holds = await store!.containerHolds(['dw-2026-9002', 'dw-2026-9001']);
  assert.deepEqual(holds.get('dw-2026-9002'), { exists: true, legalHold: false, immutabilityPolicy: false });
  assert.deepEqual(holds.get('dw-2026-9001'), { exists: false, legalHold: false, immutabilityPolicy: false });
  const events = await store!.auditEvents({ limit: 5, event: 'integration.test' });
  assert.ok(events.length > 0 && events.every((e) => e.event === 'integration.test'), 'filtered by event, newest first');
  assert.ok(events.length <= 5);
  const productions = await store!.allProductions();
  assert.ok(productions.some((p) => p.matterId === 'dw-2026-9002' && p.files.length > 0), "the productions test's production, with its files");
  assert.ok((await store!.allLinks()).length > 0);
  assert.ok((await store!.allApprovals()).length > 0);
});
