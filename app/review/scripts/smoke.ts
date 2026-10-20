// Smoke test of a deployed review app (design section 9, step 5), run by
// the pipeline from an agent - the only place besides the owner's PC the
// app admits. Checks the build that answers, one document per persona
// that may open one, and one refused cross-matter request.
//
//   node scripts/smoke.ts <base URL> <expected build ID>

const [base, expectedBuild] = process.argv.slice(2);
if (!base || !expectedBuild) {
  process.stderr.write('usage: node scripts/smoke.ts <base URL> <expected build ID>\n');
  process.exit(2);
}

const failures: string[] = [];
function check(ok: boolean, what: string): void {
  process.stdout.write(`${ok ? 'ok  ' : 'FAIL'} ${what}\n`);
  if (!ok) failures.push(what);
}

// A new package can take a minute or two to start (a cold F1 longer):
// wait up to five minutes for the expected build to answer.
async function waitForBuild(): Promise<void> {
  const deadline = Date.now() + 5 * 60_000;
  let last = '';
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`${base}/health`);
      last = `${res.status} ${res.headers.get('x-build-id')}`;
      if (res.status === 200 && res.headers.get('x-build-id') === expectedBuild) {
        check(true, `health: build ${expectedBuild} answers`);
        return;
      }
    } catch (err) {
      last = err instanceof Error ? err.message : String(err);
    }
    await new Promise((r) => setTimeout(r, 10_000));
  }
  check(false, `health: build ${expectedBuild} never answered (last: ${last})`);
}

async function signIn(persona: string): Promise<string> {
  const res = await fetch(`${base}/session`, {
    method: 'POST',
    redirect: 'manual',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', Origin: base! },
    body: new URLSearchParams({ persona }),
  });
  await res.arrayBuffer();
  check(res.status === 303, `sign in as ${persona}`);
  return (res.headers.get('set-cookie') ?? '').split(';')[0] ?? '';
}

async function status(path: string, cookie: string): Promise<number> {
  const res = await fetch(`${base}${path}`, { headers: { Cookie: cookie }, redirect: 'manual' });
  await res.arrayBuffer();
  return res.status;
}

await waitForBuild();
if (failures.length === 0) {
  // The matters and personas come from the page itself, so the smoke test
  // needs no copy of the data.
  const signInPage = await (await fetch(`${base}/`)).text();
  const personas = [...signInPage.matchAll(/name="persona" value="([^"]+)"/g)].map((m) => m[1]!);
  check(personas.length > 0, `${personas.length} personas offered`);
  const reviewers = personas.filter((p) => p.startsWith('reviewer-'));

  for (const persona of reviewers) {
    const cookie = await signIn(persona);
    const matter = persona.slice('reviewer-'.length);
    const list = await (await fetch(`${base}/matters/${matter}`, { headers: { Cookie: cookie } })).text();
    const doc = list.match(/\/documents\/([A-Z0-9-]+)"/)?.[1];
    check(doc !== undefined && (await status(`/matters/${matter}/documents/${doc}`, cookie)) === 200, `${persona} opens ${matter}/${doc}`);
  }

  // The wall: the first reviewer asks for the second reviewer's document.
  if (reviewers.length >= 2) {
    const [mine, theirs] = [reviewers[0]!, reviewers[1]!];
    const theirMatter = theirs.slice('reviewer-'.length);
    const cookie = await signIn(theirs);
    const list = await (await fetch(`${base}/matters/${theirMatter}`, { headers: { Cookie: cookie } })).text();
    const doc = list.match(/\/documents\/([A-Z0-9-]+)"/)?.[1];
    const myCookie = await signIn(mine);
    check((await status(`/matters/${theirMatter}/documents/${doc}`, myCookie)) === 404, `${mine} is refused ${theirMatter}/${doc} (404)`);
  }
}

if (failures.length) {
  process.stdout.write(`\n${failures.length} smoke check(s) failed.\n`);
  process.exit(1);
}
process.stdout.write('\nSmoke test passed.\n');
