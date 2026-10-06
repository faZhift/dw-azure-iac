"""Fail if a Terraform root manages key-less storage without Entra ID.

Every storage account in this project is meant to be identity-only
(shared_access_key_enabled = false). The azurerm provider talks to a
storage account's data plane (blob service, containers) during create
and refresh, and by default it does so with the account key - which a
key-less account refuses. A root that manages such an account, directly
or through a module, must therefore set storage_use_azuread = true in its
provider "azurerm" block.

Build 120 (2026-10-04) is why this exists: shared/wus and shared/cnc
gained the evidence module without that setting, the new accounts were
left tainted, and every plan of both roots failed until PR #56.

Runs in the pipeline's Validate stage; no Azure access needed.
    python scripts/check-storage-auth.py      # exit 1 on any violation
"""
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
ROOT_DIRS = sorted(
    p for parent in ('terraform/shared', 'terraform/environments')
    for p in (REPO / parent).iterdir()
    if p.is_dir() and any(p.glob('*.tf'))
)

# A local module call: source = "../../modules/<name>" (registry modules
# aren't used in this project).
MODULE_SOURCE = re.compile(r'source\s*=\s*"(\.{1,2}/[^"]+)"')

# terraform fmt aligns "=" signs, so allow any spacing around them.
KEYLESS = re.compile(r'\bshared_access_key_enabled\s*=\s*false\b')
AZUREAD = re.compile(r'\bstorage_use_azuread\s*=\s*true\b')


def tf_text(directory):
    """All .tf files in one directory, comments stripped, as one string."""
    text = ''
    for f in sorted(directory.glob('*.tf')):
        for line in f.read_text(encoding='utf-8').splitlines():
            text += re.sub(r'\s*(#|//).*$', '', line) + '\n'
    return text


def module_dirs(directory, seen=None):
    """Every local module a directory calls, followed recursively."""
    seen = set() if seen is None else seen
    for rel in MODULE_SOURCE.findall(tf_text(directory)):
        target = (directory / rel).resolve()
        if target not in seen and target.is_dir():
            seen.add(target)
            module_dirs(target, seen)
    return seen


def azurerm_provider_block(text):
    """The body of the root's provider "azurerm" { ... } block, or ''."""
    m = re.search(r'provider\s+"azurerm"\s*\{', text)
    if not m:
        return ''
    depth, i = 1, m.end()
    while depth and i < len(text):
        depth += {'{': 1, '}': -1}.get(text[i], 0)
        i += 1
    return text[m.end():i - 1]


def violations(root_name, root_text, module_texts):
    """Return a list of messages (empty = this root is fine).

    root_text     - the root's own .tf files (comments stripped)
    module_texts  - {module directory name: its .tf text}, every local
                    module the root uses, followed recursively
    provider body - azurerm_provider_block(root_text)
    """
    provider = azurerm_provider_block(root_text)
    problems = []
    # Where does a key-less account come from: the root itself, or which
    # module? Naming the source tells whoever hits this which change did
    # it. Only "needed but missing" fails: a setting nobody needs any more
    # is harmless, and flagging it would make the check noisy.
    sources = (['the root itself'] if KEYLESS.search(root_text) else []) + \
        [f'module "{name}"' for name, text in sorted(module_texts.items()) if KEYLESS.search(text)]
    if sources and not AZUREAD.search(provider):
        problems.append(f'manages key-less storage ({", ".join(sources)}) but its '
                        'provider "azurerm" block lacks storage_use_azuread = true')
    return problems


def main():
    failed = False
    for root in ROOT_DIRS:
        name = root.relative_to(REPO).as_posix()
        modules = {d.name: tf_text(d) for d in module_dirs(root)}
        for msg in violations(name, tf_text(root), modules):
            print(f'{name}: {msg}')
            failed = True
    if failed:
        print('\nA key-less storage account needs Entra ID for its data plane: add '
              'storage_use_azuread = true to the root\'s provider "azurerm" block '
              '(see terraform/shared/state/main.tf).')
        return 1
    print(f'Storage authentication OK in {len(ROOT_DIRS)} roots.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
