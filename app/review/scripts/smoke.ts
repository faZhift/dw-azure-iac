// Smoke test of a deployed review app (design section 9, step 5), run by
// the pipeline from an agent - the only place besides the owner's PC the
// app admits. Checks the build that answers, one document per persona
// that may open one, one refused cross-matter request, and that a
// reviewer can't reach productions. Every session it opens, it ends
// (PR 07-8d2: a session ID is a secret for 8 hours; none is left live).
//
// The audit workspace (PR 07-8e): the auditor opens it, the compliance
// site (with its own hash-based policy) and the events; a reviewer is
// refused. --live-holds (prod): every matter's hold, read from Azure with
// the app's own identity, matches the register.
//
// --productions (test only, PR 07-8d2): also a whole production - code a
// document, build, the client's approval, a link, the access code, every
// download checked against the manifest, revocation, 410. Never in prod:
// a production there is written for good (held matters refuse deletes).
//
// --drill / --failover (prod-dr, PR 07-9): that mode's banner is on every
// page, and every production path - even a reviewer's or an unknown link -
// answers 503 "Productions are off" before anything else is decided.
//
// --showcase (prod and prod-dr, showcase S-3a): the public-showcase banner
// is on the page, every response carries X-Robots-Tag noindex, robots.txt
// disallows everything but LinkedIn's link previews, and the home page
// carries the preview card's Open Graph tags.
//
//   node scripts/smoke.ts <base URL> <expected build ID> [--productions] [--live-holds] [--drill | --failover] [--showcase]

import { createHash } from 'node:crypto';

const [base, expectedBuild] = process.argv.slice(2).filter((a) => !a.startsWith('--'));
const fullProductions = process.argv.includes('--productions');
const liveHolds = process.argv.includes('--live-holds');
const showcase = process.argv.includes('--showcase');
const drMode = process.argv.includes('--drill') ? 'drill' : process.argv.includes('--failover') ? 'failover' : 'off';
if (!base || !expectedBuild || (drMode !== 'off' && fullProductions) || (process.argv.includes('--drill') && process.argv.includes('--failover'))) {
  process.stderr.write('usage: node scripts/smoke.ts <base URL> <expected build ID> [--productions] [--live-holds] [--drill | --failover] (--productions never with a DR mode)\n');
  process.exit(2);
}
// What a production path answers: refused (404) normally, off (503) in a
// drill or failover; and the banner that mode puts on every page.
const productionsRefused = drMode === 'off' ? 404 : 503;
const drBanner = { off: '', drill: 'Disaster-recovery drill', failover: 'Regional failover' }[drMode];

const failures: string[] = [];
const sessions: string[] = [];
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

async function post(path: string, form: Record<string, string>, cookie = '') {
  const res = await fetch(`${base}${path}`, {
    method: 'POST',
    redirect: 'manual',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', Origin: base!, Cookie: cookie },
    body: new URLSearchParams(form),
  });
  return { status: res.status, location: res.headers.get('location') ?? '', setCookie: res.headers.get('set-cookie') ?? '', text: await res.text() };
}

async function signIn(persona: string): Promise<string> {
  const res = await post('/session', { persona });
  check(res.status === 303, `sign in as ${persona}`);
  const cookie = res.setCookie.split(';')[0] ?? '';
  sessions.push(cookie);
  return cookie;
}

async function status(path: string, cookie: string): Promise<number> {
  const res = await fetch(`${base}${path}`, { headers: { Cookie: cookie }, redirect: 'manual' });
  await res.arrayBuffer();
  return res.status;
}

async function text(path: string, cookie: string): Promise<string> {
  return (await fetch(`${base}${path}`, { headers: { Cookie: cookie } })).text();
}

