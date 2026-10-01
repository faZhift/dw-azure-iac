#!/usr/bin/env python3
"""Builds compliance/catalogs/*.json - the control list of each framework,
with a crosswalk from each control to NIST SP 800-53 Rev. 5 (the hub this
environment's control catalog is keyed by). Each catalog says where its list
and its crosswalk came from: the publisher's own (best), NIST's, Microsoft's,
two hops through another framework (weaker, and labelled `via`), or the
author's judgement (labelled).

Run by hand (never in the pipeline) when NIST publishes a new version; the
output is committed and reviewed as an ordinary PR diff, so builds never
touch the network. Python 3 standard library only.

    python compliance/tools/import_framework_catalogs.py [--sources <folder>]

The sources live in compliance/sources/ (committed; the default folder). To
refresh, replace a file there with the publisher's new version and re-run.
The folder must hold the files listed in SOURCES (download them from the URLs
shown). Python 3 standard library, plus PyMuPDF (`pip install pymupdf`) for
the PDF sources (PCI DSS, ITU-T X.1631, the CIS benchmarks). Every file's SHA-256 is recorded in the catalog it feeds, so anyone
can prove the catalog came from the untampered original.
"""
import argparse, datetime, hashlib, json, os, re, sys, zipfile
import xml.etree.ElementTree as ET

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(REPO, 'compliance', 'catalogs')

