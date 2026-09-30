#!/usr/bin/env python3
"""Builds compliance/catalogs/*.json - the complete control list of each
framework, with the official crosswalk from each control to NIST SP 800-53
Rev. 5 (the hub this environment's control catalog is keyed by).

Run by hand (never in the pipeline) when NIST publishes a new version; the
output is committed and reviewed as an ordinary PR diff, so builds never
touch the network. Python 3 standard library only.

    python compliance/tools/import_framework_catalogs.py --sources <folder>

<folder> must hold the files listed in SOURCES (download them from the URLs
shown). Every file's SHA-256 is recorded in the catalog it feeds, so anyone
can prove the catalog came from the untampered original.
"""
import argparse, datetime, hashlib, json, os, re, sys, zipfile
import xml.etree.ElementTree as ET

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(REPO, 'compliance', 'catalogs')

SOURCES = {
    '800-53': dict(file='NIST_SP-800-53_rev5_catalog-min.json', publisher='NIST',
        title='SP 800-53 Rev. 5 controls, OSCAL (Open Security Controls Assessment Language) catalog',
        url='https://raw.githubusercontent.com/usnistgov/oscal-content/main/nist.gov/SP800-53/rev5/json/NIST_SP-800-53_rev5_catalog-min.json',
        license='US Government work, public domain'),
    '800-171': dict(file='NIST_SP800-171_rev3_catalog.json', publisher='NIST',
        title='SP 800-171 Rev. 3 requirements, OSCAL catalog (links each requirement to its 800-53 source controls)',
        url='https://raw.githubusercontent.com/usnistgov/oscal-content/main/nist.gov/SP800-171/rev3/json/NIST_SP800-171_rev3_catalog.json',
        license='US Government work, public domain'),
    'csf-oscal': dict(file='NIST_CSF_v2.0_catalog.json', publisher='NIST',
        title='Cybersecurity Framework 2.0, OSCAL catalog (used to cross-check the subcategory list)',
        url='https://raw.githubusercontent.com/usnistgov/oscal-content/main/nist.gov/CSF/v2.0/json/NIST_CSF_v2.0_catalog.json',
        license='US Government work, public domain'),
    'csf-refs': dict(file='csf2.xlsx', publisher='NIST',
        title='CSF 2.0 Reference Tool export with all informative references (includes SP 800-53 Rev. 5)',
        url='https://csrc.nist.gov/extensions/nudp/services/json/csf/download?olirids=all',
        license='US Government work, public domain'),
    'iso': dict(file='sp800-53r5-to-iso-27001-mapping-2022-OLIR-2023-10-12-UPDATED.xlsx', publisher='NIST',
        title='SP 800-53 Rev. 5 to ISO/IEC 27001:2022 crosswalk (NIST OLIR - Online Informative References - reference 155)',
        url='https://csrc.nist.gov/csrc/media/Projects/olir/documents/submissions/sp800-53r5-to-iso-27001-mapping-2022-OLIR-2023-10-12-UPDATED.xlsx',
        license='US Government work; ISO control titles are NOT copied (see ISO_NAMES)',
        note='NIST publishes this hash labelled "SHA3-256"; it is in fact the SHA-256 recorded here.'),
}

