// HTML pages. Server-rendered, no scripts at all (the Content-Security-
// Policy allows none): every value goes through esc(), and documents are
// shown as escaped text, never as markup.

import type { DrMode } from './config.ts';
import type { DocumentRecord, Matter } from './data.ts';
import { maskCardNumbers } from './mask.ts';
import type { Persona } from './personas.ts';
import type { CodingRecord } from './store.ts';
import type { MatterAccess } from './wall.ts';

export function esc(value: string | number): string {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

interface LayoutOptions {
  title: string;
  body: string;
  persona?: Persona | undefined;
  drMode: DrMode;
  showcase?: boolean | undefined;
  strip?: string | undefined; // the posture strip (src/showcase.ts), showcase only
}

// The showcase (ADR-0015): what a visitor must know before doing anything.
const SHOWCASE_BANNER =
  'Public showcase: this is the real platform. Your coding and productions stay in your own sandbox and are gone when you sign out. DW Security Services is fictional and not affiliated with any real company of a similar name.';

// The preview card of a shared link (Open Graph: LinkedIn and the like;
// owner, 2026-11-22). Showcase only. No image, so no og:image.
const SHOWCASE_DESCRIPTION =
  'A fictional eDiscovery provider on a real Azure platform: built only as Terraform code through pull requests, governed by Azure Policy, and documented control by control.';

const DR_BANNERS: Record<DrMode, string> = {
  off: '',
  drill: 'Disaster-recovery drill: productions and links are off; nothing is written to storage.',
  failover: 'Regional failover: review continues from Canada Central; productions and links are paused until West US returns.',
};

// The showcase's navigation (layout C, owner 2026-10-27): the same bar on
// every app page and every public-edition page (Build-ComplianceSite.ps1).
export const SHOWCASE_NAV: { href: string; label: string }[] = [
  { href: '/', label: 'Home' },
  { href: '/site/index.html', label: 'Compliance' },
  { href: '/site/docs/ARCHITECTURE.html', label: 'Architecture' },
  { href: '/site/docs/OPERATIONS.html', label: 'Operations' },
  { href: '/posture', label: 'Posture' },
  { href: '/#review', label: 'Review platform' },
];

export function showcaseNav(): string {
  return `<nav class="shownav" aria-label="Showcase">${SHOWCASE_NAV.map((n) => `<a href="${esc(n.href)}">${esc(n.label)}</a>`).join('')}</nav>`;
}

export function layout({ title, body, persona, drMode, showcase, strip }: LayoutOptions): string {
  const who = persona
    ? `<div class="who">Signed in as <strong>${esc(persona.label)}</strong>
         <form method="post" action="/session/end"><button type="submit">Switch persona</button></form></div>`
    : '';
  const drill = drMode === 'off' ? '' : `<div class="drill">${DR_BANNERS[drMode]}</div>`;
  const sandbox = showcase ? `<div class="synthetic">${esc(SHOWCASE_BANNER)}</div>` : '';
  const preview = showcase
    ? `<meta name="description" content="${esc(SHOWCASE_DESCRIPTION)}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="DW Review">
<meta property="og:title" content="${esc(title)} - DW Review">
<meta property="og:description" content="${esc(SHOWCASE_DESCRIPTION)}">
`
    : '';
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)} - DW Review</title>
${preview}<link rel="stylesheet" href="/static/app.css">
</head>
<body>
<div class="synthetic">Synthetic data, simulated accounts: a DW Security Services lab. Every person, company, case and number here is fictional.</div>
${sandbox}
${drill}
<header>
  <a class="logo" href="/" aria-label="DW Review home"><span class="d">D</span><span class="w">W</span></a>
  <span class="product">Review</span>
  ${who}
</header>
${showcase ? showcaseNav() + (strip ?? '') : ''}
<main>
${body}
</main>
</body>
</html>`;
}

// nested: under the showcase's front door, as a subsection.
export function signInPage(personas: Persona[], nested = false): string {
  const cards = personas
    .map(
      (p) => `<li class="card">
  <form method="post" action="/session">
    <input type="hidden" name="persona" value="${esc(p.id)}">
    <button type="submit"><span class="label">${esc(p.label)}</span>
    <span class="desc">${esc(p.description)}</span></button>
  </form>
