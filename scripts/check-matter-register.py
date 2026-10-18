"""Matter registers (stage 07, ADR-0014; owner 2026-10-18): an entry is
never removed, and a matter's status only moves forward - open -> closed ->
disposed. A disposed matter's entry is the record behind its destruction
certificate, so it must stay, and stay disposed.

Compares every terraform/environments/<env>-matters.json with the first
parent commit (HEAD~1): for a PR's dry run, main as it is now; for a
deploy, main before the merge. Terraform's own validation covers the rest
(ID format, hold tag, no disposal while held). Needs git history one
commit deep. Run from the repository root.
"""
import glob
import json
import subprocess
import sys

ORDER = {'open': 0, 'closed': 1, 'disposed': 2}


def at_parent(path):
    """The file's content at HEAD~1, or None if it didn't exist there."""
    exists = subprocess.run(['git', 'cat-file', '-e', f'HEAD~1:{path}'], capture_output=True)
    if exists.returncode != 0:
        # Distinguish "no such file at HEAD~1" from "no HEAD~1 at all".
        if subprocess.run(['git', 'rev-parse', '--verify', '--quiet', 'HEAD~1'], capture_output=True).returncode != 0:
            sys.exit('check-matter-register: no parent commit (HEAD~1) - the checkout needs fetchDepth 2 or more.')
        return None
    return json.loads(subprocess.run(['git', 'show', f'HEAD~1:{path}'], capture_output=True, text=True, check=True).stdout)


def main():
    problems = []
    # Forward slashes, as git writes paths (glob uses backslashes on Windows).
    now = {p.replace('\\', '/') for p in glob.glob('terraform/environments/*-matters.json')}
    before = subprocess.run(['git', 'ls-tree', '--name-only', 'HEAD~1', 'terraform/environments/'],
                            capture_output=True, text=True).stdout.split()
    for path in sorted(p for p in before if p.endswith('-matters.json') and p not in now):
        problems.append(f'{path} was removed: a matter register is never deleted')

    for path in sorted(now):
        with open(path, encoding='utf-8') as f:
            head = json.load(f)['matters']
        for id_, m in head.items():
            if m.get('status') not in ORDER:
                problems.append(f'{path}: {id_} has status {m.get("status")!r} (open, closed or disposed)')
        parent = at_parent(path)
        if parent is None:
            print(f'{path}: new register, {len(head)} matter(s)')
            continue
        for id_, m in parent['matters'].items():
            if id_ not in head:
                problems.append(f'{path}: {id_} was removed - entries are never removed; a disposed matter keeps its entry')
                continue
            was, now_ = m.get('status'), head[id_].get('status')
            if was in ORDER and now_ in ORDER and ORDER[now_] < ORDER[was]:
                problems.append(f'{path}: {id_} went from {was} back to {now_} - status only moves forward (open -> closed -> disposed)')
        changed = sorted(i for i in head if i in parent['matters'] and head[i] != parent['matters'][i])
        added = sorted(i for i in head if i not in parent['matters'])
        print(f'{path}: {len(head)} matter(s); added {added or "none"}, changed {changed or "none"}')

    if problems:
        for p in problems:
            print(f'##vso[task.logissue type=error]{p}')
        sys.exit(1)
    print('Matter registers: no entry removed, no status moved backwards.')


if __name__ == '__main__':
    main()
