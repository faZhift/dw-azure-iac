# The publication filter (AC-22; showcase design section 5, ADR-0015).
# What the PUBLIC edition of the compliance site may show. The private
# edition - the audit record in the write-once evidence snapshots - is
# never filtered. Changed only through pull requests: the owner, reviewing
# the PR, is the designated reviewer of public content.
#
# Read by compliance/tools/Build-ComplianceSite.ps1 -Edition Public and
# compliance/tools/Test-PublicEdition.ps1 (the fail-closed leak check).
#
#   Replace     regular expressions applied IN ORDER to every rendered
#               public page (case-sensitive unless the pattern says
#               (?i)). People and organizations become roles (owner,
#               2026-10-25: "roles, not names"); specific phrases come
#               before the bare name, so "the ETSU tenant" never becomes
#               "the the university tenant".
#   Block       patterns that must never appear in the public edition,
#               checked case-insensitively after the build. One hit fails
#               the build. The leak check also blocks, without a list
#               here: every GUID, every email address outside the
#               reserved example domains, every phone number outside
#               555-0100..0199, every public IPv4 address that is not a
#               framework control ID, and the exact values of the
#               contacts group's secrets (admin and auditor addresses,
#               alert emails, security phone).
#   DropTitles  frameworks whose control TITLES are someone else's text
#               (licence): the public edition shows their IDs only.
#   Omit        document IDs left out of the public edition entirely.
@{
    Replace = @(
        # ---- The hosting university and its people ------------------------
        @{ Pattern = 'East\s+Tennessee\s+State\s+University(\s*\(ETSU\)|,\s*ETSU)?'; With = 'the hosting university' }   # \s+: a line may break inside the name
        @{ Pattern = 'dev\.azure\.com/ETSU-WATSOND4\b'; With = 'dev.azure.com/YOUR-ORG' }   # runbook commands: a placeholder, as in any runbook
        @{ Pattern = '\bETSU-WATSOND4/'; With = '' }   # "project ETSU-WATSOND4/dw-azure-iac" -> "project dw-azure-iac"
        @{ Pattern = '\bETSU-WATSOND4\b'; With = 'the owner''s Azure DevOps organization' }
        @{ Pattern = '\bWATSOND4\b'; With = 'the owner''s account' }
        @{ Pattern = '\b[Tt]he ETSU\b'; With = 'the university' }
        @{ Pattern = '\b[Aa]n ETSU\b'; With = 'a university' }
        @{ Pattern = '''s ETSU\b'; With = '''s university' }   # "the owner's ETSU account"
        @{ Pattern = '\b([Yy]our|[Oo]ne|[Tt]wo|[Tt]hree|[Ee]very|[Ee]ach) ETSU\b'; With = '$1 university' }
        @{ Pattern = '\bETSU (?=multi-factor|MFA|polic|annual|information security)'; With = 'the university''s ' }
        @{ Pattern = '\bETSU student'; With = 'university student' }
        @{ Pattern = '\bETSU''s\b'; With = 'the university''s' }
        @{ Pattern = '\bETSU\b'; With = 'the university' }
        @{ Pattern = 'compliance/evidence/2026-10-14-etsu-mfa-prompt-redacted\.jpg'; With = 'a screenshot of the university''s sign-in prompt (kept in the private repository)' }
        # ---- Azure IDs (tenant, subscription, organization) ----------------
        @{ Pattern = '00000000-0000-0000-0000-000000000000'; With = '(subscription ID withheld)' }
        @{ Pattern = '00000000-0000-0000-0000-000000000009'; With = '(ID withheld)' }
        # ---- Capital letter at the start of a sentence, cell or list item --
        # (not after "e.g." or "i.e.", which end in a period mid-sentence)
        @{ Pattern = '(^|(?<!\be\.g|\bi\.e)[.!?]\s+|>\s*|\|\s*)the (university|hosting university)\b'; With = '$1The $2' }
        @{ Pattern = '(^|(?<!\be\.g|\bi\.e)[.!?]\s+|>\s*|\|\s*)university (student|enrolment)\b'; With = '$1University $2' }
    )
    Block = @(
        @{ Name = 'university name'; Pattern = 'etsu|east\s+tennessee' }
        @{ Name = 'owner account'; Pattern = 'watsond4' }
        @{ Name = 'Azure DevOps organization in a link'; Pattern = 'dev\.azure\.com/(?!YOUR-ORG\b)[a-z0-9]' }
        @{ Name = 'shared access signature'; Pattern = '[?&;]sig=' }   # ; - HTML writes & as &amp;
    )
    DropTitles = @('CIS-AZURE')   # CC BY-NC-SA 4.0 titles (frameworks.psd1)
    Omit = @()
}
