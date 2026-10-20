// The ethical-wall test (design section 5.2): every persona against every
// document of every matter. The expectations are built here from the raw
// data, independently of src/wall.ts and src/personas.ts, so a bug in
// either can't also hide its own leak.

import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { loadMatters } from '../src/data.ts';
import { buildPersonas } from '../src/personas.ts';
import { canViewDocument, matterAccess } from '../src/wall.ts';

const DATA = fileURLToPath(new URL('../data/matters', import.meta.url));
const matters = loadMatters(DATA);
const personas = buildPersonas(matters);

// Straight from the files: matter ID -> client.
const clientOf = new Map<string, string>();
for (const dir of readdirSync(DATA)) {
  const raw = JSON.parse(readFileSync(join(DATA, dir, 'matter.json'), 'utf8'));
  clientOf.set(raw.id, raw.client);
}

function expectedViewable(personaId: string, matterId: string): boolean {
  if (personaId.startsWith('reviewer-')) return personaId === `reviewer-${matterId}`;
  if (personaId.startsWith('client-attorney-')) {
    const client = clientOf.get(matterId) ?? '';
    // Every matter of the same client, and no other.
    const sameClient = [...clientOf].filter(([, c]) => c === client).map(([id]) => id);
    const persona = personas.find((p) => p.id === personaId);
    return sameClient.includes(matterId) && persona?.label === `Client attorney, ${client}`;
  }
  return false; // case manager, auditor: never document content
}

test('there is a persona for every matter, every client, the case manager and the auditor', () => {
  assert.equal(personas.filter((p) => p.role === 'reviewer').length, matters.length);
  assert.equal(personas.filter((p) => p.role === 'client-attorney').length, new Set(clientOf.values()).size);
  assert.ok(personas.some((p) => p.id === 'case-manager'));
  assert.ok(personas.some((p) => p.id === 'auditor'));
});

test('every persona against every document of every matter: no leak, nothing missing', () => {
  let checked = 0;
  const leaks: string[] = [];
  const missing: string[] = [];
  for (const p of personas) {
    for (const m of matters) {
      for (const d of m.documents) {
        const got = canViewDocument(p, d);
        const want = expectedViewable(p.id, m.id);
        if (got && !want) leaks.push(`${p.id} -> ${m.id}/${d.id}`);
        if (!got && want) missing.push(`${p.id} -> ${m.id}/${d.id}`);
        checked++;
      }
    }
  }
  assert.deepEqual(leaks, [], `LEAK: personas can open documents outside their matters`);
  assert.deepEqual(missing, [], 'personas are refused documents of their own matters');
  assert.equal(checked, personas.length * matters.reduce((n, m) => n + m.documents.length, 0));
});

test('a reviewer outside a matter does not even learn the matter exists', () => {
  for (const p of personas.filter((x) => x.role === 'reviewer')) {
    for (const m of matters) {
      assert.equal(matterAccess(p, m.id), p.matterIds.includes(m.id) ? 'full' : 'none');
    }
  }
});

test('the case manager and the auditor see metadata of every matter, content of none', () => {
  for (const id of ['case-manager', 'auditor']) {
    const p = personas.find((x) => x.id === id)!;
    for (const m of matters) assert.equal(matterAccess(p, m.id), 'metadata');
  }
});

test('a document coded privileged by one reviewer is hidden from the others, not from the client attorney', () => {
  const m = matters[0]!;
  const d = m.documents[0]!;
  const reviewer = personas.find((p) => p.id === `reviewer-${m.id}`)!;
  const attorney = personas.find((p) => p.role === 'client-attorney' && p.matterIds.includes(m.id))!;
  const other = { ...reviewer, id: `${reviewer.id}-second` }; // a second reviewer on the same matter
  const coding = { privileged: true, by: reviewer.id };
  assert.equal(canViewDocument(reviewer, d, coding), true, 'the reviewer who coded it still sees it');
  assert.equal(canViewDocument(other, d, coding), false, 'another reviewer must not');
  assert.equal(canViewDocument(attorney, d, coding), true, 'the client attorney sees privileged documents');
});