CIS_BENCHMARK_LICENSE = ('CC BY-NC-SA 4.0 (CIS terms for free PDF use): recommendation titles are reproduced with attribution to the '
                         'Center for Internet Security, for non-commercial use. The PDF is kept in compliance/sources/ for internal use '
                         'only while the repository is private (CIS: never host a benchmark on a third-party site)')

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
    'hipaa-list': dict(file='sp800-66r2.json', publisher='NIST',
        title='SP 800-66 Rev. 2 (HIPAA Security Rule resource guide), Cybersecurity and Privacy Reference Tool export - the list of standards and implementation specifications',
        url='https://csrc.nist.gov/extensions/nudp/services/json/nudp/framework/version/sp800_66_2_0_0/export/json?element=all',
        license='US Government work, public domain'),
    'hipaa-map': dict(file='SP800-53_SecurityRule_Crosswalk_2024.xlsx', publisher='NIST',
        title='HIPAA Security Rule to SP 800-53 Rev. 5.1.1 crosswalk (NIST OLIR - Online Informative References - reference 110)',
        url='https://csrc.nist.gov/csrc/media/Projects/olir/documents/submissions/SP800-53_SecurityRule_Crosswalk_2024.xlsx',
        license='US Government work, public domain',
        note='NIST publishes this hash labelled "SHA3-256"; it is in fact the SHA-256 recorded here.'),
    'pci-std': dict(file='PCI-DSS-v4_0_1.pdf', publisher='PCI Security Standards Council',
        title='PCI DSS v4.0.1 (June 2024) - the standard itself; only requirement numbers are taken',
        url='https://www.pcisecuritystandards.org/document_library/',
        license='PCI SSC licence agreement accepted by the owner; the PDF is kept in compliance/sources/ for internal use only while the '
                'repository is private (see sources/README.md), and no requirement text is copied into the catalog'),
    'soc2-map': dict(file='tsc_to_nist_800-53.xlsx', publisher='AICPA',
        title='Mapping: 2017 Trust Services Criteria (revised points of focus 2022) to NIST 800-53 Rev. 5',
        url='https://www.aicpa-cima.com/resources/download/mapping-2017-trust-services-criteria-to-nist-800-53',
        license='AICPA; download needs a free AICPA account (the owner downloads it). Only criterion-to-control pairs are used; '
                'the file is kept in compliance/sources/ for internal use only while the repository is private (see sources/README.md)',
        note='The workbook carries two inert external-link references to AICPA working copies; it is read as data only.'),
    'cis-f6': dict(file='CIS_Microsoft_Azure_Foundations_Benchmark_v6.0.0.pdf', publisher='Center for Internet Security',
        title='CIS Microsoft Azure Foundations Benchmark v6.0.0 (downloaded by the owner)',
        url='https://www.cisecurity.org/benchmark/azure', license=CIS_BENCHMARK_LICENSE),
    'cis-db2': dict(file='CIS_Microsoft_Azure_Database_Services_Benchmark_v2.0.0.pdf', publisher='Center for Internet Security',
        title='CIS Microsoft Azure Database Services Benchmark v2.0.0 (downloaded by the owner; section 9 Azure SQL Database used)',
        url='https://www.cisecurity.org/benchmark/azure', license=CIS_BENCHMARK_LICENSE),
    'cis-st2': dict(file='CIS_Microsoft_Azure_Storage_Services_Benchmark_v2.0.0.pdf', publisher='Center for Internet Security',
        title='CIS Microsoft Azure Storage Services Benchmark v2.0.0 (downloaded by the owner; sections 10 Blob Storage and 16 Storage Accounts used)',
        url='https://www.cisecurity.org/benchmark/azure', license=CIS_BENCHMARK_LICENSE),
    'cis-map': dict(file='CIS_Controls_v8.1_Mapping_to_NIST_SP_800_53_Rev5___All_Baselines.xlsx', publisher='Center for Internet Security',
        title='CIS Controls v8.1 Mapping to NIST SP 800-53 Rev. 5, all baselines (downloaded by the owner)',
        url='https://www.cisecurity.org/insights/white-papers/cis-controls-v8-1-mapping-to-nist-sp-800-53-rev-5',
        license='CC BY-NC-ND 4.0. Only safeguard-to-control pairs are used; no CIS Controls text is reproduced. The file is kept in '
                'compliance/sources/ for internal use only while the repository is private'),
    'az-53': dict(file='azure-initiative-nist-800-53-r5.json', publisher='Microsoft',
        title='Azure Policy built-in initiative NIST SP 800-53 Rev. 5 (policy-to-control groups; read-only export)',
        url='https://learn.microsoft.com/azure/governance/policy/samples/nist-sp-800-53-r5', license='Microsoft built-in policy metadata'),
    'az-27017': dict(file='azure-initiative-iso27017-2015.json', publisher='Microsoft',
        title='Azure Policy built-in initiative ISO/IEC 27017 2015 (read-only export)',
        url='https://learn.microsoft.com/azure/governance/policy/samples/', license='Microsoft built-in policy metadata'),
    'az-27001-2013': dict(file='azure-initiative-iso27001-2013.json', publisher='Microsoft',
        title='Azure Policy built-in initiative ISO 27001:2013 (read-only export; its Annex A numbering is ISO/IEC 27002:2013\'s)',
        url='https://learn.microsoft.com/azure/governance/policy/samples/iso-27001', license='Microsoft built-in policy metadata'),
    'x1631': dict(file='T-REC-X.1631-201507.pdf', publisher='ITU-T',
        title='Recommendation ITU-T X.1631 (07/2015), identical to ISO/IEC 27017:2015 (downloaded by the owner; status now superseded)',
        url='https://www.itu.int/rec/T-REC-X.1631-201507-I', license='ITU copyright; only control numbers are used'),
    'pf-27701': dict(file='NIST-Privacy-Framework-Version1-Crosswalk-ISO-IEC-27701_Microsoft.xlsx', publisher='Microsoft (hosted by NIST)',
        title='NIST Privacy Framework 1.0 to ISO/IEC 27701:2019 crosswalk by Microsoft (NIST Privacy Framework resource repository)',
        url='https://github.com/usnistgov/PrivacyFrmwkResources/raw/master/resources/ISO%2027701%20Crosswalk%20Microsoft/NIST-Privacy-Framework-Version1-Crosswalk-ISO-IEC%2027701_Microsoft.xlsx',
        license='Published in NIST\'s resource repository; ISO text not reused'),
    'pf-53': dict(file='csf-pf-to-sp800-53r5-mappings.xlsx', publisher='NIST',
        title='CSF 1.1 and Privacy Framework 1.0 to SP 800-53 Rev. 5 mappings',
        url='https://csrc.nist.gov/files/pubs/sp/800/53/r5/upd1/final/docs/csf-pf-to-sp800-53r5-mappings.xlsx', license='US Government work, public domain'),
}
MCSB_DOMAINS = {
    'network-security': 'Network security (NS)', 'identity-management': 'Identity management (IM)',
    'privileged-access': 'Privileged access (PA)', 'data-protection': 'Data protection (DP)',
    'asset-management': 'Asset management (AM)', 'logging-threat-detection': 'Logging and threat detection (LT)',
    'incident-response': 'Incident response (IR)', 'posture-vulnerability-management': 'Posture and vulnerability management (PV)',
    'endpoint-security': 'Endpoint security (ES)', 'backup-recovery': 'Backup and recovery (BR)',
    'devops-security': 'DevOps security (DS)', 'artificial-intelligence-security': 'Artificial intelligence security (AI)',
}
RETRIEVED = {  # when each source file was downloaded; a refresh updates only the files it replaces
    **{k: '2026-09-29' for k in ('800-53', '800-171', 'csf-oscal', 'csf-refs', 'iso', 'hipaa-list', 'hipaa-map', 'soc2-map', 'pci-std')},
    **{k: '2026-09-30' for k in ('az-53', 'az-27017', 'az-27001-2013', 'x1631', 'pf-27701', 'pf-53',
                                 'cis-f6', 'cis-db2', 'cis-st2', 'cis-map')},
}
# Edition currency: is each catalog built on the newest edition its publisher
# has released? Reviewed by hand (a person reads the publisher's page; this
# script never goes online) and re-dated in `checked` on every review. A
# superseded edition must name the gap that tracks the upgrade; the
# completeness check enforces both rules. `measured` says what Azure Policy
# can evaluate automatically, which often lags the publisher.
EDITIONS = {
    'NIST-800-53': dict(catalogued='SP 800-53 Rev. 5, Release 5.2.0', latest='Release 5.2.0 (2025-08-27)', checked='2026-09-30', current=True,
        evidence='https://csrc.nist.gov/News/2025/nist-releases-revision-to-sp-800-53-controls'),
    'NIST-800-171': dict(catalogued='SP 800-171 Rev. 3', latest='Rev. 3 (2024-05-14)', checked='2026-09-30', current=True,
        evidence='https://csrc.nist.gov/pubs/sp/800/171/r3/final'),
    'NIST-CSF': dict(catalogued='CSF 2.0', latest='CSF 2.0 (2024-02-26)', checked='2026-09-30', current=True,
        evidence='https://www.nist.gov/cyberframework'),
    'ISO27001': dict(catalogued='ISO/IEC 27001:2022', latest='ISO/IEC 27001:2022 + Amendment 1:2024 (climate-change wording in clauses 4.1 and 4.2; no control changes)',
        checked='2026-09-30', current=True, evidence='https://www.iso.org/standard/27001'),
    'MCSB': dict(catalogued='Microsoft cloud security benchmark v2 (public preview)', latest='v2, still in public preview (v1 is the last generally available version)',
        checked='2026-09-30', current=True, evidence='https://learn.microsoft.com/en-us/security/benchmark/azure/overview'),
    'SOC2': dict(catalogued='2017 Trust Services Criteria, revised points of focus (2022)', latest='Same (a 2026 attestation-standards exposure draft is not final and does not change the criteria)',
        checked='2026-09-30', current=True, evidence='https://www.aicpa-cima.com/resources/download/mapping-2017-trust-services-criteria-to-nist-800-53'),
    'PCI-DSS': dict(catalogued='PCI DSS v4.0.1', latest='v4.0.1 (2024-06-11); the next version is at the request-for-comments stage', checked='2026-09-30', current=True,
        evidence='https://www.pcisecuritystandards.org/document_library/'),
    'HIPAA': dict(catalogued='Security Rule and Breach Notification Rule as in force (45 CFR 164 Subparts C and D)',
        latest='Same. A proposed Security Rule overhaul (published 2025-01-06) is not final; the federal regulatory agenda targets July 2027',
        checked='2026-09-30', current=True,
        evidence='https://www.federalregister.gov/documents/2025/01/06/2024-30983/hipaa-security-rule-to-strengthen-the-cybersecurity-of-electronic-protected-health-information'),
    'FERPA': dict(catalogued='34 CFR Part 99 as in force', latest='Same (last amended 2017-03-21, per eCFR)', checked='2026-09-30', current=True,
        evidence='https://www.ecfr.gov/current/title-34/subtitle-A/part-99'),
    'CIS-AZURE': dict(catalogued='CIS Microsoft Azure Foundations Benchmark v6.0.0, plus the sections for services in use of the Database Services '
                                 'and Storage Services benchmarks v2.0.0',
        latest='Foundations v6.0.0 (2026-04-19); Database Services and Storage Services v2.0.0', checked='2026-09-30', current=True,
        evidence='https://www.cisecurity.org/benchmark/azure',
        measured='Azure Policy can measure only Foundations v2.0.0 (assigned). Its newest CIS initiative is v3.0.0, and Microsoft publishes only '
                 'part of it (72 metadata entries); none exists for v6.0.0 or the service benchmarks'),
    'ISO27017': dict(catalogued='ISO/IEC 27017:2015 (ITU-T X.1631 07/2015)', latest='ISO/IEC 27017:2026, edition 2 (2026-07-27), also published as ITU-T X.1631 (12/2025); both are sold only',
        checked='2026-09-30', current=False, gap='GAP-PL-ISO27017-2026', evidence='https://webstore.iec.ch/en/publication/115400',
        measured='Azure Policy measures ISO/IEC 27017 2015 (no newer initiative)'),
    'ISO27701': dict(catalogued='ISO/IEC 27701:2019', latest='ISO/IEC 27701:2025, edition 2 (2025-10-14): a standalone management system with a restructured Annex A',
        checked='2026-09-30', current=False, gap='GAP-PT-ISO27701-2025', evidence='https://webstore.iec.ch/en/publication/110123',
        measured='No Azure Policy initiative. The crosswalk passes through NIST Privacy Framework 1.0 (1.1 is still a draft)'),
}