</li>`,
    )
    .join('\n');
  const h = nested ? 'h3' : 'h1';
  return `<${h}>Sign in as...</${h}>
<p class="note">There are no real accounts: the tenant allows no app registrations. Pick a persona.
What each one may see is decided on the server, and everything it does is logged.</p>
<ul class="cards">
${cards}
</ul>`;
}

// The showcase's front door (S-3b, ADR-0015): what this is and where to
// look, above the personas. The pages are the compliance site's public
// edition, served at /site/ (built and leak-checked by the pipeline).
// Layout C (owner, 2026-10-27): a two-by-two grid, Compliance first and
// accented.
const TOUR: { href: string; label: string; desc: string }[] = [
  { href: '/site/index.html', label: 'Compliance', desc: 'Thirteen frameworks: every control, document, gap, risk and accepted exception, and Azure Policy measuring them.' },
  { href: '/site/docs/ARCHITECTURE.html', label: 'Architecture', desc: 'Regions, networks, identities and data protection, with the decision record behind each choice.' },
  { href: '/site/docs/OPERATIONS.html', label: 'Operations', desc: 'How a change is made and approved, the nightly checks, disaster recovery drills, incidents and lessons.' },
  { href: '/site/docs/STMT-REAL-SIMULATED.html', label: 'What is real', desc: 'The line between the fictional company and the real platform, controls and evidence.' },
];

export function frontDoor(): string {
  const cards = TOUR.map(
    (t, i) => `<li class="card${i === 0 ? ' lead' : ''}"><a class="tour" href="${esc(t.href)}"><span class="label">${esc(t.label)}</span>
<span class="desc">${esc(t.desc)}</span></a></li>`,
  ).join('\n');
  return `<h1>DW Security Services: a cloud platform you can inspect</h1>
<p>DW Security Services is a fictional eDiscovery provider. Its platform is real: built only as Terraform code through pull requests,
governed by Azure Policy, recovered across regions in drills, and documented control by control. Look around, then use the review
platform below as any persona - your changes stay in your own sandbox.</p>
<ul class="cards tour2x2">
${cards}
</ul>
<h2 id="review">The review platform</h2>`;
}

export function homePage(persona: Persona, matters: Matter[]): string {
  if (matters.length === 0) return '<h1>Your matters</h1><p>No matters.</p>';
  const rows = matters
    .map(
      (m) => `<tr><td><a href="/matters/${esc(m.id)}">${esc(m.id)}</a></td><td>${esc(m.client)}</td>
<td>${esc(m.caption)}</td><td>${esc(m.documents.length)}</td></tr>`,
    )
    .join('\n');
  const heading = persona.role === 'auditor' ? 'Matters (document IDs and hashes only)' : 'Your matters';
  const workspace = persona.role === 'auditor' ? '<p><a href="/audit">Audit workspace</a>: the compliance site, and live evidence from this platform.</p>\n' : '';
  return `${workspace}<h1>${esc(heading)}</h1>
<table><thead><tr><th>Matter</th><th>Client</th><th>Case</th><th>Documents</th></tr></thead>
<tbody>
${rows}
</tbody></table>`;
}

// A document's current coding in a few words (matter list).
function codingSummary(c: CodingRecord | undefined): string {
  if (!c) return '<span class="note">not coded</span>';
  const flags = [c.responsive ?? 'no call', c.privileged ? 'privileged' : '', c.confidential ? 'confidential' : '', c.hot ? 'hot' : '']
    .filter(Boolean)
    .join(', ');
  return esc(flags);
}

export function matterPage(
  matter: Matter,
  access: MatterAccess,
  docs: DocumentRecord[],
  latest: Map<string, CodingRecord> = new Map(),
): string {
  const full = access === 'full';
  const rows = docs
    .map((d) => {
      const id = full ? `<a href="/matters/${esc(matter.id)}/documents/${esc(d.id)}">${esc(d.id)}</a>` : esc(d.id);
      const title = full ? `<td>${esc(d.title)}</td>` : '';
      return `<tr><td>${id}</td>${title}<td>${esc(d.type)}</td><td>${esc(d.date)}</td><td>${esc(d.custodian)}</td>
