// The ethical wall (design section 5.2): every request for a matter or a
// document is decided here, on the server, before anything is read. The
// pipeline's wall test (test/wall.test.ts) tries every persona against
// every document of every matter and fails the build on any leak.

import type { DocumentRecord } from './data.ts';
import type { Persona } from './personas.ts';

// Coding that affects access (PR 07-8c stores it): a document coded
// privileged by one reviewer is hidden from the matter's other reviewers.
export interface Coding {
  privileged: boolean;
  by: string; // persona ID
}

// What a persona may see of a matter's document list.
//   full     - titles, and each document can be opened
//   metadata - IDs, type, date, custodian and hash only; nothing opens
//   none     - the matter doesn't exist for this persona (404)
export type MatterAccess = 'full' | 'metadata' | 'none';

export function matterAccess(p: Persona, matterId: string): MatterAccess {
  if (!p.matterIds.includes(matterId)) return 'none';
  switch (p.role) {
    case 'reviewer':
    case 'client-attorney':
      return 'full';
    case 'case-manager':
    case 'auditor':
      return 'metadata';
  }
}

export function canViewDocument(p: Persona, doc: DocumentRecord, coding?: Coding): boolean {
  if (matterAccess(p, doc.matterId) !== 'full') return false;
  if (p.role === 'reviewer' && coding?.privileged && coding.by !== p.id) return false;
  return true;
}