for _d in MCSB_DOMAINS:
    SOURCES[f'mcsb:{_d}'] = dict(file=f'mcsb2/mcsb-v2-{_d}.md', publisher='Microsoft',
        title=f'Microsoft cloud security benchmark v2 - {MCSB_DOMAINS[_d]} (Microsoft Learn, Markdown)',
        url=f'https://learn.microsoft.com/en-us/security/benchmark/azure/mcsb-v2-{_d}', retrieved='2026-09-29',
        license='Microsoft Learn documentation; control IDs, titles and mappings only')

# SOC 2 (AICPA 2017 Trust Services Criteria) in this project's own words - the
# criteria text is AICPA's. The IDs match Azure's SOC 2 Type 2 initiative.
SOC2_NAMES = {
    'CC1.1': 'Integrity and ethical values', 'CC1.2': 'Independent board oversight', 'CC1.3': 'Structures, reporting lines and authority',
    'CC1.4': 'Commitment to competence', 'CC1.5': 'Accountability for internal control',
    'CC2.1': 'Quality information for internal control', 'CC2.2': 'Internal communication', 'CC2.3': 'External communication',
    'CC3.1': 'Clear objectives', 'CC3.2': 'Risk identification and analysis', 'CC3.3': 'Fraud risk', 'CC3.4': 'Assessing significant change',
    'CC4.1': 'Ongoing and separate evaluations', 'CC4.2': 'Communicating deficiencies',
    'CC5.1': 'Selecting control activities', 'CC5.2': 'Technology general controls', 'CC5.3': 'Policies and procedures in practice',
    'CC6.1': 'Logical access security', 'CC6.2': 'User registration and authorization', 'CC6.3': 'Role-based access and least privilege',
    'CC6.4': 'Physical access restriction', 'CC6.5': 'Asset disposal and data removal', 'CC6.6': 'Protection against external threats',
    'CC6.7': 'Restricting data transmission and movement', 'CC6.8': 'Preventing malicious software',
    'CC7.1': 'Detecting configuration changes and vulnerabilities', 'CC7.2': 'Monitoring for anomalies', 'CC7.3': 'Evaluating security events',
    'CC7.4': 'Incident response', 'CC7.5': 'Incident recovery', 'CC8.1': 'Change management',
    'CC9.1': 'Business disruption risk mitigation', 'CC9.2': 'Vendor and business partner risk',
    'A1.1': 'Capacity management', 'A1.2': 'Environmental protection, backup and recovery infrastructure', 'A1.3': 'Recovery plan testing',
    'C1.1': 'Identifying and keeping confidential information', 'C1.2': 'Disposing of confidential information',
    'PI1.1': 'Processing definitions and quality information', 'PI1.2': 'Complete and accurate inputs', 'PI1.3': 'Complete and accurate processing',
    'PI1.4': 'Complete and accurate outputs', 'PI1.5': 'Complete and accurate stored data',
    'P1.1': 'Privacy notice', 'P2.1': 'Choice and consent', 'P3.1': 'Collection limited to stated purposes', 'P3.2': 'Explicit consent for collection',
    'P4.1': 'Use limited to stated purposes', 'P4.2': 'Retention', 'P4.3': 'Secure disposal', 'P5.1': 'Data subject access',
    'P5.2': 'Correction requests', 'P6.1': 'Disclosure with consent', 'P6.2': 'Record of authorized disclosures',
    'P6.3': 'Record of unauthorized disclosures', 'P6.4': 'Third-party privacy commitments', 'P6.5': 'Third-party breach notification',
    'P6.6': 'Breach notification to data subjects', 'P6.7': 'Accounting of disclosures to data subjects', 'P7.1': 'Data quality',
    'P8.1': 'Privacy inquiries, complaints and disputes',
}
SOC2_GROUPS = {'CC': 'Common criteria (security)', 'A': 'Availability', 'C': 'Confidentiality', 'PI': 'Processing integrity', 'P': 'Privacy'}

# PCI DSS v4.0.1 principal requirements, in this project's own words.
PCI_PRINCIPAL = {
    '1': 'Network security controls', '2': 'Secure configurations', '3': 'Protecting stored account data',
    '4': 'Encrypting cardholder data over open networks', '5': 'Protection from malicious software',
    '6': 'Secure systems and software', '7': 'Access limited by business need to know', '8': 'Identifying users and authenticating access',
    '9': 'Physical access to cardholder data', '10': 'Logging and monitoring access', '11': 'Testing security regularly',
    '12': 'Security policies and programs', 'A1': 'Appendix A1 - multi-tenant service providers',
    'A2': 'Appendix A2 - early TLS for card-present POS POI terminals', 'A3': 'Appendix A3 - designated entities supplemental validation',
}

# Requirements with no published crosswalk: the author's mapping to 800-53,
# labelled as such everywhere it appears. Titles are the author's summaries
# of public-domain US regulations.
HIPAA_BREACH = [  # 45 CFR Part 164 Subpart D (Breach Notification Rule)
    ('164.404', 'Notice to individuals of a breach of unsecured PHI', ['IR-6', 'IR-8']),
    ('164.406', 'Notice to the media (breaches of more than 500 residents of a state)', ['IR-6']),
    ('164.408', 'Notice to the HHS Secretary', ['IR-6']),
    ('164.410', 'Notification by a business associate', ['IR-6', 'SA-9']),
    ('164.412', 'Delay requested by law enforcement', ['IR-6']),
    ('164.414', 'Burden of proof: documenting that notices were made', ['IR-5', 'IR-6']),
]
FERPA_REQS = [  # 34 CFR Part 99 - the provisions an information system must support
    ('99.7', 'Annual notification of rights', ['PT-5'], 'Notice'),
    ('99.10', 'Right to inspect and review education records (within 45 days)', [], 'Rights of inspection and amendment'),
    ('99.20', 'Right to request amendment of records', ['SI-18'], 'Rights of inspection and amendment'),
    ('99.30', 'Prior written consent before disclosure', ['PT-4'], 'Disclosure'),
    ('99.31', 'Disclosure without consent only under listed exceptions; reasonable methods limit school officials to records they have a legitimate interest in', ['AC-3', 'AC-6', 'AC-21'], 'Disclosure'),
    ('99.32', 'Record of each request for and disclosure of records', ['PM-21'], 'Disclosure'),
    ('99.33', 'Limits on redisclosure by recipients', ['AC-21'], 'Disclosure'),
    ('99.35', 'Disclosures for audit or evaluation: written agreements and protections', ['CA-3', 'SA-9'], 'Disclosure'),
    ('99.37', 'Directory information: notice and opt-out', ['PT-4', 'PT-5'], 'Disclosure'),
]