# ISO/IEC 27001:2022 control and clause names, in this project's own words.
# ISO's titles are copyrighted; auditors bring their own copy of the standard.
ISO_NAMES = {
    # Clauses 4-10: ISMS (information security management system) requirements
    '4.1': 'Organization and its context', '4.2': "Interested parties' requirements", '4.3': 'ISMS scope',
    '4.4': 'Establishing and running the ISMS', '5.1': 'Leadership commitment', '5.2': 'Security policy',
    '5.3': 'Roles, responsibilities and authorities', '6.1.1': 'Planning for risks and opportunities',
    '6.1.2': 'Risk assessment process', '6.1.3': 'Risk treatment process', '6.2': 'Security objectives and plans',
    '6.3': 'Planning ISMS changes', '7.1': 'Resources', '7.2': 'Competence', '7.3': 'Awareness', '7.4': 'Communication',
    '7.5.1': 'Documented information', '7.5.2': 'Creating and updating documents', '7.5.3': 'Controlling documents',
    '8.1': 'Operational planning and control', '8.2': 'Performing risk assessments', '8.3': 'Performing risk treatment',
    '9.1': 'Monitoring and measurement', '9.2.1': 'Internal audit', '9.2.2': 'Internal audit programme',
    '9.3.1': 'Management review', '9.3.2': 'Management review inputs', '9.3.3': 'Management review results',
    '10.1': 'Continual improvement', '10.2': 'Nonconformity and corrective action',
    # Annex A 5: organizational controls
    'A.5.1': 'Security policy set', 'A.5.2': 'Security roles and responsibilities', 'A.5.3': 'Separation of duties',
    'A.5.4': 'Management accountability for security', 'A.5.5': 'Contact with authorities',
    'A.5.6': 'Contact with security communities', 'A.5.7': 'Threat intelligence', 'A.5.8': 'Security in projects',
    'A.5.9': 'Asset inventory', 'A.5.10': 'Acceptable use', 'A.5.11': 'Return of assets',
    'A.5.12': 'Information classification', 'A.5.13': 'Information labelling', 'A.5.14': 'Information transfer rules',
    'A.5.15': 'Access control rules', 'A.5.16': 'Identity lifecycle', 'A.5.17': 'Authentication secrets management',
    'A.5.18': 'Access rights provisioning and review', 'A.5.19': 'Supplier security',
    'A.5.20': 'Security terms in supplier agreements', 'A.5.21': 'ICT (information and communication technology) supply chain security',
    'A.5.22': 'Supplier service oversight and change', 'A.5.23': 'Security of cloud services used',
    'A.5.24': 'Incident response preparation', 'A.5.25': 'Security event triage', 'A.5.26': 'Incident response',
    'A.5.27': 'Incident lessons learned', 'A.5.28': 'Evidence collection', 'A.5.29': 'Security during disruption',
    'A.5.30': 'ICT continuity readiness', 'A.5.31': 'Legal, regulatory and contractual requirements',
    'A.5.32': 'Intellectual property', 'A.5.33': 'Records protection', 'A.5.34': 'Privacy and personal data',
    'A.5.35': 'Independent security review', 'A.5.36': 'Policy compliance checks', 'A.5.37': 'Documented operating procedures',
    # Annex A 6: people controls
    'A.6.1': 'Personnel screening', 'A.6.2': 'Employment security terms', 'A.6.3': 'Security awareness and training',
    'A.6.4': 'Disciplinary process', 'A.6.5': 'Obligations after leaving or changing role', 'A.6.6': 'Confidentiality agreements',
    'A.6.7': 'Remote working', 'A.6.8': 'Security event reporting',
    # Annex A 7: physical controls
    'A.7.1': 'Physical perimeters', 'A.7.2': 'Physical entry control', 'A.7.3': 'Secure facilities',
    'A.7.4': 'Physical monitoring', 'A.7.5': 'Environmental threat protection', 'A.7.6': 'Working in secure areas',
    'A.7.7': 'Clear desk and screen', 'A.7.8': 'Equipment placement and protection', 'A.7.9': 'Assets off-premises',
    'A.7.10': 'Storage media handling', 'A.7.11': 'Supporting utilities', 'A.7.12': 'Cabling protection',
    'A.7.13': 'Equipment maintenance', 'A.7.14': 'Equipment disposal and reuse',
    # Annex A 8: technological controls
    'A.8.1': 'Endpoint devices', 'A.8.2': 'Privileged access', 'A.8.3': 'Information access restriction',
    'A.8.4': 'Source code access', 'A.8.5': 'Secure authentication', 'A.8.6': 'Capacity management',
    'A.8.7': 'Malware protection', 'A.8.8': 'Vulnerability management', 'A.8.9': 'Configuration management',
    'A.8.10': 'Information deletion', 'A.8.11': 'Data masking', 'A.8.12': 'Data leakage prevention',
    'A.8.13': 'Backup', 'A.8.14': 'Processing redundancy', 'A.8.15': 'Logging', 'A.8.16': 'Monitoring',
    'A.8.17': 'Clock synchronization', 'A.8.18': 'Privileged utility programs', 'A.8.19': 'Software installation on production',
    'A.8.20': 'Network security', 'A.8.21': 'Network service security', 'A.8.22': 'Network segmentation',
    'A.8.23': 'Web filtering', 'A.8.24': 'Cryptography', 'A.8.25': 'Secure development lifecycle',
    'A.8.26': 'Application security requirements', 'A.8.27': 'Secure architecture principles', 'A.8.28': 'Secure coding',
    'A.8.29': 'Security testing', 'A.8.30': 'Outsourced development', 'A.8.31': 'Environment separation',
    'A.8.32': 'Change management', 'A.8.33': 'Test data', 'A.8.34': 'Audit testing safeguards',
}
ISO_GROUPS = {'A.5': 'Annex A 5 - Organizational controls', 'A.6': 'Annex A 6 - People controls',
              'A.7': 'Annex A 7 - Physical controls', 'A.8': 'Annex A 8 - Technological controls'}
