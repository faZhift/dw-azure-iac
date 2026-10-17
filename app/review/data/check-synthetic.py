"""Check that every matter document is synthetic, then write (or verify)
the SHA-256 manifest.

Rules (README.md): every document starts with the synthetic banner; email
addresses and web addresses only under .example; phone numbers only in
the 555-0100..555-0199 range; Social Security numbers only in the
advertising range 987-65-4320..4329; card numbers only the payment
brands' published test numbers; no IPv4 addresses. Each matter.json lists
exactly the files in its documents folder.

Usage (standard library only, so it runs on any agent):
  python app/review/data/check-synthetic.py           check, rewrite manifest.sha256
  python app/review/data/check-synthetic.py --check   check, fail if the manifest differs
"""
import hashlib
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent
MANIFEST = ROOT / 'manifest.sha256'
BANNER = '[SYNTHETIC - DW Security Services lab'

# Published test card numbers (Visa, Mastercard, American Express,
# Discover, JCB, Diners Club): Luhn-valid and never issued.
TEST_CARDS = {
    '4111111111111111', '4012888888881881', '4222222222222',
    '5555555555554444', '5105105105105100', '2223003122003222',
    '378282246310005', '371449635398431',
    '6011111111111117', '6011000990139424',
    '3530111333300000', '30569309025904',
}
SSN_ALLOWED = {f'987-65-432{d}' for d in range(10)}

EMAIL = re.compile(r'[A-Za-z0-9._%+-]+@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+)')
URL = re.compile(r'https?://([A-Za-z0-9.-]+)')
SSN = re.compile(r'(?<![\d-])\d{3}-\d{2}-\d{4}(?![\d-])')
# A phone number: optional country code, optional area code, then the
# 3+4 digit local part. Only 555-01xx local parts are allowed. A bare area
# code must use the same separator as the local part, so a regulation
# number such as "DFARS 252.204-7012" isn't read as a phone number.
PHONE = re.compile(r'(?<![\w.-])(?:\+\d{1,3}[ .-]?)?(?:\(\d{3}\) ?|\d{1,4}(?P<sep>[ .-])(?=\d{3}(?P=sep)))?(\d{3})[ .-](\d{4})(?![\w-])')
DIGIT_RUN = re.compile(r'(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)')
IPV4 = re.compile(r'(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])')


def luhn(number):
    total, alt = 0, False
    for ch in reversed(number):
        d = int(ch)
        if alt:
            d = d * 2 - 9 if d > 4 else d * 2
        total, alt = total + d, not alt
    return total % 10 == 0


def check_text(rel, text, problems):
    if not text.startswith(BANNER):
        problems.append(f'{rel}: first line is not the synthetic banner')
    for m in EMAIL.finditer(text):
        if not m.group(1).lower().endswith('.example'):
            problems.append(f'{rel}: email address outside .example: {m.group(0)}')
    for m in URL.finditer(text):
        if not m.group(1).lower().endswith('.example'):
            problems.append(f'{rel}: web address outside .example: {m.group(0)}')
    for m in SSN.finditer(text):
        if m.group(0) not in SSN_ALLOWED:
            problems.append(f'{rel}: Social Security number outside 987-65-4320..4329: {m.group(0)}')
    for m in PHONE.finditer(text):
        if not (m.group(2) == '555' and m.group(3).startswith('01')):
            problems.append(f'{rel}: phone number outside 555-0100..0199: {m.group(0).strip()}')
    for m in DIGIT_RUN.finditer(text):
        digits = re.sub(r'[ -]', '', m.group(0))
        if 13 <= len(digits) <= 19 and luhn(digits) and digits not in TEST_CARDS:
            problems.append(f'{rel}: card-like number that is not a published test number: {m.group(0)}')
    for m in IPV4.finditer(text):
        problems.append(f'{rel}: IPv4 address: {m.group(0)}')


def main():
    problems, hashes = [], []
    for matter_json in sorted(ROOT.glob('*/*/matter.json')):
        folder = matter_json.parent
        matter = json.loads(matter_json.read_text(encoding='utf-8'))
        rel_matter = matter_json.relative_to(ROOT).as_posix()
        if matter.get('synthetic') is not True:
            problems.append(f'{rel_matter}: "synthetic": true is missing')
        if matter.get('id') != folder.name:
            problems.append(f'{rel_matter}: id {matter.get("id")!r} does not match its folder')
        listed = {d['file'] for d in matter.get('documents', [])}
        present = {p.relative_to(folder).as_posix() for p in (folder / 'documents').glob('*') if p.is_file()}
        for f in sorted(listed - present):
            problems.append(f'{rel_matter}: lists {f}, which does not exist')
        for f in sorted(present - listed):
            problems.append(f'{rel_matter}: {f} exists but is not listed')
        for f in sorted(present):
            path = folder / f
            data = path.read_bytes()
            rel = path.relative_to(ROOT).as_posix()
            if b'\r' in data:
                problems.append(f'{rel}: carriage returns (CRLF) - documents are stored with LF only')
            check_text(rel, data.decode('utf-8'), problems)
            hashes.append(f'{hashlib.sha256(data).hexdigest()}  {rel}')

    manifest = '\n'.join(hashes) + '\n'
    if '--check' in sys.argv:
        if not MANIFEST.exists() or MANIFEST.read_text(encoding='utf-8') != manifest:
            problems.append('manifest.sha256 is missing or out of date: run check-synthetic.py and commit the result')
    elif not problems:
        MANIFEST.write_text(manifest, encoding='utf-8', newline='\n')

    for p in problems:
        print('PROBLEM ' + p)
    print(f'{len(hashes)} documents checked, {len(problems)} problems.')
    sys.exit(1 if problems else 0)


if __name__ == '__main__':
    main()