# ISO/IEC 27017:2015 (= ITU-T X.1631) controls in this project's own words: the
# ISO/IEC 27002:2013 controls it extends, plus its 7 cloud-specific CLD controls.
ISO27017_NAMES = {
    '5.1.1': 'Security policy set', '5.1.2': 'Policy review',
    '6.1.1': 'Security roles and responsibilities', '6.1.2': 'Separation of duties', '6.1.3': 'Contact with authorities',
    '6.1.4': 'Contact with security communities', '6.1.5': 'Security in projects', '6.2.1': 'Mobile devices', '6.2.2': 'Remote working',
    '7.1.1': 'Personnel screening', '7.1.2': 'Employment security terms', '7.2.1': 'Management accountability for security',
    '7.2.2': 'Security awareness and training', '7.2.3': 'Disciplinary process', '7.3.1': 'Obligations after leaving or changing role',
    '8.1.1': 'Asset inventory', '8.1.2': 'Asset owners', '8.1.3': 'Acceptable use', '8.1.4': 'Return of assets',
    '8.2.1': 'Information classification', '8.2.2': 'Information labelling', '8.2.3': 'Asset handling',
    '8.3.1': 'Removable media', '8.3.2': 'Media disposal', '8.3.3': 'Media in transit',
    '9.1.1': 'Access control rules', '9.1.2': 'Network and network service access', '9.2.1': 'User registration and removal',
    '9.2.2': 'Access provisioning', '9.2.3': 'Privileged access', '9.2.4': 'Issuing authentication secrets', '9.2.5': 'Access rights review',
    '9.2.6': 'Removing or adjusting access', '9.3.1': 'Users keeping authentication secrets', '9.4.1': 'Information access restriction',
    '9.4.2': 'Secure sign-in', '9.4.3': 'Password management', '9.4.4': 'Privileged utility programs', '9.4.5': 'Source code access',
    '10.1.1': 'Cryptography policy', '10.1.2': 'Key management',
    '11.1.1': 'Physical perimeters', '11.1.2': 'Physical entry control', '11.1.3': 'Secure offices and facilities',
    '11.1.4': 'Environmental threat protection', '11.1.5': 'Working in secure areas', '11.1.6': 'Delivery and loading areas',
    '11.2.1': 'Equipment placement and protection', '11.2.2': 'Supporting utilities', '11.2.3': 'Cabling protection',
    '11.2.4': 'Equipment maintenance', '11.2.5': 'Taking assets off-site', '11.2.6': 'Equipment off-premises',
    '11.2.7': 'Equipment disposal and reuse', '11.2.8': 'Unattended equipment', '11.2.9': 'Clear desk and screen',
    '12.1.1': 'Documented operating procedures', '12.1.2': 'Change management', '12.1.3': 'Capacity management',
    '12.1.4': 'Environment separation', '12.2.1': 'Malware protection', '12.3.1': 'Backup', '12.4.1': 'Event logging',
    '12.4.2': 'Log protection', '12.4.3': 'Administrator and operator logs', '12.4.4': 'Clock synchronization',
    '12.5.1': 'Software installation on production', '12.6.1': 'Vulnerability management', '12.6.2': 'Limits on software installation',
    '12.7.1': 'Audit testing safeguards', '13.1.1': 'Network controls', '13.1.2': 'Network service security',
    '13.1.3': 'Network segmentation', '13.2.1': 'Information transfer rules', '13.2.2': 'Information transfer agreements',
    '13.2.3': 'Electronic messaging', '13.2.4': 'Confidentiality agreements',
    '14.1.1': 'Security requirements', '14.1.2': 'Application services on public networks', '14.1.3': 'Application transaction protection',
    '14.2.1': 'Secure development policy', '14.2.2': 'Change control in development', '14.2.3': 'Review after platform changes',
    '14.2.4': 'Limits on changing vendor packages', '14.2.5': 'Secure engineering principles', '14.2.6': 'Secure development environment',
    '14.2.7': 'Outsourced development', '14.2.8': 'Security testing', '14.2.9': 'Acceptance testing', '14.3.1': 'Test data',
    '15.1.1': 'Supplier security policy', '15.1.2': 'Security terms in supplier agreements', '15.1.3': 'ICT supply chain security',
    '15.2.1': 'Supplier service oversight', '15.2.2': 'Supplier service changes',
    '16.1.1': 'Incident management responsibilities', '16.1.2': 'Security event reporting', '16.1.3': 'Security weakness reporting',
    '16.1.4': 'Security event triage', '16.1.5': 'Incident response', '16.1.6': 'Incident lessons learned', '16.1.7': 'Evidence collection',
    '17.1.1': 'Continuity planning', '17.1.2': 'Continuity implementation', '17.1.3': 'Continuity verification',
    '17.2.1': 'Processing redundancy', '18.1.1': 'Legal and contractual requirements', '18.1.2': 'Intellectual property',
    '18.1.3': 'Records protection', '18.1.4': 'Privacy and personal data', '18.1.5': 'Cryptography regulations',
    '18.2.1': 'Independent security review', '18.2.2': 'Policy compliance checks', '18.2.3': 'Technical compliance review',
    'CLD.6.3.1': 'Shared customer/provider security roles', 'CLD.8.1.5': 'Removing customer assets at contract end',
    'CLD.9.5.1': 'Segregation in virtual environments', 'CLD.9.5.2': 'Virtual machine hardening',
    'CLD.12.1.5': 'Administrator operational security', 'CLD.12.4.5': 'Monitoring of cloud services',
    'CLD.13.1.4': 'Aligning virtual and physical network security',
}
# The CLD controls Azure's initiative does not cover: the author's mapping to 800-53.
ISO27017_CLD_AUTHOR = {
    'CLD.6.3.1': ['SA-9', 'PM-30'], 'CLD.8.1.5': ['SA-9', 'MP-6'], 'CLD.9.5.1': ['SC-2', 'SC-7', 'SC-39'],
    'CLD.9.5.2': ['CM-6', 'CM-7'], 'CLD.12.1.5': ['AC-6', 'CM-3'], 'CLD.12.4.5': ['AU-6', 'SI-4'], 'CLD.13.1.4': ['SC-7'],
}

