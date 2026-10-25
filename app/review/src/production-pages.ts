// The productions' pages (PR 07-8d2, design section 5.4). Like every page:
// server-rendered, no scripts, every value through esc().

import type { Matter } from './data.ts';
import { esc } from './html.ts';
import { LINK_DEFAULT_DAYS, LINK_MAX_DAYS, MANIFEST, PRIVILEGE_LOG, type ProductionPlan, batesLabel } from './productions.ts';
import type { ApprovalRecord, LinkRecord, ProductionRecord } from './store.ts';

// What a persona may do with a matter's productions.
//   manage  - the case manager: build, issue and revoke links
//   approve - the client's attorney: see and approve (SOD-06)
export type ProductionAccess = 'manage' | 'approve';

function when(iso: string): string {
  return `${iso.replace('T', ' ').slice(0, 16)} UTC`;
}

function range(p: ProductionRecord): string {
  return p.batesFirst === p.batesLast ? batesLabel(p.batesFirst) : `${batesLabel(p.batesFirst)}-${batesLabel(p.batesLast)}`;
}

export function isApproved(p: ProductionRecord, approvals: ApprovalRecord[]): boolean {
  return approvals.some((a) => a.manifestSha256 === p.manifestSha256);
}

export function linkState(l: LinkRecord, now = Date.now()): 'active' | 'expired' | 'revoked' {
  if (l.revokedAt) return 'revoked';
  return Date.parse(l.expiresAt) <= now ? 'expired' : 'active';
}

export function productionsPage(
  matter: Matter,
  access: ProductionAccess,
  plan: ProductionPlan,
  productions: { production: ProductionRecord; approved: boolean; links: number }[],
): string {
  const rows = productions
    .map(
      ({ production: p, approved, links }) => `<tr><td><a href="/productions/${esc(p.productionId)}">${esc(p.productionId)}</a></td>
<td>${esc(range(p))}</td><td>${esc(p.documents)}</td><td>${esc(p.withheld)}</td><td>${esc(when(p.at))}</td>
<td>${approved ? 'approved by the client' : '<span class="note">awaiting the client</span>'}</td><td>${esc(links)}</td></tr>`,
    )
    .join('\n');
  const table = productions.length
    ? `<table><thead><tr><th>Production</th><th>Bates</th><th>Produced</th><th>Withheld</th><th>Built</th><th>Approval</th><th>Links</th></tr></thead>
<tbody>
${rows}
</tbody></table>`
    : '<p class="note">No productions yet.</p>';
  const build =
    access === 'manage'
      ? plan.produced.length
        ? `<form method="post" action="/matters/${esc(matter.id)}/productions"><button type="submit">Build a production</button></form>`
        : '<p class="note">Nothing new to build: no document is coded responsive and not privileged, or all of them are already produced.</p>'
      : '';
  return `<p><a href="/matters/${esc(matter.id)}">${esc(matter.id)}</a></p>
<h1>${esc(matter.id)}: productions</h1>
<p>A new production would hold <strong>${esc(plan.produced.length)}</strong> document(s) coded responsive and not privileged,
and list <strong>${esc(plan.withheld.length)}</strong> withheld as privileged in its privilege log.
${esc(plan.alreadyProduced)} responsive document(s) are already in earlier productions. ${esc(plan.notResponsive)} are not responsive;
${esc(plan.notReviewed)} have no responsiveness call yet and are left out.</p>
${build}
${table}`;
}