<td>${codingSummary(latest.get(d.id))}</td><td class="hash">${esc(d.sha256)}</td></tr>`;
    })
    .join('\n');
  const titleHead = full ? '<th>Title</th>' : '';
  const note = full ? '' : '<p class="note">Metadata only: this persona never sees document content.</p>';
  return `<h1>${esc(matter.id)}</h1>
<p class="caption">${esc(matter.caption)}</p>
<p>Client: ${esc(matter.client)}. ${esc(matter.caseType)}. Opened ${esc(matter.opened)}.</p>
${note}
<table><thead><tr><th>Document</th>${titleHead}<th>Type</th><th>Date</th><th>Custodian</th><th>Coding</th><th>SHA-256</th></tr></thead>
<tbody>
${rows}
</tbody></table>`;
}

function checkbox(name: string, label: string, checked: boolean): string {
  return `<label><input type="checkbox" name="${name}" value="1"${checked ? ' checked' : ''}> ${esc(label)}</label>`;
}

function codingForm(matter: Matter, doc: DocumentRecord, current: CodingRecord | undefined): string {
  const r = current?.responsive ?? '';
  const option = (value: string, label: string) =>
    `<option value="${value}"${r === value ? ' selected' : ''}>${esc(label)}</option>`;
  return `<form class="coding" method="post" action="/matters/${esc(matter.id)}/documents/${esc(doc.id)}/coding">
  <h2>Code this document</h2>
  <label>Responsiveness <select name="responsive">${option('', 'No call yet')}${option('responsive', 'Responsive')}${option('not-responsive', 'Not responsive')}</select></label>
  ${checkbox('privileged', 'Privileged (withheld from production; hidden from other reviewers)', current?.privileged ?? false)}
  ${checkbox('confidential', 'Confidential', current?.confidential ?? false)}
  ${checkbox('hot', 'Hot', current?.hot ?? false)}
  <label>Note <input type="text" name="note" maxlength="500" value="${esc(current?.note ?? '')}"></label>
  <button type="submit">Save coding</button>
  <p class="note">Every save is a new entry: the history below is never rewritten (an append-only ledger in production).</p>
</form>`;
}

function codingHistory(history: CodingRecord[]): string {
  if (history.length === 0) return '<p class="note">No coding yet.</p>';
  const rows = history
    .map(
      (c) => `<tr><td>${esc(c.at.replace('T', ' ').slice(0, 19))} UTC</td><td>${esc(c.persona)}</td><td>${codingSummary(c)}</td>
<td>${esc(c.note)}</td></tr>`,
    )
    .join('\n');
  return `<table><thead><tr><th>When</th><th>Who</th><th>Coding</th><th>Note</th></tr></thead><tbody>
${rows}
</tbody></table>`;
}

export function documentPage(matter: Matter, doc: DocumentRecord, text: string, history: CodingRecord[], canCode: boolean): string {
  const current = history.at(-1);
  return `<p><a href="/matters/${esc(matter.id)}">${esc(matter.id)}</a></p>
<h1>${esc(doc.id)}: ${esc(doc.title)}</h1>
<p>${esc(doc.type)}, ${esc(doc.date)}, custodian ${esc(doc.custodian)}. SHA-256 <span class="hash">${esc(doc.sha256)}</span></p>
<pre class="document">${esc(maskCardNumbers(text))}</pre>
${canCode ? codingForm(matter, doc, current) : ''}
<h2>Coding history</h2>
${codingHistory(history)}`;
}

export function notFoundPage(): string {
  return '<h1>Not found</h1><p>There is nothing here, or nothing you may see.</p>';
}