# The crosswalk sometimes cites a whole clause whose sub-clauses are listed separately above.
ISO_ALIASES = {'9.2': ['9.2.1', '9.2.2'], '9.3': ['9.3.1', '9.3.2', '9.3.3']}
CSF_FUNCTIONS = {'GV': 'Govern', 'ID': 'Identify', 'PR': 'Protect', 'DE': 'Detect', 'RS': 'Respond', 'RC': 'Recover'}


def fail(msg):
    sys.exit(f'ERROR: {msg}')


def norm53(s):
    """'AC-02(03)', 'ac-2.3' or 'AC-2(3)' -> 'AC-2(3)'."""
    m = re.fullmatch(r'\s*([A-Za-z]{2})-0*(\d+)(?:[.(]0*(\d+)\)?)?\s*', s)
    if not m:
        fail(f'not an 800-53 control id: {s!r}')
    return f'{m[1].upper()}-{m[2]}' + (f'({m[3]})' if m[3] else '')


def sort_key(s):
    return [int(x) if x.isdigit() else x for x in re.split(r'(\d+)', s)]


def xlsx_rows(path):
    """{sheet name: [ {column letter: text} ]} using only the standard library."""
    ns = {'m': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
    rid = '{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id'
    z = zipfile.ZipFile(path)
    shared = []
    if 'xl/sharedStrings.xml' in z.namelist():
        for si in ET.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si', ns):
            shared.append(''.join(t.text or '' for t in si.iter('{%s}t' % ns['m'])))
    rels = {r.get('Id'): r.get('Target') for r in ET.fromstring(z.read('xl/_rels/workbook.xml.rels'))}
    out = {}
    for sheet in ET.fromstring(z.read('xl/workbook.xml')).find('m:sheets', ns):
        target = rels[sheet.get(rid)].lstrip('/')
        target = target if target.startswith('xl/') else 'xl/' + target
        rows = []
        for row in ET.fromstring(z.read(target)).iter('{%s}row' % ns['m']):
            cells = {}
            for c in row.findall('m:c', ns):
                col = re.match(r'[A-Z]+', c.get('r'))[0]
                v, inline = c.find('m:v', ns), c.find('m:is', ns)
                if c.get('t') == 's' and v is not None:
                    cells[col] = shared[int(v.text)]
                elif v is not None:
                    cells[col] = v.text
                elif inline is not None:
                    cells[col] = ''.join(t.text or '' for t in inline.iter('{%s}t' % ns['m']))
            rows.append(cells)
        out[sheet.get('name')] = rows
    return out


def oscal_controls(catalog):
    """Every control (and nested enhancement) in an OSCAL catalog, with its group title."""
    def walk(node, group):
        for ctl in node.get('controls', []):
            yield ctl, group
            yield from walk(ctl, group)
        for g in node.get('groups', []):
            yield from walk(g, g.get('title', group))
    yield from walk(catalog, None)


def withdrawn(ctl):
    return any(p.get('name') == 'status' and p.get('value') == 'withdrawn' for p in ctl.get('props', []))


def write(framework, name, sources, controls, notes):
    doc = {
        'framework': framework, 'name': name,
        'generatedBy': 'compliance/tools/import_framework_catalogs.py (do not edit by hand)',
        'sources': sources, 'notes': notes, 'count': len(controls), 'controls': controls,
    }
    path = os.path.join(OUT, f'{framework}.json')
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(doc, f, indent=1, ensure_ascii=False)
        f.write('\n')
    print(f'{framework:13} {len(controls):5} controls -> {os.path.relpath(path, REPO)}')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--sources', required=True, help='folder holding the downloaded source files')
    ap.add_argument('--retrieved', default=datetime.date.today().isoformat(), help='download date (YYYY-MM-DD)')
    a = ap.parse_args()

    src = {}
    for key, s in SOURCES.items():
        p = os.path.join(a.sources, s['file'])
        if not os.path.exists(p):
            fail(f'missing {s["file"]} - download it from {s["url"]}')
        blob = open(p, 'rb').read()
        meta = {k: v for k, v in s.items() if k != 'file'}
        meta.update(file=s['file'], sha256=hashlib.sha256(blob).hexdigest().upper(), bytes=len(blob), retrieved=a.retrieved)
        src[key] = (p, meta)
    os.makedirs(OUT, exist_ok=True)

    # ---- NIST SP 800-53 Rev. 5 (the hub) -------------------------------------
    cat = json.load(open(src['800-53'][0], encoding='utf-8'))['catalog']
    hub, hub_ids = [], set()
    for ctl, family in oscal_controls(cat):
        if withdrawn(ctl):
            continue
        cid = norm53(ctl['id'])
        hub.append({'id': cid, 'title': ctl['title'], 'group': family, 'hub': [cid]})
        hub_ids.add(cid)
    hub.sort(key=lambda c: sort_key(c['id']))
    write('NIST-800-53', f"NIST SP 800-53 Rev. 5 ({cat['metadata'].get('version')})", [src['800-53'][1]], hub,
          'Active controls and control enhancements (withdrawn ones excluded). Each maps to itself.')

    def hub_list(ids, where):
        out = sorted({norm53(i) for i in ids}, key=sort_key)
        unknown = [i for i in out if i not in hub_ids]
        if unknown:
            print(f'  note: {where} cites {unknown} - not active in 800-53 {cat["metadata"].get("version")}; dropped')
        return [i for i in out if i in hub_ids]

    # ---- NIST SP 800-171 Rev. 3 ----------------------------------------------
    c171 = json.load(open(src['800-171'][0], encoding='utf-8'))['catalog']
    back = {r['uuid']: r.get('title', '') for r in c171.get('back-matter', {}).get('resources', [])}
    reqs = []
    for ctl, family in oscal_controls(c171):
        if ctl.get('class') != 'requirement' or withdrawn(ctl):
            continue
        rid = ctl['id'].replace('SP_800_171_', '')
        refs = [back.get(l['href'].lstrip('#'), '') for l in ctl.get('links', []) if l.get('rel') == 'reference']
        refs = [r for r in refs if re.fullmatch(r'[A-Z]{2}-\d+(\(\d+\))?', r)]
        reqs.append({'id': rid, 'title': ctl['title'], 'group': family, 'hub': hub_list(refs, rid)})
    reqs.sort(key=lambda c: sort_key(c['id']))
    if len(reqs) != 97:
        fail(f'expected 97 active 800-171 Rev. 3 requirements, found {len(reqs)}')
    write('NIST-800-171', 'NIST SP 800-171 Rev. 3', [src['800-171'][1]], reqs,
          "Hub = the requirement's 800-53 source controls, as listed by NIST in the catalog itself.")

    # ---- NIST CSF 2.0 --------------------------------------------------------
    oscal_ids = {c['id'] for c, _ in oscal_controls(json.load(open(src['csf-oscal'][0], encoding='utf-8'))['catalog'])
                 if re.fullmatch(r'[A-Z]{2}\.[A-Z]{2}-\d{2}', c['id']) and not withdrawn(c)}
    sheet = xlsx_rows(src['csf-refs'][0])['CSF 2.0']
    subs, category = [], None
    for r in sheet:
        b, c, refs = r.get('B') or '', r.get('C') or '', r.get('E') or ''
        m = re.match(r'(.+?) \(([A-Z]{2}\.[A-Z]{2})\)', b)
        if m:
            category = f'{m[2]} {m[1]}'
        m = re.match(r'([A-Z]{2}\.[A-Z]{2}-\d{2}): (.+)', c, re.S)
        if not m or m[2].startswith('[Withdrawn'):  # the export still lists CSF 1.1 subcategories, marked withdrawn
            continue
        ids = re.findall(r'SP 800-53 Rev 5[.\d]*: ([A-Z]{2}-\d+(?:\(\d+\))?)', refs)
        fn = m[1][:2]
        subs.append({'id': m[1], 'title': ' '.join(m[2].split()), 'group': f'{CSF_FUNCTIONS[fn]} ({fn}) / {category}',
                     'hub': hub_list(ids, m[1])})
    if {s['id'] for s in subs} != oscal_ids:
        fail(f'CSF export and OSCAL catalog disagree: {sorted({s["id"] for s in subs} ^ oscal_ids)}')
    write('NIST-CSF', 'NIST Cybersecurity Framework 2.0', [src['csf-refs'][1], src['csf-oscal'][1]], subs,
          "Hub = the subcategory's SP 800-53 Rev. 5 informative references from NIST's CSF 2.0 Reference Tool. "
          'The subcategory list is cross-checked against the OSCAL catalog.')

    # ---- ISO/IEC 27001:2022 --------------------------------------------------
    iso_hub = {k: set() for k in ISO_NAMES}
    for name, rows in xlsx_rows(src['iso'][0]).items():
        if name == 'Definitions':
            continue
        for r in rows[1:]:
            ctl, ref = (r.get('A') or '').strip(), (r.get('D') or '').strip()
            if not ctl or not ref:
                continue
            # Excel stored some clause numbers as floats: '4.0999999999999996' is clause 4.1
            if re.fullmatch(r'\d+\.\d{6,}', ref):
                ref = str(round(float(ref), 1))
            for one in re.split(r'[,;\s]+', ref):
                for el in ISO_ALIASES.get(one, [one]):
                    if el not in iso_hub:
                        fail(f'crosswalk row {ctl} -> {el!r}: unknown ISO/IEC 27001:2022 element (add it to ISO_NAMES?)')
                    iso_hub[el].add(ctl)
    iso = []
    for k, title in ISO_NAMES.items():
        group = ISO_GROUPS.get(k.rsplit('.', 1)[0], f'Clause {k.split(".")[0]} - ISMS requirements')
        iso.append({'id': k, 'title': title, 'group': group, 'hub': hub_list(iso_hub[k], k)})
    if sum(1 for c in iso if c['id'].startswith('A.')) != 93:
        fail('expected 93 Annex A controls')
    write('ISO27001', 'ISO/IEC 27001:2022', [src['iso'][1]], iso,
          "Titles are this project's own short names, not ISO's text. Hub = NIST's 800-53 Rev. 5 to ISO/IEC 27001:2022 crosswalk, "
          'which NIST notes is not a claim of equivalence.')


if __name__ == '__main__':
    main()
