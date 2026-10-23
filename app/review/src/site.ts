// The compliance site inside the app (PR 07-8e, design section 5.6,
// decision D8): the pages compliance/tools/Build-ComplianceSite.ps1 built
// from the same commit, packaged by the pipeline under site/. Loaded once
// at start, read-only, served only to the auditor.
//
// Each page carries its own scripts and styles inline. The app's policy
// allows none, so each page gets a Content-Security-Policy listing the
// SHA-256 of exactly its own blocks: nothing else can run, and no
// 'unsafe-inline' is ever needed (the builder has no style attributes).

import { createHash } from 'node:crypto';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative, sep } from 'node:path';

export interface SitePage {
  body: Buffer;
  type: string;
  csp: string;
}

export interface Site {
  commit: string | undefined;
  pages: Map<string, SitePage>; // "index.html", "docs/GEN-SSP.html"
}

const TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.json': 'application/json',
  '.svg': 'image/svg+xml',
  '.css': 'text/css; charset=utf-8',
};

// The browser hashes a block as its parser sees it: HTML turns every CR LF
// (and a lone CR) into LF before anything else, so the hash must too - a
// page written with Windows line endings would otherwise be blocked.
function hashes(html: string, tag: 'script' | 'style'): string[] {
  const found = new Set<string>();
  for (const m of html.replace(/\r\n?/g, '\n').matchAll(new RegExp(`<${tag}>([\\s\\S]*?)</${tag}>`, 'g'))) {
    found.add(`'sha256-${createHash('sha256').update(m[1]!, 'utf8').digest('base64')}'`);
  }
  return [...found];
}

// The policy of one page: its own blocks, its inline icon (a data: URL),
// links only - no forms, no framing, no other origin.
export function pageCsp(html: string): string {
  const scripts = hashes(html, 'script');
  const styles = hashes(html, 'style');
  return [
    "default-src 'none'",
    `script-src ${scripts.length ? scripts.join(' ') : "'none'"}`,
    `style-src ${styles.length ? styles.join(' ') : "'none'"}`,
    'img-src data:',
    "form-action 'none'",
    "frame-ancestors 'none'",
    "base-uri 'none'",
  ].join('; ');
}

function walk(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const full = join(dir, name);
    return statSync(full).isDirectory() ? walk(full) : [full];
  });
}

// An absent folder (a local run, or a test) is an empty site: the
// workspace says so instead of failing.
export function loadSite(dir: string): Site {
  const pages = new Map<string, SitePage>();
  if (!existsSync(dir)) return { commit: undefined, pages };
  for (const file of walk(dir)) {
    const type = TYPES[file.slice(file.lastIndexOf('.'))];
    if (!type) continue;
    const body = readFileSync(file);
    const csp = type.startsWith('text/html') ? pageCsp(body.toString('utf8')) : "default-src 'none'";
    pages.set(relative(dir, file).split(sep).join('/'), { body, type, csp });
  }
  const index = pages.get('index.html')?.body.toString('utf8');
  return { commit: index?.match(/"commit":"([0-9a-f]{40})"/)?.[1], pages };
}
