// A test reporter for the build (PR 07-8e): the result of every test, by
// file, as JSON - packaged with the app as evidence/tests.json, so the
// auditor sees what the running build's tests proved (the ethical-wall
// test among them: AC-3, AC-4, SOD-09). The build fails on any failed
// test, so a deployed build's evidence shows them all passing.
//
//   node --test --test-reporter=spec --test-reporter-destination=stdout \
//     --test-reporter=./scripts/test-evidence.ts --test-reporter-destination=test-results/tests.json "test/*.test.ts"

import { basename } from 'node:path';

interface TestEvent {
  type: string;
  data: { name: string; nesting: number; file?: string; skip?: boolean | string; details?: { duration_ms?: number; type?: string } };
}

export default async function* testEvidence(source: AsyncIterable<TestEvent>): AsyncGenerator<string> {
  const files = new Map<string, { passed: number; failed: number; skipped: number; tests: { name: string; result: string }[] }>();
  for await (const event of source) {
    if (event.type !== 'test:pass' && event.type !== 'test:fail') continue;
    const d = event.data;
    if (d.nesting !== 0 || d.details?.type === 'suite' || !d.file) continue;
    const name = basename(d.file);
    const f = files.get(name) ?? { passed: 0, failed: 0, skipped: 0, tests: [] };
    const result = d.skip !== undefined && d.skip !== false ? 'skipped' : event.type === 'test:pass' ? 'passed' : 'failed';
    f[result === 'passed' ? 'passed' : result === 'failed' ? 'failed' : 'skipped']++;
    f.tests.push({ name: d.name, result });
    files.set(name, f);
  }
  const sorted = Object.fromEntries([...files].sort(([a], [b]) => a.localeCompare(b)));
  yield JSON.stringify({ at: new Date().toISOString(), files: sorted }, null, 1) + '\n';
}
