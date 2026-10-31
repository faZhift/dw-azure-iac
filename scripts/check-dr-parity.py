"""Fail if prod-dr no longer builds everything prod does (roadmap R2).

The owner's rule (2026-10-04): if the main region goes down, the DR region
resumes with NO missing or damaged workflows. terraform/environments/prod
and terraform/environments/prod-dr must therefore stay the same build in
two regions: the same provider settings, the same modules with the same
arguments, the same input variables and outputs. A change to one without
the other fails here.

Some differences are the point of DR (the region, non-overlapping
networks, how the database gets there, each side's own DR switches).
Those are listed in ALLOWED below; changing that list is a reviewed line
of a pull request, so every new difference is a deliberate decision.

Runs in the pipeline's Validate stage; no Azure access needed.
    python scripts/check-dr-parity.py      # exit 1 on any difference
"""
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
PROD = REPO / 'terraform/environments/prod'
DR = REPO / 'terraform/environments/prod-dr'

# Intended differences. 'args' = module arguments whose value may differ
# (or exist on one side only); everything else is compared exactly.
ALLOWED = {
    # Module calls on one side only.
    'modules': {
        # The matter keys (stage 07, ADR-0014): prod-dr reads prod's matter
        # storage through its geo-redundant secondary, so its keys are
        # prod's vault, which Key Vault itself replicates to the paired
        # region and keeps readable during a West US outage. A Canada
        # Central keys vault would hold no key anyone uses.
        # The matter account too (PR 07-7b): one account, read-access
        # geo-redundant - prod-dr's app reads its secondary in East US.
        'prod': {'matter_keys', 'matter_storage'},
        'prod-dr': set(),
    },
    'module_args': {
        # The region itself comes in through locals, so module text is
        # identical; only what has to be spelled out differs.
        'networking': {
            # prod-dr's ranges never overlap prod's, so the two can be
            # connected later without renumbering.
            'dmz_vnet_cidr', 'dmz_subnet_cidr', 'internal_vnet_cidr',
            'app_subnet_cidr', 'data_subnet_cidr',
            # Stage 07: prod's app writes to its own region's storage;
            # prod-dr's reads that account's secondary in East US.
            'app_storage_outbound',
            # Showcase S-4a: prod-dr's app reads public-showcase in
            # Canada Central's evidence account; prod's Storage.WestUS
            # rule already covers West US's.
            'app_evidence_outbound',
        },
        'monitoring': {
            'flow_log_storage_account_name',  # ...prodwus / ...prodcnc
        },
        # The review app (PR 07-9): prod-dr's is cold - created only while
        # dr_mode is drill or failover - with its own identity and subnet,
        # and settings for the read-only secondary, the drill or prod alias,
        # and DR_MODE.
        # sku_name: prod on F1 since wind-down W-5; prod-dr keeps B1 (it is
        # VNet-integrated, which F1 can't be) until W-8 destroys it.
        # always_on: prod turns it off before moving to F1 (PIR-2026-007).
        'web': {'count', 'user_assigned_identity_id', 'integration_subnet_id', 'app_settings', 'sku_name', 'always_on'},
        'database': {
            # prod-dr has no database until dr_mode restores prod's.
            'create_database', 'restore_from_recoverable_database_id',
            # prod's failback drill (rebuilds from the DR copy).
            'restore_test_database',
            # Same schedule, but prod-dr only keeps long-term backups in a
            # failover: a drill's copy must not leave 12 months behind.
            'long_term_retention',
        },
    },
    # Each side's own DR switches and the ID strings they use.
    'locals': {
        'prod': {'failback_drill', 'dr_database_id', 'dr_recoverable_database_id'},
        'prod-dr': {'dr_mode', 'restore_prod_database', 'create_drill_alias',
                    'prod_recoverable_database_id'},
    },
    'outputs': {
        'prod': {'failback_drill', 'failback_drill_database_name'},
        'prod-dr': {'dr_mode', 'drill_alias_fqdn'},
    },
    # Resources declared outside the modules.
    'resources': {
        # Prod's SQL private endpoint (stage 07, design decision D3):
        # prod-dr's database exists only in a drill or failover, and keeps
        # the service endpoint path.
        # (The endpoint, zone and link went with wind-down W-7; listed only as allowed.)
        'prod': {'azurerm_private_dns_zone.sql', 'azurerm_private_dns_zone_virtual_network_link.sql', 'azurerm_private_endpoint.sql',
                 # IR-2026-001: deletes a portal-added firewall rule on prod's server, once.
                 'azapi_resource_action.remove_query_editor_firewall_rule'},
        'prod-dr': {'azurerm_mssql_server_dns_alias.drill'},  # the drill's own address
    },
}


def strip_comments(text):
    """Remove #, // and /* */ comments, but not inside "strings"."""
    out, i, n = [], 0, len(text)
    in_str = False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if c == '\\' and i + 1 < n:
                out.append(text[i + 1])
                i += 1
            elif c == '"':
                in_str = False
        elif c == '"':
            in_str = True
            out.append(c)
        elif c == '#' or text.startswith('//', i):
            while i < n and text[i] != '\n':
                i += 1
            continue
        elif text.startswith('/*', i):
            end = text.find('*/', i + 2)
            i = n if end < 0 else end + 2
            continue
        else:
            out.append(c)
        i += 1
    return ''.join(out)


