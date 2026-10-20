// The simulated sign-in's personas (design section 5.1). The tenant allows
// no app registrations, so there is no real sign-in: the enforcement and
// the logging are real, the people are not (STMT-REAL-SIMULATED).

import type { Matter } from './data.ts';

export type Role = 'reviewer' | 'client-attorney' | 'case-manager' | 'auditor';

export interface Persona {
  id: string;
  role: Role;
  label: string;
  description: string;
  // The matters this persona works on (reviewer: one; client attorney:
  // every matter of the client; case manager and auditor: all, without
  // document content).
  matterIds: string[];
}

function slug(text: string): string {
  return text
    .toLowerCase()
    .replace(/\(fictional\)/g, '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');
}

export function buildPersonas(matters: Matter[]): Persona[] {
  const personas: Persona[] = [];
  for (const m of matters) {
    personas.push({
      id: `reviewer-${m.id}`,
      role: 'reviewer',
      label: `Reviewer, ${m.id}`,
      description: `Reviews ${m.caption}: this matter only.`,
      matterIds: [m.id],
    });
  }
  const clients = [...new Set(matters.map((m) => m.client))].sort();
  for (const client of clients) {
    const ids = matters.filter((m) => m.client === client).map((m) => m.id);
    personas.push({
      id: `client-attorney-${slug(client)}`,
      role: 'client-attorney',
      label: `Client attorney, ${client}`,
      description: `Outside counsel for ${client}: every document of its ${ids.length} matter(s), privileged ones included.`,
      matterIds: ids,
    });
  }
  const all = matters.map((m) => m.id);
  personas.push({
    id: 'case-manager',
    role: 'case-manager',
    label: 'Case manager, DW hosting staff',
    description: "Every matter's status; document content only when building a production.",
    matterIds: all,
  });
  personas.push({
    id: 'auditor',
    role: 'auditor',
    label: 'Auditor',
    description: 'The audit workspace: controls and evidence, document IDs and hashes - never document content.',
    matterIds: all,
  });
  return personas;
}