# ISO/IEC 27701:2019 Annex A (PII controllers) and Annex B (PII processors) in this project's own words.
ISO27701_NAMES = {
    'A.7.2.1': 'Identify and document processing purposes', 'A.7.2.2': 'Identify the lawful basis', 'A.7.2.3': 'Decide when and how consent is obtained',
    'A.7.2.4': 'Obtain and record consent', 'A.7.2.5': 'Privacy impact assessment', 'A.7.2.6': 'Contracts with PII processors',
    'A.7.2.7': 'Joint controller arrangements', 'A.7.2.8': 'Records of PII processing',
    'A.7.3.1': "Obligations to PII principals", 'A.7.3.2': 'Information owed to PII principals', 'A.7.3.3': 'Providing that information',
    'A.7.3.4': 'Changing or withdrawing consent', 'A.7.3.5': 'Objecting to processing', 'A.7.3.6': 'Access, correction and erasure',
    'A.7.3.7': 'Telling third parties about changes', 'A.7.3.8': 'Copy of PII processed', 'A.7.3.9': 'Handling requests',
    'A.7.3.10': 'Automated decision making', 'A.7.4.1': 'Limit collection', 'A.7.4.2': 'Limit processing', 'A.7.4.3': 'Accuracy and quality',
    'A.7.4.4': 'Minimization objectives', 'A.7.4.5': 'De-identification and deletion when processing ends', 'A.7.4.6': 'Temporary files',
    'A.7.4.7': 'Retention', 'A.7.4.8': 'Disposal', 'A.7.4.9': 'Transmission controls',
    'A.7.5.1': 'Basis for cross-border transfer', 'A.7.5.2': 'Destination countries and organizations', 'A.7.5.3': 'Records of transfers',
    'A.7.5.4': 'Records of disclosures to third parties',
    'B.8.2.1': 'Customer agreement', 'B.8.2.2': "Processing only for the customer's purposes", 'B.8.2.3': 'No marketing or advertising use',
    'B.8.2.4': 'Instructions that break the law', 'B.8.2.5': 'Helping the customer meet obligations', 'B.8.2.6': 'Records of PII processing',
    'B.8.3.1': 'Obligations to PII principals', 'B.8.4.1': 'Temporary files', 'B.8.4.2': 'Returning, transferring or disposing of PII',
    'B.8.4.3': 'Transmission controls', 'B.8.5.1': 'Basis for cross-border transfer', 'B.8.5.2': 'Destination countries and organizations',
    'B.8.5.3': 'Records of disclosures to third parties', 'B.8.5.4': 'Notifying disclosure requests', 'B.8.5.5': 'Legally binding disclosures',
    'B.8.5.6': 'Disclosing subcontractors', 'B.8.5.7': 'Engaging a subcontractor', 'B.8.5.8': 'Changing a subcontractor',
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
    if framework not in EDITIONS:
        fail(f'{framework}: no entry in EDITIONS - review which edition is newest and record it')
    doc = {
        'framework': framework, 'name': name,
        'generatedBy': 'compliance/tools/import_framework_catalogs.py (do not edit by hand)',
        'sources': sources, 'edition': EDITIONS[framework], 'notes': notes, 'count': len(controls), 'controls': controls,
    }
    path = os.path.join(OUT, f'{framework}.json')
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(doc, f, indent=1, ensure_ascii=False)
        f.write('\n')
    print(f'{framework:13} {len(controls):5} controls -> {os.path.relpath(path, REPO)}')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--sources', default=os.path.join(REPO, 'compliance', 'sources'), help='folder holding the source files (default: compliance/sources)')
    ap.add_argument('--retrieved', default=datetime.date.today().isoformat(), help='download date for a source with none recorded in RETRIEVED')
    a = ap.parse_args()

    src = {}
    for key, s in SOURCES.items():
        p = os.path.join(a.sources, s['file'])
        if not os.path.exists(p):
            fail(f'missing {s["file"]} - download it from {s["url"]}')
        blob = open(p, 'rb').read()
        meta = {k: v for k, v in s.items() if k not in ('file', 'retrieved')}
        meta.update(file=s['file'], sha256=hashlib.sha256(blob).hexdigest().upper(), bytes=len(blob),
                    retrieved=s.get('retrieved') or RETRIEVED.get(key) or a.retrieved)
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
    subs, category, csf_pci = [], None, {}
    for r in sheet:
        b, c, refs = r.get('B') or '', r.get('C') or '', r.get('E') or ''
        m = re.match(r'(.+?) \(([A-Z]{2}\.[A-Z]{2})\)', b)
        if m:
            category = f'{m[2]} {m[1]}'
        m = re.match(r'([A-Z]{2}\.[A-Z]{2}-\d{2}): (.+)', c, re.S)
        if not m or m[2].startswith('[Withdrawn'):  # the export still lists CSF 1.1 subcategories, marked withdrawn
            continue
        ids = re.findall(r'SP 800-53 Rev 5[.\d]*: ([A-Z]{2}-\d+(?:\(\d+\))?)', refs)
        csf_pci[m[1]] = re.findall(r'^PCI DSS[^:]*: ([A-Z]?\d+(?:\.\d+)*)\s*$', refs, re.M)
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

    def ids53(text, where):
        """'RA-2, SC-28, AC-2(1)' -> hub ids (unknown or withdrawn ones reported and dropped)."""
        found = re.findall(r'[A-Z]{2}-\d+(?:\s*\(\d+\))?', text or '')
        return hub_list([f.replace(' ', '') for f in found], where)

    # ---- Microsoft cloud security benchmark v2 ------------------------------
    mcsb = []
    for d, domain in MCSB_DOMAINS.items():
        text = open(src[f'mcsb:{d}'][0], encoding='utf-8').read()
        for sec in re.split(r'\n(?=## [A-Z]{2}-\d+: )', text)[1:]:
            head = re.match(r'## ([A-Z]{2}-\d+): (.+)', sec)
            maps = dict(re.findall(r'^- \*\*(CIS Controls v8\.1|NIST SP 800-53 Rev\.5|PCI-DSS v4|NIST CSF v2\.0|ISO 27001:2022|SOC 2):\*\* *(.*)$', sec, re.M))
            split = lambda k: [x.strip() for x in re.split(r'[,;]', maps.get(k, '')) if x.strip()]
            mcsb.append({'id': head[1], 'title': head[2].strip(), 'group': domain,
                         'hub': ids53(maps.get('NIST SP 800-53 Rev.5'), head[1]),
                         'pci': split('PCI-DSS v4'), 'soc2': split('SOC 2')})
    if len(mcsb) != 81:
        fail(f'expected 81 MCSB v2 controls, found {len(mcsb)}')
    mcsb_sources = [src[k][1] for k in SOURCES if k.startswith('mcsb:')]
    write('MCSB', 'Microsoft cloud security benchmark v2', mcsb_sources,
          [{k: v for k, v in c.items() if k not in ('pci', 'soc2')} for c in mcsb],
          "Hub = Microsoft's own mapping of each control to NIST SP 800-53 Rev. 5 (the 'Control mapping' section of each control). "
          f"{sum(1 for c in mcsb if not c['hub'])} controls publish no mapping (mostly the newer AI controls) and need a direct assessment.")

    def via_mcsb(key, fid):
        return [c for c in mcsb if fid in c[key]]

    # ---- SOC 2 (Trust Services Criteria), hub = AICPA's own mapping ---------
    soc_hub, soc_none = {k: set() for k in SOC2_NAMES}, set()
    for r in xlsx_rows(src['soc2-map'][0])['NIST 800-53 as Points of Focus']:
        crit, ref = (r.get('A') or '').strip(), (r.get('B') or '').strip()
        if not re.fullmatch(r'[A-Z]+\d\.\d+', crit) or not ref:
            continue
        if crit not in soc_hub:
            fail(f'AICPA mapping cites criterion {crit}, not in SOC2_NAMES')
        if ref == 'None':  # AICPA's explicit statement that no 800-53 control applies
            soc_none.add(crit); continue
        m_ = re.match(r'([A-Z]{2}-\d+(?:\(\d+\))?)', ref)  # 'PS-6a' -> PS-6, 'AC-2(3)(a)' -> AC-2(3)
        if not m_:
            fail(f'AICPA mapping {crit} -> {ref!r}: not an 800-53 reference')
        soc_hub[crit].add(m_[1])
    unknown = sorted({x for c in mcsb for x in c['soc2']} - set(SOC2_NAMES))
    if unknown:
        fail(f'MCSB v2 cites SOC 2 criteria not in SOC2_NAMES: {unknown}')
    soc2 = [{'id': k, 'title': t, 'group': SOC2_GROUPS[re.match(r'[A-Z]+', k)[0]], 'hub': hub_list(soc_hub[k], k)}
            | ({'via': 'AICPA maps no 800-53 control to this criterion'} if k in soc_none and not soc_hub[k] else {})
            for k, t in SOC2_NAMES.items()]
    write('SOC2', 'SOC 2 - AICPA 2017 Trust Services Criteria (revised points of focus 2022)', [src['soc2-map'][1]], soc2,
          "Criterion IDs match Azure's SOC 2 Type 2 initiative; names are this project's own words (the criteria text is AICPA's). "
          "Hub = AICPA's own mapping of the criteria to NIST 800-53 Rev. 5, which AICPA presents as additional points of focus, "
          'not as equivalence. Item-level references (e.g. PS-6a) are reduced to the control or enhancement.')

    # ---- PCI DSS v4.0.1: full requirement list from the standard; hub two hops --
    global pymupdf
    try:
        import pymupdf
    except ImportError:
        fail('the PCI DSS PDF needs PyMuPDF: pip install pymupdf')
    doc = pymupdf.open(src['pci-std'][0])
    pages = [doc[i].get_text() for i in range(doc.page_count)]
    first = next(i for i, t in enumerate(pages) if re.search(r'^\s*1\.1\.1\s', t, re.M) and 'Defined Approach' in t)
    last = max(i for i, t in enumerate(pages) if re.search(r'^\s*A3\.\d+\.\d+', t, re.M))
    pci_ids = set()
    for t in pages[first:last + 1]:  # requirement tables: each row starts with its number
        pci_ids.update(re.findall(r'^\s*(A?\d{1,2}(?:\.\d{1,2}){2,4})\s', t, re.M))
    kids = {}
    for i in pci_ids:
        parent_id, n = i.rsplit('.', 1)
        kids.setdefault(parent_id, set()).add(int(n))
    holes = {k: sorted(set(range(1, max(v) + 1)) - v) for k, v in kids.items() if set(range(1, max(v) + 1)) - v}
    if holes or len(pci_ids) < 250:
        fail(f'PCI DSS extraction looks wrong: {len(pci_ids)} requirements, numbering gaps {holes}')
    pci_hub, pci_via = {i: set() for i in pci_ids}, {}
    for sub in subs:
        for x in csf_pci.get(sub['id'], []):
            if x not in pci_ids:
                print(f'  note: CSF {sub["id"]} cites PCI {x} - not in PCI DSS v4.0.1; dropped'); continue
            pci_hub[x].update(sub['hub']); pci_via.setdefault(x, set()).add('CSF ' + sub['id'])
    for c in mcsb:
        for x in c['pci']:
            if not re.fullmatch(r'[A-Z]?\d+(\.\d+)*', x):
                print(f'  note: MCSB {c["id"]} cites PCI "{x}" - not a requirement number; skipped'); continue
            if x not in pci_ids:
                print(f'  note: MCSB {c["id"]} cites PCI {x} - not in PCI DSS v4.0.1 (an older numbering?); dropped'); continue
            pci_hub[x].update(c['hub']); pci_via.setdefault(x, set()).add('MCSB ' + c['id'])
    pci = []
    for k in sorted(pci_hub, key=sort_key):
        principal = k.split('.')[0]
        if principal not in PCI_PRINCIPAL:
            fail(f'PCI requirement {k}: unknown principal requirement {principal}')
        pci.append({'id': k, 'title': PCI_PRINCIPAL[principal], 'group': f'Requirement {principal}' if principal.isdigit() else PCI_PRINCIPAL[principal],
                    'hub': sorted(pci_hub[k], key=sort_key), 'via': ', '.join(sorted(pci_via.get(k, []), key=sort_key))})
    write('PCI-DSS', 'PCI DSS v4.0.1', [src['pci-std'][1], src['csf-refs'][1]] + mcsb_sources, pci,
          f'All {len(pci)} requirements, numbered as in the standard (checked: no gaps in the numbering). '
          "Titles show the principal requirement, in this project's words; PCI's text is not copied. "
          "Hub is TWO hops, through the CSF 2.0 subcategories and MCSB v2 controls that cite each requirement (see 'via'); "
          'requirements neither cites need a direct assessment. Citations of numbers that are not in v4.0.1 are dropped.')

    # ---- HIPAA Security Rule (+ Breach Notification, author-mapped) ----------
    hj = json.load(open(src['hipaa-list'][0], encoding='utf-8'))['response']['elements']
    els = {e['element_identifier']: e for e in hj['elements']}
    parent = {r['dest_element_identifier']: r['source_element_identifier'] for r in hj['relationships']}
    def safeguard(i):
        while i in parent and els.get(i, {}).get('element_type') != 'security_rule':
            i = parent[i]
        return f"{els[i]['title']} ({i})" if i in els else ''
    # The dataset repeats some specifications as child text nodes ('...(B).1', '...(i).2');
    # only the real standards and implementation specifications count.
    wanted = [e for e in hj['elements'] if e['element_type'] in ('standard', 'imp_spec')
              and not re.search(r'\.\d+$', e['element_identifier'])]
    known = {e['element_identifier'] for e in wanted}
    h_hub, h_kind = {k: set() for k in known}, {}
    for name, rows in xlsx_rows(src['hipaa-map'][0]).items():
        for r in rows[1:]:
            ctl, ref, desc = (r.get('A') or '').strip(), (r.get('D') or '').strip(), r.get('E') or ''
            if not ctl or not ref or ctl.lower().startswith('focal'):
                continue
            for one in [x for x in re.split(r'[,;\s]+', ref) if x]:
                if one not in known:
                    fail(f'HIPAA crosswalk row {ctl} -> {one!r}: not a standard or implementation specification in SP 800-66r2')
                h_hub[one].add(ctl)
                k = re.match(r'[^:(]*\((R|A)\):', desc)
                if k:
                    h_kind[one] = 'Required' if k[1] == 'R' else 'Addressable'
    hipaa = []
    for e in sorted(wanted, key=lambda e: sort_key(e['element_identifier'])):
        i = e['element_identifier']
        kind = f" ({h_kind[i]})" if e['element_type'] == 'imp_spec' and i in h_kind else ''
        hipaa.append({'id': i, 'title': e['title'] + kind, 'group': safeguard(i), 'hub': hub_list(h_hub[i], i)})
    core = [e for e in wanted if re.match(r'164\.31[02]|164\.308', e['element_identifier'])]
    std, spec = sum(e['element_type'] == 'standard' for e in core), sum(e['element_type'] == 'imp_spec' for e in core)
    if (std, spec) != (18, 36):  # HHS: sections 164.308-164.312 hold 18 standards and 36 implementation specifications
        fail(f'164.308-164.312: expected 18 standards and 36 implementation specifications, found {std} and {spec}')
    for i, title, mapped in HIPAA_BREACH:
        hipaa.append({'id': i, 'title': title, 'group': 'Breach Notification Rule (Subpart D)', 'hub': hub_list(mapped, i),
                      'via': 'author judgement (no published crosswalk)'})
    write('HIPAA', 'HIPAA Security Rule and Breach Notification Rule', [src['hipaa-list'][1], src['hipaa-map'][1]], hipaa,
          "Security Rule: every standard and implementation specification (R = required, A = addressable) from NIST SP 800-66 Rev. 2, "
          "hub = NIST's HIPAA-to-800-53 crosswalk. Breach Notification Rule sections are mapped by the author (labelled 'via').")

    # ---- FERPA (author-mapped) --------------------------------------------------
    ferpa = [{'id': i, 'title': t, 'group': g, 'hub': hub_list(h, i), 'via': 'author judgement (no published crosswalk)'}
             for i, t, h, g in FERPA_REQS]
    write('FERPA', 'FERPA (34 CFR Part 99)',
          [{'publisher': 'US Department of Education', 'title': '34 CFR Part 99 (eCFR)', 'authored': True,
            'url': 'https://www.ecfr.gov/current/title-34/subtitle-A/part-99', 'license': 'US regulation, public domain',
            'retrieved': '2026-09-29'}],
          ferpa, 'No published crosswalk exists. The provisions an information system must support, summarised and mapped to 800-53 by the author.')

    # ---- Azure Policy: a shared policy definition links two frameworks' controls --
    def initiative(key, prefix):
        d = json.load(open(src[key][0], encoding='utf-8'))
        by_group = {}
        for pol in d['policies']:
            for g in pol['groups'] or []:
                by_group.setdefault(g.replace(prefix, ''), set()).add(pol['def'].lower())
        return by_group
    n53_groups = initiative('az-53', 'NIST_SP_800-53_R5_')
    pol_to_53 = {}
    for g, pols in n53_groups.items():
        for pol in pols:
            pol_to_53.setdefault(pol, set()).add(g)
    def via_policy(groups, gid):
        return {c for pol in groups.get(gid, ()) for c in pol_to_53.get(pol, ())}
    az_sources = [src['az-53'][1]]

    # ---- CIS Microsoft Azure benchmarks ------------------------------------------
    # Foundations v6.0.0 in full, plus the Service Category Benchmark sections
    # for services this environment runs (CIS: apply a service benchmark only
    # to services in use). Hub = two hops, both published by CIS: each
    # recommendation's CIS Controls v8 safeguards, then CIS's own v8.1 to
    # 800-53 mapping (CIS kept the v8 safeguard numbers in v8.1).
    cis_rows = xlsx_rows(src['cis-map'][0])['All CIS Controls & Safeguards']
    safeguard_53, safeguard_title, seq, prev = {}, {}, {}, None
    for r in cis_rows[1:]:
        if not r.get('C'):
            continue   # a whole-Control heading row, or its description
        ctl, title = r['B'].strip(), r['F'].strip()
        if (ctl, title) != prev:   # next safeguard: number it by its order within its Control
            seq[ctl] = seq.get(ctl, 0) + 1
            prev = (ctl, title)
        sid = f'{ctl}.{seq[ctl]}'
        if float(sid) != float(r['C']):   # Excel stores 4.10 as the number 4.1; the order disambiguates, this verifies
            fail(f'CIS mapping: safeguard {sid} ({title}) is numbered {r["C"]} in the workbook - rows out of order?')
        safeguard_title[sid] = title
        safeguard_53.setdefault(sid, set()).update([r['L']] if r.get('L') else [])
    if len(safeguard_title) != 153:
        fail(f'CIS Controls v8.1 has 153 safeguards; the mapping lists {len(safeguard_title)}')

    def control_level_hub(control, rec_id):
        """800-53 controls for a recommendation that cites a whole CIS Control instead of a safeguard: none.
        CIS maps only safeguards to 800-53, and its methodology leans to under-mapping. The union of a
        Control's safeguards (32 controls for Control 3) would credit e.g. resource locks with encryption
        and logging evidence, so the row needs a direct assessment instead (decided 2026-09-30)."""
        return set()

    REC = re.compile(r'^(\d+(?:\.\d+)+) (.+?) \((Automated|Manual)\)\s*$')
    def cis_benchmark(key, label, prefix, sections):
        doc = pymupdf.open(src[key][0])
        toc = doc.get_toc()
        names = {m[1]: m[2] for t in toc if t[0] == 2 and (m := re.match(r'^(\d+) (.+)$', t[1]))}
        recs = [(m[1], m[2], t[2]) for t in toc if (m := REC.match(t[1]))]
        headings = {t[1].strip() for t in toc if not REC.match(t[1])}   # section titles such as '3.1 Virtual Machines'
        appendix = {t[1]: t[2] for t in toc if t[0] == 1 and t[1].startswith('Appendix')}
        p0 = appendix['Appendix: CIS Controls v8 Unmapped Recommendations']
        unmapped = ''.join(doc[p - 1].get_text() for p in range(p0, min(v for v in appendix.values() if v > p0)))
        out = []
        for i, (rid, title, page) in enumerate(recs):
            top = rid.split('.')[0]
            if sections and top not in sections:
                continue
            end = recs[i + 1][2] if i + 1 < len(recs) else appendix['Appendix: Summary Table']
            text = ''.join(doc[p - 1].get_text() for p in range(page, end + 1))
            text = text[text.find(rid + ' '):]
            if i + 1 < len(recs) and ('\n' + recs[i + 1][0] + ' ') in text:
                text = text[:text.find('\n' + recs[i + 1][0] + ' ')]
            v8 = re.search(r'CIS Controls:.*?\nv8\s*\n(.*?)(?:\nv7\s*\n|$)', text, re.S)
            if not v8:
                fail(f'{label} {rid}: no CIS Controls v8 table')
            table = []
            for line in v8[1].split('\n'):   # the table ends at the next section heading or the MITRE ATT&CK table
                if line.strip() in headings or line.startswith('MITRE ATT&CK'):
                    break
                table.append(line)
            pairs = re.findall(r'(?m)^(\d{1,2}\.\d{1,2}) (\S.*?)\s*$', '\n'.join(table))
            cited = [s for s, _ in pairs]
            whole = re.findall(r'(?m)^(\d{1,2}) [A-Z]', '\n'.join(table))
            for s, t in pairs:   # the benchmark's v8 title must start like CIS's v8.1 title (same safeguard, same number)
                if s != '0.0' and s in safeguard_title and not safeguard_title[s].lower().startswith(t.lower()[:15]):
                    fail(f'{label} {rid}: safeguard {s} is titled {t!r} here but {safeguard_title[s]!r} in CIS Controls v8.1')
            if cited == ['0.0']:   # CIS's own marker: deliberately mapped to no safeguard
                out.append({'id': prefix + rid, 'title': re.sub(r'\s+', ' ', title), 'group': f'{label}: {top}. {names[top]}',
                            'hub': [], 'via': 'CIS marks it "Explicitly Not Mapped" to CIS Controls v8'})
                continue
            for s in cited:
                if s not in safeguard_title:
                    fail(f'{label} {rid}: cites safeguard {s}, not in CIS Controls v8.1')
            if not cited and not whole and f'{rid} ' not in unmapped:
                fail(f'{label} {rid}: cites no safeguard, yet is not in the benchmark\'s unmapped appendix')
            h = set().union(*(safeguard_53[s] for s in cited)) | set().union(*(control_level_hub(c, rid) for c in whole))
            h = hub_list(h, f'{label} {rid}')
            via = ('CIS: safeguard' + ('s ' if len(cited) > 1 else ' ') + ', '.join(cited) +
                   " of CIS Controls v8, then CIS's v8.1 to 800-53 mapping" if cited else
                   'CIS cites the whole CIS Control ' + ', '.join(whole) + ', not a safeguard; CIS maps only safeguards to 800-53')
            out.append({'id': prefix + rid, 'title': re.sub(r'\s+', ' ', title),
                        'group': f'{label}: {top}. {names[top]}', 'hub': h, 'via': via})
        return out
    cis = (cis_benchmark('cis-f6', 'Foundations v6.0.0', '', None) +
           cis_benchmark('cis-db2', 'Database Services v2.0.0', 'DB-', {'9'}) +
           cis_benchmark('cis-st2', 'Storage Services v2.0.0', 'ST-', {'10', '16'}))
    write('CIS-AZURE', 'CIS Microsoft Azure Benchmarks: Foundations v6.0.0 + Database and Storage Services v2.0.0 (sections in use)',
          [src['cis-f6'][1], src['cis-db2'][1], src['cis-st2'][1], src['cis-map'][1]], cis,
          f'{len(cis)} recommendations with CIS\'s own titles (CC BY-NC-SA 4.0, attributed to the Center for Internet Security): '
          'all of Foundations v6.0.0, plus Database Services section 9 (Azure SQL Database, IDs DB-) and Storage Services sections 10 '
          '(Blob Storage) and 16 (Storage Accounts, IDs ST-). CIS applies a service benchmark only to services in use; adding a service '
          '(e.g. virtual machines) means adding its section here. Hub is TWO hops, both published by CIS: the CIS Controls v8 '
          'safeguards each recommendation cites, then CIS\'s CIS Controls v8.1 to NIST SP 800-53 Rev. 5 mapping. '
          'Azure Policy still measures Foundations v2.0.0 (assignment pa-iaclab-audit-cis-azure-2-0-0).')

    # ---- ISO/IEC 27017:2015 (ITU-T X.1631) -------------------------------------
    doc = pymupdf.open(src['x1631'][0])
    text = '\n'.join(doc[i].get_text() for i in range(doc.page_count))
    x_ids = set(re.findall(r'^\s*((?:CLD\.)?\d{1,2}\.\d{1,2}\.\d{1,2})\s+[A-Z]', text, re.M)) - {i for i in ISO27017_NAMES if False}
    x_ids = {i for i in x_ids if not i.startswith('3.')}   # clause 3 is definitions
    if x_ids != set(ISO27017_NAMES):
        fail(f'X.1631 and ISO27017_NAMES disagree: {sorted(x_ids ^ set(ISO27017_NAMES), key=sort_key)}')
    g17, g13 = initiative('az-27017', 'ISO_IEC_27017_2015_'), initiative('az-27001-2013', 'ISO27001-2013_')
    g17 = {k.replace('Annex_A:_', ''): v for k, v in g17.items()}
    iso17 = []
    for k, title in ISO27017_NAMES.items():
        h = via_policy(g17, k) | via_policy(g13, 'A.' + k)
        via = 'Azure Policy: shared policy definitions (ISO 27017:2015 / ISO 27001:2013 initiatives and NIST SP 800-53 Rev. 5)' if h else ''
        if not h and k in ISO27017_CLD_AUTHOR:
            h, via = set(ISO27017_CLD_AUTHOR[k]), 'author judgement (no published crosswalk)'
        top = k.split('.')[1] if k.startswith('CLD') else k.split('.')[0]
        group = 'Annex A - cloud service extended controls (CLD)' if k.startswith('CLD') else f'Clause {top} (ISO/IEC 27002:2013 numbering)'
        iso17.append({'id': k, 'title': title, 'group': group, 'hub': hub_list(h, k)} | ({'via': via} if via else {}))
    guided = len(re.findall(r'Implementation guidance for cloud services', text))
    write('ISO27017', 'ISO/IEC 27017:2015 (ITU-T X.1631)', [src['x1631'][1], src['az-27017'][1], src['az-27001-2013'][1]] + az_sources, iso17,
          f"All {len(iso17)} controls: the 114 ISO/IEC 27002:2013 controls it extends ({guided} carry cloud-specific guidance) plus 7 cloud-only CLD controls. "
          "Names are this project's own. Hub is TWO hops via Azure Policy (Microsoft's ISO 27017 and ISO 27001:2013 initiatives share policy "
          "definitions with its 800-53 initiative); CLD controls Azure does not cover are mapped by the author. ITU has since superseded this edition.")

    # ---- ISO/IEC 27701:2019 (Annex A controller, Annex B processor) --------------
    pf53 = {}
    for r in xlsx_rows(src['pf-53'][0])['PF to SP 800-53r5']:
        sub = re.match(r'([A-Z]{2}\.[A-Z]{2}-P\d+)', (r.get('D') or '').strip())
        if sub:
            pf53[sub[1]] = re.findall(r'[A-Z]{2}-\d+(?:\(\d+\))?', r.get('E') or '')
    pf_cites = {}
    for r in xlsx_rows(src['pf-27701'][0])['Privacy Framework to Source']:
        sub = re.match(r'([A-Z]{2}\.[A-Z]{2}-P\d+)', (r.get('B') or '').strip())
        if sub:
            for x in re.findall(r'(?<![\d.])([78](?:\.\d+){2})(?![\d.])', r.get('C') or ''):  # not '8.2.7' inside '6.8.2.7'
                pf_cites.setdefault(('A.' if x.startswith('7') else 'B.') + x, set()).add(sub[1])
    stray = sorted(set(pf_cites) - set(ISO27701_NAMES), key=sort_key)
    if stray:
        fail(f'Microsoft crosswalk cites 27701 Annex controls not in ISO27701_NAMES: {stray}')
    iso701 = []
    for k, title in ISO27701_NAMES.items():
        subs = sorted(pf_cites.get(k, ()), key=sort_key)
        h = hub_list({c for sub in subs for c in pf53.get(sub, [])}, k)
        iso701.append({'id': k, 'title': title, 'hub': h,
                       'group': 'Annex A - PII controllers' if k.startswith('A.') else 'Annex B - PII processors'}
                      | ({'via': 'NIST Privacy Framework ' + ', '.join(subs)} if subs else {}))
    write('ISO27701', 'ISO/IEC 27701:2019 (privacy information management)', [src['pf-27701'][1], src['pf-53'][1]], iso701,
          f"The {len(iso701)} Annex A (controller) and Annex B (processor) controls, names in this project's own words; "
          f"{sum(1 for k in ISO27701_NAMES if k in pf_cites)} are cited by Microsoft's crosswalk. Hub is TWO hops: control -> the Privacy Framework "
          "subcategories Microsoft maps it to -> NIST's Privacy Framework-to-800-53 mapping (see 'via'). Clauses 5-6 extend ISO/IEC 27001/27002 "
          'and are covered by the ISO27001 catalog.')


if __name__ == '__main__':
    main()