export function productionPage(
  p: ProductionRecord,
  access: ProductionAccess,
  approvals: ApprovalRecord[],
  links: LinkRecord[],
  notice = '',
): string {
  const approved = isApproved(p, approvals);
  const files = p.files
    .map(
      (f) => `<tr><td>${esc(f.fileName)}</td><td>${esc(f.bates ?? '')}</td><td>${esc(f.documentId ?? '')}</td>
<td>${esc(f.bytes)}</td><td class="hash">${esc(f.sha256)}</td></tr>`,
    )
    .join('\n');
  const approvalRows = approvals
    .map((a) => `<li>${esc(when(a.at))}: approved by ${esc(a.approvedBy)} (manifest ${esc(a.manifestSha256.slice(0, 12))}...)</li>`)
    .join('\n');
  let approval: string;
  if (approved) approval = `<p>Approved by the client.</p><ul>${approvalRows}</ul>`;
  else if (access === 'approve')
    approval = `<form method="post" action="/productions/${esc(p.productionId)}/approval">
  <p>As the client's counsel, approve this exact production (its manifest's SHA-256 is recorded with your approval).</p>
  <button type="submit">Approve for release</button></form>`;
  else approval = '<p class="note">Awaiting the client attorney\'s approval: no link can be issued before it (SOD-06).</p>';

  const linkRows = links
    .map((l) => {
      const state = linkState(l);
      const revoke =
        access === 'manage' && state === 'active'
          ? `<form method="post" action="/links/${esc(l.linkId)}/revocation"><button type="submit">Revoke</button></form>`
          : '';
      return `<tr><td>${esc(l.linkId)}</td><td>${esc(when(l.at))}</td><td>${esc(when(l.expiresAt))}</td><td>${esc(state)}</td>
<td>${esc(l.downloads)}</td><td>${revoke}</td></tr>`;
    })
    .join('\n');
  const linkTable = links.length
    ? `<table><thead><tr><th>Link</th><th>Issued</th><th>Expires</th><th>State</th><th>Downloads</th><th></th></tr></thead><tbody>
${linkRows}
</tbody></table>`
    : '<p class="note">No links issued.</p>';
  const days = Array.from({ length: LINK_MAX_DAYS }, (_, i) => i + 1)
    .map((d) => `<option value="${d}"${d === LINK_DEFAULT_DAYS ? ' selected' : ''}>${d} day${d === 1 ? '' : 's'}</option>`)
    .join('');
  const issue =
    access === 'manage' && approved
      ? `<form method="post" action="/productions/${esc(p.productionId)}/links">
  <label>Expires after <select name="days">${days}</select></label>
  <button type="submit">Issue a link</button></form>`
      : '';
  return `<p><a href="/matters/${esc(p.matterId)}/productions">${esc(p.matterId)} productions</a></p>
${notice}
<h1>${esc(p.productionId)}</h1>
<p>Bates ${esc(range(p))}: ${esc(p.documents)} document(s) produced, ${esc(p.withheld)} withheld (privilege log).
Built ${esc(when(p.at))} by ${esc(p.builtBy)}. Manifest SHA-256 <span class="hash">${esc(p.manifestSha256)}</span></p>
<table><thead><tr><th>File</th><th>Bates</th><th>Document</th><th>Bytes</th><th>SHA-256</th></tr></thead><tbody>
${files}
</tbody></table>
<h2>Client approval</h2>
${approval}
<h2>Links</h2>
${issue}
${linkTable}`;
}

// Shown once: the access code exists nowhere else.
export function linkIssuedPage(p: ProductionRecord, url: string, code: string, expiresAt: string): string {
  return `<p><a href="/productions/${esc(p.productionId)}">${esc(p.productionId)}</a></p>
<h1>Link issued</h1>
<p class="warn">Copy the access code now: it is shown only this once, and only its hash is stored.
Send the link and the code separately (for example the link by email, the code by phone).</p>
<dl class="secret">
  <dt>Link</dt><dd><code>${esc(url)}</code></dd>
  <dt>Access code</dt><dd><code>${esc(code)}</code></dd>
  <dt>Expires</dt><dd>${esc(when(expiresAt))}</dd>
</dl>`;
}

export function receiveCodePage(linkId: string, wrong: boolean): string {
  const error = wrong ? '<p class="warn">That access code is not right.</p>' : '';
  return `<h1>A production has been shared with you</h1>
<p>Enter the access code you were given separately.</p>
${error}
<form method="post" action="/receive/${esc(linkId)}">
  <label>Access code <input type="password" name="code" autocomplete="off" required maxlength="100"></label>
  <button type="submit">Open</button>
</form>`;
}

export function receiveFilesPage(linkId: string, p: ProductionRecord, l: LinkRecord): string {
  const rows = p.files
    .map(
      (f) => `<tr><td><a href="/receive/${esc(linkId)}/files/${esc(f.fileName)}">${esc(f.fileName)}</a></td><td>${esc(f.bates ?? '')}</td>
<td>${esc(f.bytes)}</td><td class="hash">${esc(f.sha256)}</td></tr>`,
    )
    .join('\n');
  return `<h1>Production ${esc(p.productionId)}</h1>
<p>Bates ${esc(range(p))}. This link expires ${esc(when(l.expiresAt))}. Every download is recorded.</p>
<p class="note">${esc(PRIVILEGE_LOG)} lists the documents withheld as privileged. ${esc(MANIFEST)} lists every file's SHA-256:
check them with <code>sha256sum -c ${esc(MANIFEST)}</code>.</p>
<table><thead><tr><th>File</th><th>Bates</th><th>Bytes</th><th>SHA-256</th></tr></thead><tbody>
${rows}
</tbody></table>`;
}

export function linkGonePage(state: 'expired' | 'revoked'): string {
  return `<h1>This link is no longer valid</h1><p>It has ${state === 'expired' ? 'expired' : 'been revoked'}. Ask the sender for a new one.</p>`;
}

export function productionsOffPage(mode: 'drill' | 'failover'): string {
  const why =
    mode === 'drill'
      ? 'During a disaster-recovery drill nothing is produced, issued or downloaded.'
      : 'During a regional failover the documents are a read-only copy, so nothing is produced, issued or downloaded until West US returns.';
  return `<h1>Productions are off</h1><p>${why}</p>`;
}