async function productionFlow(reviewers: string[], attorneys: string[]): Promise<void> {
  const matter = reviewers[0]!.slice('reviewer-'.length);
  // The client attorney whose home page lists this matter.
  let attorney = '';
  for (const a of attorneys) {
    const cookie = await signIn(a);
    if ((await text('/', cookie)).includes(`/matters/${matter}"`)) {
      attorney = cookie;
      break;
    }
  }
  check(attorney !== '', `a client attorney for ${matter}`);
  if (!attorney) return;
  const docs = [...(await text(`/matters/${matter}`, attorney)).matchAll(/\/documents\/([A-Z0-9-]+)"/g)].map((m) => m[1]!);
  const manager = await signIn('case-manager');
  // Code documents responsive until there is something new to produce
  // (the store is in memory: a fresh deploy starts empty).
  let pid = '';
  for (const doc of docs) {
    await post(`/matters/${matter}/documents/${doc}/coding`, { responsive: 'responsive' }, attorney);
    const built = await post(`/matters/${matter}/productions`, {}, manager);
    if (built.status === 303) {
      pid = built.location.split('/').pop()!;
      break;
    }
  }
  check(pid !== '', `case manager builds a production of ${matter}`);
  if (!pid) return;
  check((await post(`/productions/${pid}/links`, { days: '1' }, manager)).status === 409, 'no link before the client approves (SOD-06)');
  check((await post(`/productions/${pid}/approval`, {}, attorney)).status === 303, `client attorney approves ${pid}`);
  const issued = await post(`/productions/${pid}/links`, { days: '1' }, manager);
  const linkId = issued.text.match(/\/receive\/([0-9a-f]{16})/)?.[1] ?? '';
  const code = issued.text.match(/Access code<\/dt><dd><code>([A-Za-z0-9_-]{43})<\/code>/)?.[1] ?? '';
  check(issued.status === 200 && linkId !== '' && code !== '', 'case manager issues a link');
  check((await post(`/receive/${linkId}`, { code: 'wrong' })).status === 403, 'a wrong access code is refused');
  const unlocked = await post(`/receive/${linkId}`, { code });
  const receiving = unlocked.setCookie.split(';')[0] ?? '';
  check(unlocked.status === 303 && receiving.startsWith('dw_receive='), 'the access code opens the production');
  const manifest = await text(`/receive/${linkId}/files/manifest.sha256`, receiving);
  const lines = manifest.trim().split('\n').filter(Boolean);
  let matching = 0;
  for (const line of lines) {
    const [hash, name] = line.split('  ');
    const bytes = Buffer.from(await (await fetch(`${base}/receive/${linkId}/files/${name}`, { headers: { Cookie: receiving } })).arrayBuffer());
    if (createHash('sha256').update(bytes).digest('hex') === hash) matching++;
  }
  check(lines.length > 0 && matching === lines.length, `${matching} of ${lines.length} files downloaded match the manifest`);
  check((await post(`/links/${linkId}/revocation`, {}, manager)).status === 303, 'case manager revokes the link');
  check((await status(`/receive/${linkId}`, receiving)) === 410, 'a revoked link answers 410');
}

async function auditWorkspace(reviewer: string | undefined): Promise<void> {
  if (reviewer) check((await status('/audit', await signIn(reviewer))) === 404, `${reviewer} is refused the audit workspace (404)`);
  const auditor = await signIn('auditor');
  const workspace = await text('/audit', auditor);
  check(workspace.includes('<h1>Audit workspace</h1>'), 'the auditor opens the audit workspace');
  check(workspace.includes('the same commit as this build'), 'its compliance site was built from the same commit');
  check(/ethical-wall test[^<]*: <strong>\d+ passed, 0 failed<\/strong>/.test(workspace), "this build's ethical-wall test result is shown");
  const site = await fetch(`${base}/audit/site/index.html`, { headers: { Cookie: auditor } });
  const policy = site.headers.get('content-security-policy') ?? '';
  await site.arrayBuffer();
  check(site.status === 200 && /script-src 'sha256-/.test(policy) && !policy.includes('unsafe-inline'), 'the compliance site answers, under its own hash-based policy');
  check((await status('/audit/events', auditor)) === 200, 'the audit events answer');
  if (liveHolds) {
    // The holds table: one row per matter, each with Azure's answer and a match.
    const holds = workspace.split('<h2>Legal holds</h2>')[1]?.split('<h2>')[0] ?? '';
    const rows = holds.match(/<tr><td>dw-[^<]+<\/td>.*<\/tr>/g) ?? [];
    const matching = rows.filter((r) => r.endsWith('<td>yes</td></tr>')).length;
    check(rows.length > 0 && matching === rows.length, `${matching} of ${rows.length} legal holds in Azure match the register (read with the app's identity)`);
  }
}

await waitForBuild();
if (failures.length === 0) {
  // The matters and personas come from the page itself, so the smoke test
  // needs no copy of the data.
  const signInPage = await (await fetch(`${base}/`)).text();
  const personas = [...signInPage.matchAll(/name="persona" value="([^"]+)"/g)].map((m) => m[1]!);
  check(personas.length > 0, `${personas.length} personas offered`);
  if (drBanner) check(signInPage.includes(drBanner), `the ${drMode} banner is on the page`);
  if (showcase) {
    const home = await fetch(`${base}/`);
    check(home.headers.get('x-robots-tag') === 'noindex, nofollow', 'showcase: X-Robots-Tag noindex, nofollow');
    check(signInPage.includes('Public showcase: this is the real platform'), 'showcase: the sandbox banner is on the page');
    check((await (await fetch(`${base}/robots.txt`)).text()) === 'User-agent: LinkedInBot\nAllow: /\n\nUser-agent: *\nDisallow: /\n', 'showcase: robots.txt disallows everything but LinkedIn link previews');
    check(signInPage.includes('<meta property="og:title"') && signInPage.includes('<meta property="og:description"'), 'showcase: the link-preview (Open Graph) tags are on the home page');
    await home.arrayBuffer();
    check(signInPage.includes('a cloud platform you can inspect'), 'showcase: the front door is on the home page');
    for (const page of ['/site/index.html', '/site/docs/ARCHITECTURE.html', '/site/docs/OPERATIONS.html']) {
      const res = await fetch(`${base}${page}`);
      check(res.status === 200 && /'sha256-/.test(res.headers.get('content-security-policy') ?? ''), `showcase: ${page} answers to anyone, under its own hash-based policy`);
      await res.arrayBuffer();
    }
    // S-4c: the navigation bar and the posture strip on every page, and the
    // posture page - before the first nightly file it says so instead; once
    // frozen (W-2) it is the final measurement, never "stale".
    check(/class="shownav"/.test(signInPage) && /class="strip"/.test(signInPage), 'showcase: the navigation bar and the posture strip are on the page');
    const posture = await fetch(`${base}/posture`);
    const postureText = await posture.text();
    check(posture.status === 200 && /<h1>Posture<\/h1>/.test(postureText), 'showcase: /posture answers to anyone');
    check(!/over 36 hours/.test(postureText), 'showcase: the posture page is not stale (or is the final measurement)');
    if (/of our resources compliant/.test(postureText)) check(/SHA-256 <code>[0-9a-f]{64}<\/code>/.test(postureText), 'showcase: the posture page names its file and SHA-256');
  }
  const reviewers = personas.filter((p) => p.startsWith('reviewer-'));

  for (const persona of reviewers) {
    const cookie = await signIn(persona);
    const matter = persona.slice('reviewer-'.length);
    const doc = (await text(`/matters/${matter}`, cookie)).match(/\/documents\/([A-Z0-9-]+)"/)?.[1];
    check(doc !== undefined && (await status(`/matters/${matter}/documents/${doc}`, cookie)) === 200, `${persona} opens ${matter}/${doc}`);
  }

  // The wall: the first reviewer asks for the second reviewer's document.
  if (reviewers.length >= 2) {
    const [mine, theirs] = [reviewers[0]!, reviewers[1]!];
    const theirMatter = theirs.slice('reviewer-'.length);
    const cookie = await signIn(theirs);
    const doc = (await text(`/matters/${theirMatter}`, cookie)).match(/\/documents\/([A-Z0-9-]+)"/)?.[1];
    const myCookie = await signIn(mine);
    check((await status(`/matters/${theirMatter}/documents/${doc}`, myCookie)) === 404, `${mine} is refused ${theirMatter}/${doc} (404)`);
  }

  // Productions (PR 07-8d2): a reviewer never reaches them; an unknown
  // link is simply not found.
  if (reviewers.length) {
    const first = reviewers[0]!;
    const cookie = await signIn(first);
    check((await status(`/matters/${first.slice('reviewer-'.length)}/productions`, cookie)) === productionsRefused, `${first} is refused productions (${productionsRefused})`);
  }
  check((await status('/receive/0000000000000000', '')) === productionsRefused, `an unknown link is ${drMode === 'off' ? 'not found' : 'off'} (${productionsRefused})`);
  await auditWorkspace(reviewers[0]);
  if (fullProductions) await productionFlow(reviewers, personas.filter((p) => p.startsWith('client-attorney-')));
}

// End every session this run opened.
for (const cookie of sessions) {
  await (await fetch(`${base}/session/end`, { method: 'POST', redirect: 'manual', headers: { Origin: base!, Cookie: cookie } })).arrayBuffer();
}

if (failures.length) {
  process.stdout.write(`\n${failures.length} smoke check(s) failed.\n`);
  process.exit(1);
}
process.stdout.write(`\nSmoke test passed (${sessions.length} sessions opened and ended).\n`);