def matching_brace(text, open_at):
    """Index of the } closing the { at open_at (strings already safe)."""
    depth, i, in_str = 0, open_at, False
    while i < len(text):
        c = text[i]
        if in_str:
            if c == '\\':
                i += 1
            elif c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c in '{[(':
            depth += 1
        elif c in '}])':
            depth -= 1
            if depth == 0:
                return i
        i += 1
    raise ValueError('unbalanced braces')


BLOCK = re.compile(r'^(\w+)((?:\s+"[^"]*")*)\s*\{', re.M)


def blocks(text):
    """Top-level blocks: [(kind, labels, body)]."""
    found, pos = [], 0
    while True:
        m = BLOCK.search(text, pos)
        if not m:
            return found
        end = matching_brace(text, m.end() - 1)
        found.append((m.group(1), tuple(re.findall(r'"([^"]*)"', m.group(2))),
                      text[m.end():end]))
        pos = end + 1


def arguments(body):
    """name -> normalized expression, for a block body's top-level
    'name = expression' lines (an expression may span lines)."""
    args, i = {}, 0
    for m in re.finditer(r'^\s*(\w+)\s*=\s*', body, re.M):
        if m.start() < i:
            continue  # inside the previous argument's value
        j = m.end()
        depth, in_str = 0, False
        while j < len(body):
            c = body[j]
            if in_str:
                if c == '\\':
                    j += 1
                elif c == '"':
                    in_str = False
            elif c == '"':
                in_str = True
            elif c in '{[(':
                depth += 1
            elif c in '}])':
                depth -= 1
            elif c == '\n' and depth == 0:
                break
            j += 1
        args[m.group(1)] = ' '.join(body[m.end():j].split())
        i = j
    return args


def load(root):
    text = strip_comments(''.join(f.read_text(encoding='utf-8')
                                  for f in sorted(root.glob('*.tf'))
                                  if f.name != 'backend.tf'))  # state location differs by design
    parsed = {'settings': {}, 'modules': {}, 'locals': set(), 'variables': {},
              'outputs': set(), 'resources': set()}
    for kind, labels, body in blocks(text):
        if kind in ('terraform', 'provider'):
            parsed['settings'][' '.join((kind,) + labels)] = ' '.join(body.split())
        elif kind == 'module':
            parsed['modules'][labels[0]] = arguments(body)
        elif kind == 'locals':
            parsed['locals'] |= set(arguments(body))
        elif kind == 'variable':
            parsed['variables'][labels[0]] = ' '.join(body.split())
        elif kind == 'output':
            parsed['outputs'].add(labels[0])
        elif kind in ('resource', 'data'):
            parsed['resources'].add(('data.' if kind == 'data' else '') + '.'.join(labels))
    return parsed


def differences(prod, dr):
    """Return a list of messages (empty = the two are the same build,
    apart from ALLOWED)."""
    problems = []

    def one_sided(what, a, b, allowed_prod=frozenset(), allowed_dr=frozenset()):
        for name in sorted(a - b - allowed_prod):
            problems.append(f'{what} "{name}" is in prod but not in prod-dr')
        for name in sorted(b - a - allowed_dr):
            problems.append(f'{what} "{name}" is in prod-dr but not in prod')

    # Provider and Terraform settings: identical, block for block.
    one_sided('settings block', set(prod['settings']), set(dr['settings']))
    for name in sorted(set(prod['settings']) & set(dr['settings'])):
        if prod['settings'][name] != dr['settings'][name]:
            problems.append(f'the "{name}" block differs between prod and prod-dr')

    # Modules: the same calls; arguments identical unless allowed.
    one_sided('module', set(prod['modules']), set(dr['modules']),
              ALLOWED['modules']['prod'], ALLOWED['modules']['prod-dr'])
    for mod in sorted(set(prod['modules']) & set(dr['modules'])):
        p, d = prod['modules'][mod], dr['modules'][mod]
        allowed = ALLOWED['module_args'].get(mod, set())
        one_sided(f'module "{mod}" argument', set(p), set(d), allowed, allowed)
        for arg in sorted((set(p) & set(d)) - allowed):
            if p[arg] != d[arg]:
                problems.append(f'module "{mod}" argument "{arg}" differs: '
                                f'prod has {p[arg]!r}, prod-dr has {d[arg]!r}')

    # Variables: the same inputs, declared the same way.
    one_sided('variable', set(prod['variables']), set(dr['variables']))
    for v in sorted(set(prod['variables']) & set(dr['variables'])):
        if prod['variables'][v] != dr['variables'][v]:
            problems.append(f'variable "{v}" is declared differently in prod and prod-dr')

    one_sided('local', prod['locals'], dr['locals'],
              ALLOWED['locals']['prod'], ALLOWED['locals']['prod-dr'])
    one_sided('output', prod['outputs'], dr['outputs'],
              ALLOWED['outputs']['prod'], ALLOWED['outputs']['prod-dr'])
    one_sided('resource', prod['resources'], dr['resources'],
              ALLOWED['resources']['prod'], ALLOWED['resources']['prod-dr'])
    return problems


def main():
    problems = differences(load(PROD), load(DR))
    if problems:
        for msg in problems:
            print(msg)
        print('\nprod-dr must build everything prod does (roadmap R2: the DR region '
              'resumes with no missing workflows). Make the same change in both '
              'terraform/environments/prod and terraform/environments/prod-dr - or, '
              'if the difference is intended, add it to ALLOWED in '
              'scripts/check-dr-parity.py with a comment saying why.')
        return 1
    print('DR parity OK: prod-dr builds the same modules, settings, variables '
          'and outputs as prod (intended differences: ALLOWED).')
    return 0


if __name__ == '__main__':
    sys.exit(main())
