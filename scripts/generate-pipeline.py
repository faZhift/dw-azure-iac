"""Generates azure-pipelines.yml - the ONLY way that file changes.

azure-pipelines.yml is long and highly repetitive (a Plan/Apply pair per
Terraform root, each with the same init/plan/apply script), so it is built
from this script instead of being edited by hand. Change the pipeline by
changing this script, run it, and commit both files in the same PR.

    python scripts/generate-pipeline.py          # rewrite azure-pipelines.yml
    python scripts/generate-pipeline.py --check  # exit 1 if it's out of date

The pipeline's Validate stage runs --check, so a hand edit to the YAML (or a
script change without regenerating) fails the pull request. Python 3,
standard library only.
"""
import os
import sys

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))  # repo root

PR = "eq(variables['Build.Reason'], 'PullRequest')"
NOT_PR = "ne(variables['Build.Reason'], 'PullRequest')"
SCHEDULE = "eq(variables['Build.Reason'], 'Schedule')"
# Applies (and evidence) only on real deploys: never on a PR's dry run,
# never on the nightly drift-detection run, which only plans.
DEPLOY = "notIn(variables['Build.Reason'], 'PullRequest', 'Schedule')"

def flag(name):
    return f"dependencies.DetectChanges.outputs['Detect.flags.{name}']"

# R1 (owner, 2026-09-30): state follows its failure domain - each
# regional chain keeps its state in its own region, so an outage only
# blocks Terraform for resources that are down anyway. Homes are pipeline
# variables in this file, so moving one (e.g. after losing a region for
# good) is itself a PR. See terraform/shared/state/README.md.
HOMES = {
    'wus': ('stateWusRg', 'stateWusSa', 'stateWusContainer'),
    'cnc': ('stateCncRg', 'stateCncSa', 'stateCncContainer'),
}

# Stage 08d (portable pipeline): every Terraform step is PowerShell 7
# (`pwsh:`), which runs the same on the owner's Windows PC and on the Linux
# Managed DevOps Pools agents - cmd.exe (`script:` on Windows) and Windows
# PowerShell 5.1 (`powershell:`) exist only on Windows. The Azure DevOps
# task already sets $ErrorActionPreference = 'Stop'; this line makes a
# failing native command (terraform, az) stop the step too, as cmd's
# `|| exit /b 1` did.
FAIL_FAST = '$PSNativeCommandUseErrorActionPreference = $true'


def init_cmd(key, ind, home=None):
    """home=None: the region-less roots' state, North Central US (pipeline
    variables TFSTATE_RG / TFSTATE_SA, container tfstate). home='wus' or
    'cnc': that chain's own home (HOMES)."""
    rg, sa, c = (f'$({v})' for v in HOMES[home]) if home else ('$(TFSTATE_RG)', '$(TFSTATE_SA)', 'tfstate')
    return (f'{ind}terraform init -reconfigure -input=false '
            f'-backend-config="resource_group_name={rg}" '
            f'-backend-config="storage_account_name={sa}" '
            f'-backend-config="container_name={c}" -backend-config="key={key}"')

# ---- Stage 08d part B: where each job runs. The Managed DevOps Pools
# ---- (one per region, terraform/shared/cicd-<r>, tier 0) run every stage
# ---- except tier 0, which stays on the owner's PC agent (local-pc), signed
# ---- in as the owner: the pipeline identity may not change its own
# ---- permissions, runners or identity (separation of duties). Each pool's
# ---- VMs carry only their own region's identity, so a job signs in as the
# ---- identity of the pool it runs on - the pairs below.
SUBSCRIPTION_GUID = '00000000-0000-0000-0000-000000000000'
POOLS = {  # region: (Azure DevOps pool, the pipeline identity's client ID)
    'wus': ('mdp-iaclab-cicd-wus', '00000000-0000-0000-0000-000000000008'),
    'cnc': ('mdp-iaclab-cicd-cnc', '00000000-0000-0000-0000-000000000007'),
}
TIER0 = ('SharedIdentity', 'SharedCicdWus', 'SharedCicdCnc')
TIER0_ROOTS = ('shared-identity', 'shared-cicd-wus', 'shared-cicd-cnc')


def where_for(sid, home):
    """'tier0' (owner's PC only), 'wus' / 'cnc' (that region's pool), or
    'any' (region-less roots: West US's pool, Canada Central's on a DR-only
    run, when West US is down)."""
    return 'tier0' if sid in TIER0 else (home or 'any')


def _if_pool(ind, where, key, pc_value, value_of, pc_extra=''):
    """A ${{ if }} block choosing a value by where the job runs: the PC
    when the break-glass parameter runOnPc is ticked (or pc_extra holds),
    else the region's pool."""
    pc_cond = f"or(parameters.runOnPc, {pc_extra})" if pc_extra else 'parameters.runOnPc'
    out = [f'{ind}${{{{ if {pc_cond} }}}}:', f'{ind}  {key}: {pc_value}']
    if where == 'any':
        out += [f'{ind}${{{{ elseif parameters.drOnly }}}}:', f'{ind}  {key}: {value_of("cnc")}',
                f'{ind}${{{{ else }}}}:', f'{ind}  {key}: {value_of("wus")}']
    else:
        out += [f'{ind}${{{{ else }}}}:', f'{ind}  {key}: {value_of(where)}']
    return '\n'.join(out)


def _client_id(ind, where):
    # The sign-in step runs only on Linux (a pool), so there is no PC case:
    # just the region's identity.
    if where != 'any':
        return f'{ind}PIPELINE_CLIENT_ID: {POOLS[where][1]}'
    return '\n'.join([f'{ind}${{{{ if parameters.drOnly }}}}:', f'{ind}  PIPELINE_CLIENT_ID: {POOLS["cnc"][1]}',
                      f'{ind}${{{{ else }}}}:', f'{ind}  PIPELINE_CLIENT_ID: {POOLS["wus"][1]}'])


def pool_block(ind, where, pc_extra=''):
    if where == 'tier0':
        return f'{ind}pool:\n{ind}  name: "local-pc"'
    return f'{ind}pool:\n' + _if_pool(ind + '  ', where, 'name', '"local-pc"', lambda r: f'"{POOLS[r][0]}"', pc_extra)


def agent_setup(ind, where, login=True):
    """The first steps of every job that may run on a pool (Linux only -
    skipped on the PC, which has its own tools and is signed in as the
    owner): install the pinned toolchain, then sign in as the pool's
    managed identity, for the Azure CLI and for Terraform (ARM_USE_MSI)."""
    if where == 'tier0':
        return ''
    linux = "eq(variables['Agent.OS'], 'Linux')"
    steps = f'''{ind}- bash: bash scripts/toolchain/install-toolchain.sh
{ind}  displayName: "Install the pinned toolchain (pools only)"
{ind}  condition: and(succeeded(), {linux})
'''
    if login:
        steps += f'''{ind}- bash: |
{ind}    set -euo pipefail
{ind}    az login --identity --client-id "$PIPELINE_CLIENT_ID" --output none
{ind}    az account set --subscription "{SUBSCRIPTION_GUID}"
{ind}    tenant=$(az account show --query tenantId --output tsv)
{ind}    # Terraform (providers and state backend) signs in as the same
{ind}    # managed identity; these become environment variables of the
{ind}    # job's later steps.
{ind}    echo "##vso[task.setvariable variable=ARM_USE_MSI]true"
{ind}    echo "##vso[task.setvariable variable=ARM_CLIENT_ID]$PIPELINE_CLIENT_ID"
{ind}    echo "##vso[task.setvariable variable=ARM_SUBSCRIPTION_ID]{SUBSCRIPTION_GUID}"
{ind}    echo "##vso[task.setvariable variable=ARM_TENANT_ID]$tenant"
{ind}    echo "Signed in as the pipeline identity, client ID $PIPELINE_CLIENT_ID."
{ind}  displayName: "Sign in as the pipeline identity (pools only)"
{ind}  condition: and(succeeded(), {linux})
{ind}  env:
''' + _client_id(ind + '    ', where) + '\n'
    return steps


def toolchain_versions():
    """scripts/toolchain/versions.env: the pinned toolchain the pools install
    (stage 08d). The pipeline's terraformVersion and checkovVersion come
    from it too, so the PC and the pools can't drift apart."""
    import pathlib
    env = {}
    for line in (pathlib.Path('scripts/toolchain/versions.env').read_text(encoding='utf-8').splitlines()):
        line = line.strip()
        if line and not line.startswith('#'):
            k, v = line.split('=', 1)
            env[k] = v
    return env


VERSIONS = toolchain_versions()


# Every root: (run-parameter name, directory variable, state key, home).
ROOTS = [
    ('shared-state', 'sharedStateDir', 'bootstrap.tfstate', None),
    ('shared-subscription', 'sharedSubscriptionDir', 'shared-subscription.tfstate', None),
    ('shared-identity', 'sharedIdentityDir', 'shared-identity.tfstate', None),
    ('shared-cicd-wus', 'sharedCicdWusDir', 'shared-cicd-wus.tfstate', 'wus'),
    ('shared-cicd-cnc', 'sharedCicdCncDir', 'shared-cicd-cnc.tfstate', 'cnc'),
    ('shared-sqlalias', 'sharedSqlAliasDir', 'shared-sqlalias.tfstate', None),
    ('shared-wus', 'sharedWusDir', 'shared-wus.tfstate', 'wus'),
    ('dev', 'devDir', 'dev.tfstate', 'wus'),
    ('test', 'testDir', 'test.tfstate', 'wus'),
    ('prod', 'prodDir', 'prod.tfstate', 'wus'),
    ('shared-cnc', 'sharedCncDir', 'shared-cnc.tfstate', 'cnc'),
    ('prod-dr', 'prodDrDir', 'prod-dr.tfstate', 'cnc'),
]


UNLOCK_ON_PC = "in(parameters.unlockRoot, " + ', '.join(f"'{r}'" for r in TIER0_ROOTS) + ")"


def release_lock_stage():
    """Manual runs only, when the unlockRoot parameter names a root. A
    deployment job, so it waits for the production environment's approval;
    the lock ID reaches the script as an environment variable and must be a
    GUID, so nothing pasted into the parameter can run as a command."""
    steps = ''
    for name, dirvar, key, home in ROOTS:
        steps += f"""                  - ${{{{ if eq(parameters.unlockRoot, '{name}') }}}}:
                    - pwsh: |
                        {FAIL_FAST}
                        Set-Location "$({dirvar})"
{init_cmd(key, '                        ', home)}
                        terraform force-unlock -force $env:LOCK_ID
                      displayName: "Release the stale lock on {key}"
                      env:
                        LOCK_ID: ${{{{ parameters.unlockLockId }}}}
"""
    return f"""
  # ---------------------------------------------------------------------
  # Release a stale state lock (manual runs with unlockRoot set). Exists
  # in the run only then; every other stage starts after it.
  # ---------------------------------------------------------------------
  - ${{{{ if ne(parameters.unlockRoot, 'none') }}}}:
    - stage: ReleaseStaleLock
      displayName: "Release a stale state lock (${{{{ parameters.unlockRoot }}}})"
      dependsOn: []
      # Tier-0 roots' locks are released on the PC, as the owner.
{pool_block('      ', 'any', UNLOCK_ON_PC)}
      jobs:
        - deployment: ForceUnlock
          environment: production
          strategy:
            runOnce:
              deploy:
                steps:
                  - checkout: self
{agent_setup('                  ', 'any')}                  - pwsh: |
                      if ($env:LOCK_ID -notmatch '^[0-9a-f]{{8}}-[0-9a-f]{{4}}-[0-9a-f]{{4}}-[0-9a-f]{{4}}-[0-9a-f]{{12}}$') {{
                          Write-Host "##vso[task.logissue type=error]unlockLockId must be the lock ID (a GUID) from the 'Error acquiring the state lock' message."
                          exit 1
                      }}
                      Write-Host "Releasing lock $env:LOCK_ID on ${{{{ parameters.unlockRoot }}}}."
                    displayName: "Check the lock ID"
                    env:
                      LOCK_ID: ${{{{ parameters.unlockLockId }}}}
{steps.rstrip(chr(10))}
"""


def plan_script(dirvar, key, home, ind):
    """The body of every plan step: init, then `terraform plan
    -detailed-exitcode`, whose exit code says three things - 0: no changes,
    1: error, 2: changes. It sets the output variable plan.hasChanges
    (true/false) that the apply stage and the Drift Report read."""
    lines = [FAIL_FAST, f'Set-Location "$({dirvar})"', init_cmd(key, '', home)]
    lines += PLAN_EXIT_CODES.strip('\n').split('\n')
    return '\n'.join(ind + l if l else '' for l in lines)


# What every plan step runs after init (PowerShell 7, FAIL_FAST already
# on). The cmd.exe version it replaces was:
#     terraform plan -input=false -lock-timeout=15m -detailed-exitcode -out=tfplan
#     set rc=%ERRORLEVEL%
#     if "%rc%"=="1" exit /b 1
#     if "%rc%"=="2" (echo ##vso[task.setvariable variable=hasChanges;isOutput=true]true) else (echo ##vso[task.setvariable variable=hasChanges;isOutput=true]false)
#     exit /b 0
# In PowerShell 7, fail-fast is switched off for the plan line only (exit
# code 2 is an answer, not a failure) and straight back on, so any line
# added later still stops the step when it fails. Any code other than 0 or
# 2 is an error: a gate must never read "no changes" from a crash.
PLAN_EXIT_CODES = r'''
$PSNativeCommandUseErrorActionPreference = $false
terraform plan -input=false -lock-timeout=15m -detailed-exitcode -out=tfplan
$rc = $LASTEXITCODE
$PSNativeCommandUseErrorActionPreference = $true
if ($rc -notin 0, 2) { Write-Host "##vso[task.logissue type=error]terraform plan failed (exit code $rc)."; exit 1 }
$hasChanges = if ($rc -eq 2) { 'true' } else { 'false' }
Write-Host "##vso[task.setvariable variable=hasChanges;isOutput=true]$hasChanges"
exit 0
'''


def lock_check(dirvar, ind):
    """A step after `terraform plan`: does the saved plan delete (or replace)
    any resource lock - by a switch, a removed module, or a replaced
    resource? Sets locks.deletesLocks / locks.lockList for the apply stage's
    VerifyLockDeletion job. pwsh: plan JSON can exceed Windows PowerShell's
    2 MB ConvertFrom-Json limit."""
    return f'''
{ind}        - pwsh: |
{ind}            Set-Location "$({dirvar})"
{ind}            $json = terraform show -json -no-color tfplan
{ind}            if ($LASTEXITCODE -ne 0) {{ exit 1 }}
{ind}            $locks = @(($json | ConvertFrom-Json -Depth 100).resource_changes | Where-Object {{ $_.type -eq 'azurerm_management_lock' -and $_.change.actions -contains 'delete' }} | ForEach-Object {{ $_.address }})
{ind}            if ($locks.Count) {{
{ind}                Write-Host "##vso[task.logissue type=warning]This plan deletes resource locks: $($locks -join ', '). The apply waits for a manual verification."
{ind}                Write-Host "##vso[task.setvariable variable=deletesLocks;isOutput=true]true"
{ind}                Write-Host "##vso[task.setvariable variable=lockList;isOutput=true]$($locks -join ', ')"
{ind}            }} else {{
{ind}                Write-Host "This plan deletes no resource lock."
{ind}                Write-Host "##vso[task.setvariable variable=deletesLocks;isOutput=true]false"
{ind}            }}
{ind}          name: locks
{ind}          displayName: "Does this plan delete a resource lock?"
'''

def drift_list(dirvar, ind):
    """Nightly drift run only, and only when the plan has changes: name
    every resource the plan would change, and every resource Terraform saw
    changed outside Terraform (the plan's resource_drift), as warnings on
    the run. The Drift Report stage then fails the run."""
    return f'''
{ind}        - pwsh: |
{ind}            Set-Location "$({dirvar})"
{ind}            $plan = terraform show -json -no-color tfplan | ConvertFrom-Json -Depth 100
{ind}            if ($LASTEXITCODE -ne 0) {{ exit 1 }}
{ind}            foreach ($r in @($plan.resource_drift)) {{ if ($r) {{ Write-Host "##vso[task.logissue type=warning]Changed outside Terraform: $($r.address) ($($r.change.actions -join '/'))" }} }}
{ind}            foreach ($r in @($plan.resource_changes | Where-Object {{ $_.change.actions -notcontains 'no-op' -and $_.change.actions -notcontains 'read' }})) {{
{ind}                Write-Host "##vso[task.logissue type=warning]Plan would $($r.change.actions -join '/'): $($r.address)"
{ind}            }}
{ind}          condition: and(succeeded(), {SCHEDULE}, eq(variables['plan.hasChanges'], 'true'))
{ind}          displayName: "Drift: what differs from the code? (nightly run)"
'''

def plan_stage(sid, display, dirvar, key, depends, condition, env=None, ind='  ', home=None, secrets=False, groups=()):
    where = where_for(sid, home)
    # secrets=True: the plan gets placeholders, never the variable group
    # (GAP-SC-PR-SECRETS) - only apply stages, which run on main only,
    # link vg-iaclab-prod-secrets.
    groups = list(groups)
    if secrets:
        env = {**(env or {}), **SECRETS_ENV}
    envblock = ''
    if env:
        envblock = f'\n{ind}          env:\n' + ''.join(f'{ind}            {k}: {v}\n' for k, v in env.items())
        envblock = envblock.rstrip('\n')
    dep = '\n'.join(f'{ind}    - {d}' for d in depends)
    return f'''{ind}- stage: Plan{sid}
{ind}  displayName: "Plan {display} (dry run)"
{ind}  dependsOn:
{dep}
{ind}  condition: {condition}{stage_groups(ind, groups)}
{pool_block(ind + '  ', where)}
{ind}  jobs:
{ind}    - job: TerraformPlan
{ind}      steps:
{agent_setup(ind + '        ', where)}{(secrets_placeholders(ind + '        ') + chr(10)) if secrets else ''}{ind}        - pwsh: |
{plan_script(dirvar, key, home, ind + '            ')}
{ind}          name: plan
{ind}          displayName: "terraform init + plan ({display.lower()})"{envblock}
{lock_check(dirvar, ind)}{drift_list(dirvar, ind)}
{ind}        - publish: "$({dirvar})/tfplan"
{ind}          artifact: tfplan-{sid}
'''

# ---- Write-once archives (owner, 2026-10-16): after every apply, a copy
# ---- of that root's state goes to its region's archive
# ---- (terraform/modules/archive), where it can't be changed or deleted
# ---- for 365 days - a version of state out of reach of anyone holding
# ---- Owner (GAP-CP-IMMUTABLE-BACKUP). Same region as the state's home:
# ---- West US and Canada Central chains to their own archive, the
# ---- region-less roots (home None, North Central US state) to North
# ---- Central US's.
ARCHIVES = {'wus': 'stiaclabarchivewus', 'cnc': 'stiaclabarchivecnc', None: 'stiaclabarchivencus'}


def state_copy(dirvar, key, home, ind):
    """A step after terraform apply: `terraform state pull`, then upload
    to <archive>/tfstate-archive/<root>/<run>-attempt<n>.tfstate. The
    writer's role (role-iaclab-state-archive-writer, tier 0) can create
    files only - no read, no delete. A failed copy never fails the
    deploy (the apply already happened): it marks the run "succeeded with
    issues" and names the archive, so a missing copy is visible."""
    # Dev and test: no copy - they hold no audit evidence and are rebuilt
    # from code (owner, 2026-10-16: the archives serve production and
    # shared resources only).
    if key in ('dev.tfstate', 'test.tfstate'):
        return ''
    sa = ARCHIVES[home]
    root = key.removesuffix('.tfstate')
    return f'''{ind}- pwsh: |
{ind}    Set-Location "$({dirvar})"
{ind}    # Holds the same data as state (no secret values: they are
{ind}    # write-only), so it lives only in this job's temp folder.
{ind}    $file = Join-Path "$(Agent.TempDirectory)" "state-copy.tfstate"
{ind}    $name = "{root}/$(Build.BuildNumber)-attempt$(System.JobAttempt).tfstate"
{ind}    try {{
{ind}        terraform state pull | Set-Content -Path $file -Encoding utf8NoBOM
{ind}        if ($LASTEXITCODE) {{ throw "terraform state pull failed" }}
{ind}        # A role granted moments ago (tier 0, same run) can take a few
{ind}        # minutes to reach storage: try three times, a minute apart.
{ind}        foreach ($try in 1..3) {{
{ind}            az storage blob upload --auth-mode login --account-name {sa} --container-name tfstate-archive --name $name --file $file --no-progress --only-show-errors
{ind}            if (-not $LASTEXITCODE) {{ break }}
{ind}            if ($try -lt 3) {{ Start-Sleep -Seconds 60 }}
{ind}        }}
{ind}        if ($LASTEXITCODE) {{ throw "upload to {sa} failed" }}
{ind}        Write-Host "State copied to {sa}/tfstate-archive/$name (write-once, 365 days)."
{ind}    }} catch {{
{ind}        Write-Host "##vso[task.logissue type=warning]State copy to the write-once archive {sa} failed: $_. The apply itself succeeded; this run's state version is missing from the archive."
{ind}        Write-Host "##vso[task.complete result=SucceededWithIssues;]"
{ind}    }} finally {{
{ind}        Remove-Item $file -ErrorAction SilentlyContinue
{ind}    }}
{ind}    # The task fails on the last native command's exit code: a failed
{ind}    # upload must not fail a stage whose apply already succeeded
{ind}    # (#20261017.1: it did, and stopped the West US chain).
{ind}    exit 0
{ind}  displayName: "Copy state to the write-once archive ({sa})"'''


# ---- State in three regions (ADR-0013, owner 2026-10-17): after every
# ---- apply, the pipeline copies the state file from its home account to
# ---- the same container in the other two state accounts. This replaced
# ---- Azure object replication, whose constant polling of each account's
# ---- change feed cost about $60 a month for files that change a few times
# ---- a day. Each home: (account, container, region code in regions-down.txt).
STATE_HOMES = {
    None: ('stiaclabtfstated4zp8b', 'tfstate', 'ncus'),
    'wus': ('stiaclabtfstatewus', 'tfstate-wus', 'wus'),
    'cnc': ('stiaclabtfstatecnc', 'tfstate-cnc', 'cnc'),
}


def state_replicate(key, home, ind):
    """A step after every apply: download the state file from its home and
    upload it, byte for byte, to the same container in the other two state
    accounts, so the nightly check can compare hashes. Runs after a FAILED
    apply too - Terraform may already have written part of the state. Tier-0
    roots run on the owner's PC, signed in as the owner, whose tier-0 state
    role covers their paths; every other root runs as the pipeline identity.
    A missed copy (that region down, say) is a warning, never a failed
    stage: the next apply copies again, and the nightly check names any
    replica that differs from its home."""
    sa, container, _ = STATE_HOMES[home]
    others = [a for h, (a, _, _) in STATE_HOMES.items() if h != home]
    targets = ', '.join(f"'{a}'" for a in others)
    return f'''{ind}- pwsh: |
{ind}    $file = Join-Path "$(Agent.TempDirectory)" "state-replica.tfstate"
{ind}    $missed = @()
{ind}    try {{
{ind}        az storage blob download --auth-mode login --account-name {sa} --container-name {container} --name "{key}" --file $file --overwrite --no-progress --only-show-errors | Out-Null
{ind}        if ($LASTEXITCODE) {{ throw "download from its home {sa}/{container} failed" }}
{ind}        foreach ($target in @({targets})) {{
{ind}            az storage blob upload --auth-mode login --account-name $target --container-name {container} --name "{key}" --file $file --overwrite --no-progress --only-show-errors | Out-Null
{ind}            if ($LASTEXITCODE) {{ $missed += $target }} else {{ Write-Host "State copied to $target/{container}/{key}." }}
{ind}        }}
{ind}    }} catch {{
{ind}        Write-Host "$_"
{ind}        $missed = @({targets})
{ind}    }} finally {{
{ind}        Remove-Item $file -ErrorAction SilentlyContinue
{ind}    }}
{ind}    if ($missed) {{
{ind}        Write-Host "##vso[task.logissue type=warning]State {key} was not copied to: $($missed -join ', '). Its home {sa} is current; the next apply copies it again, and the nightly check names any replica that differs."
{ind}        Write-Host "##vso[task.complete result=SucceededWithIssues;]"
{ind}    }}
{ind}    # Never fail the stage on a missed copy (see #20261017.1).
{ind}    exit 0
{ind}  displayName: "Copy state to the other two regions"
{ind}  condition: succeededOrFailed()'''


def apply_stage(sid, display, dirvar, key, environment, gate_note, env=None, ind='  ', post_steps='', home=None, secrets=False, groups=(), wait_for=None):
    where = where_for(sid, home)
    # wait_for: another stage this apply must follow when it ran (the agent
    # image build, stage 08e) - succeeded or skipped, never failed.
    deps = f'Plan{sid}' if not wait_for else ''.join(f'\n{ind}    - {d}' for d in (f'Plan{sid}', wait_for))
    waits = f", in(dependencies.{wait_for}.result, 'Succeeded', 'Skipped')" if wait_for else ''
    groups = list(groups) + ([SECRETS_GROUP] if secrets else [])
    if secrets:
        env = {**(env or {}), **SECRETS_ENV}
        post_steps = secrets_drift(dirvar, ind + '              ') + post_steps
    envblock = ''
    if env:
        envblock = f'\n{ind}                env:\n' + ''.join(f'{ind}                  {k}: {v}\n' for k, v in env.items())
        envblock = envblock.rstrip('\n')
    return f'''{ind}- stage: Apply{sid}
{ind}  displayName: "Apply {display} ({gate_note})"
{ind}  dependsOn: {deps}
{ind}  # Real merges only (never a PR dry run or the nightly drift run), and
{ind}  # only when the plan has something to change.
{ind}  # succeeded('Plan{sid}'), NOT a bare succeeded(): with no arguments it
{ind}  # checks EVERY earlier stage in the dependency graph, and an earlier
{ind}  # apply that skipped itself (nothing to change) counts as not
{ind}  # succeeded - which silently skipped this apply in build 55.
{ind}  condition: and(succeeded('Plan{sid}'), {DEPLOY}, eq(dependencies.Plan{sid}.outputs['TerraformPlan.plan.hasChanges'], 'true'){waits}){stage_groups(ind, groups)}
{pool_block(ind + '  ', where)}
{ind}  jobs:
{ind}    # Owner's rule: deleting a resource lock needs a manual verification,
{ind}    # in every environment (even dev/test, which otherwise apply
{ind}    # automatically). Runs only when this stage's own plan deletes one.
{ind}    - job: VerifyLockDeletion
{ind}      displayName: "Manual verification: this plan deletes resource locks"
{ind}      pool: server
{ind}      timeoutInMinutes: 4320
{ind}      condition: eq(stageDependencies.Plan{sid}.TerraformPlan.outputs['locks.deletesLocks'], 'true')
{ind}      variables:
{ind}        lockList: $[ stageDependencies.Plan{sid}.TerraformPlan.outputs['locks.lockList'] ]
{ind}      steps:
{ind}        - task: ManualValidation@1
{ind}          timeoutInMinutes: 4320
{ind}          inputs:
{ind}            notifyUsers: '{NOTIFY}'
{ind}            instructions: "The {display} plan deletes these resource locks: $(lockList). Resume only if that is intended (the lock switch storage_delete_locks was turned off for a replacement, disaster-recovery step or teardown); otherwise Reject, and nothing is applied."
{ind}            onTimeout: reject

{ind}    - deployment: TerraformApply
{ind}      dependsOn: VerifyLockDeletion
{ind}      condition: and(not(canceled()), in(dependencies.VerifyLockDeletion.result, 'Succeeded', 'Skipped'))
{ind}      environment: {environment}
{ind}      strategy:
{ind}        runOnce:
{ind}          deploy:
{ind}            steps:
{ind}              # A deployment job doesn't check out the repository by
{ind}              # default, and a pool may hand this job a fresh VM: the
{ind}              # Terraform code must be the commit that was planned.
{ind}              - checkout: self
{agent_setup(ind + '              ', where)}{ind}              - download: current
{ind}                artifact: tfplan-{sid}
{(secrets_gather(ind + '              ') + chr(10)) if secrets else ''}{ind}              - pwsh: |
{ind}                  {FAIL_FAST}
{ind}                  Set-Location "$({dirvar})"
{init_cmd(key, ind + '                  ', home)}
{ind}                  terraform apply -input=false -lock-timeout=15m "$(Pipeline.Workspace)/tfplan-{sid}/tfplan"
{ind}                displayName: "terraform apply ({display.lower()}, from saved plan)"{envblock}
{state_copy(dirvar, key, home, ind + '              ')}
{state_replicate(key, home, ind + '              ')}
''' + post_steps

def after(prev):
    """Condition for the next plan in a chain: the previous plan succeeded
    and its apply either succeeded or had nothing to do. Never on a PR -
    a PR's dry run stops at the first plan of each chain."""
    return (f"and(succeeded('Plan{prev}'), in(dependencies.Apply{prev}.result, 'Succeeded', 'Skipped'), {NOT_PR})")

def first(flagname, shared_sid):
    return (f"and(succeeded('Plan{shared_sid}'), in(dependencies.Apply{shared_sid}.result, 'Succeeded', 'Skipped'))")

# ---- Owner contact details (owner, 2026-10-08): kept out of the repo in
# ---- the Azure DevOps variable group below, as SECRET variables, and
# ---- linked only to the Shared Subscription stages. Secret variables
# ---- never reach a step unless mapped into env: by name; Terraform reads
# ---- them as sensitive TF_VAR_* inputs, so plans show (sensitive value).
CONTACTS_GROUP = 'vg-iaclab-contacts'
# The public edition's leak check (showcase S-2, AC-22): every published
# file is compared with the contacts group's secret values, never printed.
# Validate, Publish Evidence and the nightly posture (S-4c) all run it.
LEAK_ENV = '''            env:
              PUBLIC_CHECK_ADMIN_IP: $(ADMIN_IP_ADDRESS)
              PUBLIC_CHECK_AUDITOR_IPS: $(AUDITOR_IP_ADDRESSES)
              PUBLIC_CHECK_EMAILS: $(OWNER_ALERT_EMAILS)
              PUBLIC_CHECK_PHONE: $(SECURITY_CONTACT_PHONE)
'''
# Stage 08c (owner, 2026-10-10): the environment stages read only
# ADMIN_IP_ADDRESS from the group - the owner's IP for the SQL firewall
# ("none" = no rule) - instead of looking up the agent's own address.
# Stage 08f (owner, 2026-10-12): the shared state, West US and Canada
# Central stages too - every storage account and Key Vault firewall admits
# the owner's PC (tier 0 runs there) beside the two agent subnets.
ADMIN_ENV = {'TF_VAR_admin_ip_address': '$(ADMIN_IP_ADDRESS)'}
# Stage 08f PR 5 (owner, 2026-10-13): external auditors' addresses, for the
# evidence accounts' firewall only - so only the Shared West US and Canada
# Central stages map them. A missing secret arrives as the literal
# $(AUDITOR_IP_ADDRESSES), which the evidence module reads as none.
SHARED_REGION_ENV = {**ADMIN_ENV, 'TF_VAR_auditor_ip_addresses': '$(AUDITOR_IP_ADDRESSES)'}
CONTACTS_ENV = {
    'TF_VAR_owner_alert_emails': '$(OWNER_ALERT_EMAILS)',
    'TF_VAR_security_contact_phone': '$(SECURITY_CONTACT_PHONE)',
}

# ---- R2, DR parity for application secrets (owner, 2026-10-04): every
# ---- secret is entered once, in the Azure DevOps variable group below,
# ---- and written to BOTH prod vaults (West US and Canada Central), so the
# ---- DR region never resumes with a secret missing. Only the prod and
# ---- prod-dr stages link the group: dev and test never see prod secrets.
SECRETS_GROUP = 'vg-iaclab-prod-secrets'
SECRETS_FILE = 'terraform/environments/prod-secrets.json'
SECRETS_ENV = {'TF_VAR_prod_secret_values': '$(prodSecretValues)'}


def secret_var(name):
    # payments-api-key -> SECRET_PAYMENTS_API_KEY (the Library variable).
    return 'SECRET_' + name.upper().replace('-', '_')


def secret_env(name):
    # The environment variable the gather step reads it from. It must NOT
    # start with SECRET_: the task library inside the PowerShell task
    # treats every SECRET_* environment variable as its own, takes it and
    # deletes it before pwsh starts, so the script saw nothing (builds 133,
    # 135, 140 - the value was there all along).
    return 'PRODSECRET_' + name.upper().replace('-', '_')


def declared_secrets():
    import json, pathlib
    return sorted(json.loads((pathlib.Path(__file__).resolve().parent.parent / SECRETS_FILE)
                             .read_text(encoding='utf-8'))['secrets'])


def stage_groups(ind, groups):
    # Stage-level variables: a group's values exist only in the stages
    # that link it (least privilege - dev and test never see them).
    if not groups:
        return ''
    return f'\n{ind}  variables:' + ''.join(f'\n{ind}    - group: {g}' for g in groups)


def secrets_gather(ind):
    # Secret variables never reach a script unless mapped into env: by
    # name, so this mapping is generated from prod-secrets.json (and
    # --check fails if the file changes without regenerating). An
    # undefined variable arrives as the literal text $(NAME), so that
    # counts as missing too. The result is one JSON object, set as a
    # SECRET pipeline variable (masked in every log) for Terraform's
    # ephemeral input TF_VAR_prod_secret_values.
    envmap = ''.join(f'{ind}    {secret_env(n)}: $({secret_var(n)})\n' for n in declared_secrets())
    envblock = (f'{ind}  env:\n' + envmap) if envmap else ''
    return (f'''{ind}- pwsh: |
{ind}    $file = Join-Path "$(System.DefaultWorkingDirectory)" "{SECRETS_FILE}"
{ind}    $names = @((Get-Content -Raw $file | ConvertFrom-Json).secrets.PSObject.Properties | ForEach-Object Name)
{ind}    $values = [ordered]@{{}}
{ind}    $missing = @()
{ind}    foreach ($n in $names) {{
{ind}        $var = 'SECRET_' + $n.ToUpper().Replace('-', '_')
{ind}        $v = [Environment]::GetEnvironmentVariable('PROD' + $var)
{ind}        # Say WHY it's unusable (never the value itself). On Windows an
{ind}        # empty value REMOVES the environment variable, so "not set" here
{ind}        # means the group's value is empty; an unknown variable instead
{ind}        # arrives as the literal $(NAME).
{ind}        if ($null -eq $v) {{ $missing += "$n ($var is empty in the group - unlock it, type the value, lock it, Save)" }}
{ind}        elseif ($v -eq ('$' + '(' + $var + ')')) {{ $missing += "$n ($var unresolved: not found in the group, or the group isn't linked to this stage)" }}
{ind}        elseif ($v.Trim() -eq '') {{ $missing += "$n ($var is empty)" }}
{ind}        else {{ $values[$n] = $v }}
{ind}    }}
{ind}    if ($missing.Count) {{
{ind}        Write-Host "##vso[task.logissue type=error]Declared in {SECRETS_FILE} but no value in the variable group {SECRETS_GROUP}: $($missing -join ', '). Add each as a SECRET variable (Pipelines -> Library), then re-run."
{ind}        exit 1
{ind}    }}
{ind}    $json = if ($values.Count) {{ $values | ConvertTo-Json -Compress }} else {{ '{{}}' }}
{ind}    Write-Host "##vso[task.setvariable variable=prodSecretValues;issecret=true]$json"
{ind}    Write-Host "$($names.Count) declared secret(s) ready for Terraform: $($names -join ', ')"
{ind}  displayName: "Gather declared secrets from {SECRETS_GROUP} (R2)"
''' + envblock).rstrip('\n')


def secrets_placeholders(ind):
    # Plans never receive secret values (owner, 2026-10-16; closes
    # GAP-SC-PR-SECRETS). Every declared secret is written with value_wo
    # from an EPHEMERAL input: it is in neither the state nor the saved
    # plan, and the apply supplies it again - so a plan needs only the
    # names, and plans with a placeholder per declared name. A pull
    # request's dry run therefore has nothing to print, even if it edits
    # this pipeline: the variable group is linked to apply stages only,
    # and its Azure DevOps "Branch control" check admits refs/heads/main
    # only. The apply stage's gather step still fails on a missing value.
    return f'''{ind}- pwsh: |
{ind}    $file = Join-Path "$(System.DefaultWorkingDirectory)" "{SECRETS_FILE}"
{ind}    $names = @((Get-Content -Raw $file | ConvertFrom-Json).secrets.PSObject.Properties | ForEach-Object Name)
{ind}    $values = [ordered]@{{}}
{ind}    foreach ($n in $names) {{ $values[$n] = 'placeholder-plans-never-see-secret-values' }}
{ind}    $json = if ($values.Count) {{ $values | ConvertTo-Json -Compress }} else {{ '{{}}' }}
{ind}    Write-Host "##vso[task.setvariable variable=prodSecretValues]$json"
{ind}    Write-Host "$($names.Count) declared secret(s) planned with placeholders; values are supplied only at apply, on main: $($names -join ', ')"
{ind}  displayName: "Declared secrets: placeholders only (plans never see secret values)"'''


def secrets_drift(dirvar, ind):
    # After an apply: any secret in the vault that is neither declared nor
    # written by Terraform's own modules (the database module's connection
    # string) was added by hand - and the other region's vault won't have
    # it. A warning, not a failure (owner's choice): it must not block a
    # deploy, but it is visible on every run until declared or removed.
    return f'''
{ind}- pwsh: |
{ind}    Set-Location "$({dirvar})"
{ind}    $vault = terraform output -raw key_vault_name 2>$null
{ind}    if ($LASTEXITCODE -ne 0 -or -not $vault) {{
{ind}        # vault_enabled = false (PR 3: the vault is being recreated).
{ind}        Write-Host "No Key Vault in this environment right now: nothing to check."
{ind}        exit 0
{ind}    }}
{ind}    $file = Join-Path "$(System.DefaultWorkingDirectory)" "{SECRETS_FILE}"
{ind}    $known = @((Get-Content -Raw $file | ConvertFrom-Json).secrets.PSObject.Properties | ForEach-Object Name) + @('sql-connection-string')
{ind}    $inVault = @(az keyvault secret list --vault-name $vault --query "[].name" -o tsv)
{ind}    if ($LASTEXITCODE -ne 0) {{ Write-Host "##vso[task.logissue type=warning]Could not list the secrets in $vault."; exit 0 }}
{ind}    $extra = @($inVault | Where-Object {{ $_ -and $_ -notin $known }})
{ind}    if ($extra.Count) {{
{ind}        Write-Host "##vso[task.logissue type=warning]$vault holds secrets not declared in {SECRETS_FILE}: $($extra -join ', '). The other region's vault won't have them in a failover. Declare them (and add their values to {SECRETS_GROUP}), or remove them."
{ind}    }} else {{
{ind}        Write-Host "${{vault}}: every secret is declared in {SECRETS_FILE} or written by Terraform."
{ind}    }}
{ind}  displayName: "Does the vault hold any undeclared secret? (R2)"'''

# Who the lock-removal verifications notify: the project's team (a group,
# so no one's email address is written into the repository).
NOTIFY = r'[dw-azure-iac]\dw-azure-iac Team'


# ---- Post-apply checks (stage 06c). They read the root's outputs after
# ---- the apply, so they know which switch is on; each is a no-op when
# ---- its switch is off. Indented for a deployment job's steps list.
LOGIN = "$(System.DefaultWorkingDirectory)/terraform/scripts/test-sql-login.ps1"

PROD_DR_CHECK = """
                # Stage 06c: in "drill" or "failover" mode, prove the restored
                # database is usable - an Entra ID login with full certificate
                # checking - not just that Terraform created it.
                - pwsh: |
                    Set-Location "$(prodDrDir)"
                    $mode = terraform output -raw dr_mode
                    switch ($mode) {
                        'drill'    { $address = terraform output -raw drill_alias_fqdn }
                        'failover' { $address = terraform output -raw sql_server_fqdn }
                        default    { Write-Host "dr_mode is '$mode' - no restored database to check."; exit 0 }
                    }
                    & "LOGIN" -Address $address -Database (terraform output -raw sql_database_name) -ExpectedServer (terraform output -raw sql_server_name)
                    exit $LASTEXITCODE
                  displayName: "Check the restored database is usable (drill / failover only)"
""".replace('LOGIN', LOGIN)

PROD_CHECK = """
                # Stage 06c: during a failback drill, prove the database rebuilt
                # from the Disaster Recovery copy is usable.
                - pwsh: |
                    Set-Location "$(prodDir)"
                    $drill = terraform output -raw failback_drill
                    if ($drill -eq 'off') { Write-Host "failback_drill is off - nothing to check."; exit 0 }
                    & "LOGIN" -Address (terraform output -raw sql_server_fqdn) -Database (terraform output -raw failback_drill_database_name) -ExpectedServer (terraform output -raw sql_server_name)
                    exit $LASTEXITCODE
                  displayName: "Check the failback drill's database is usable (failback drill only)"
""".replace('LOGIN', LOGIN)

ALIAS_CHECK = """
                # Stage 06c: prove the alias really points where the switch says.
                # DNS only - after a failover the restored database may still be
                # an hour away, so a login can't be the test here. The records
                # have a 10-second lifetime; allow 5 minutes. Asks Google's
                # public resolver through its DNS-over-HTTPS JSON interface
                # (stage 08d: Resolve-DnsName exists only on Windows), so the
                # answer never comes from the agent's own DNS cache.
                - pwsh: |
                    Set-Location "$(sharedSqlAliasDir)"
                    $target = (terraform output -raw prod_alias_target_server) + '.database.windows.net'
                    $alias = 'sqlalias-iaclab-prod.database.windows.net'
                    $deadline = (Get-Date).AddMinutes(5)
                    while ($true) {
                        # Answer type 5 = CNAME; each name ends with a dot.
                        $answer = try { (Invoke-RestMethod -Uri "https://dns.google/resolve?name=$alias&type=A" -TimeoutSec 20).Answer } catch { @() }
                        $chain = @($answer | Where-Object { $_.type -eq 5 } | ForEach-Object { $_.data.TrimEnd('.') })
                        if ($chain -contains $target) { Write-Host "OK: $alias -> $target"; exit 0 }
                        if ((Get-Date) -gt $deadline) {
                            Write-Host "##vso[task.logissue type=error]$alias does not point at $target (DNS says: $($chain -join ' -> '))."
                            exit 1
                        }
                        Write-Host "Not yet ($($chain -join ' -> ')); retrying in 20 seconds."
                        Start-Sleep -Seconds 20
                    }
                  displayName: "Check where prod's alias points"
"""

HEADER = r'''# GENERATED by scripts/generate-pipeline.py - do not edit this file by hand.
# Change the script, run it, and commit both; the Validate stage fails if
# they disagree.
#
# See docs/01-cicd-setup.md for the full setup runbook and reasoning, and
# docs/02-break-glass.md for what to do when a region or Azure DevOps is
# down.
#
# Every change to the environment goes through a pull request (PR) and
# this pipeline - nothing is changed by hand.
#
# THE SHAPE: independent chains, one per failure domain, so that ANY
# single region being down never blocks changes anywhere else:
#
#   Shared state         Plan -> Apply           (terraform/shared/state: spans all 3 regions)
#   Shared subscription  Plan -> Apply           (terraform/shared/subscription: no region)
#   Shared identity      Plan -> Apply           (terraform/shared/identity: no region; TIER 0 -
#                                                 the pipeline identities' permissions; runs
#                                                 only on the owner's PC agent, as the owner)
#   Shared CI/CD West US Plan -> Apply           (terraform/shared/cicd-wus, and cicd-cnc in
#   Shared CI/CD Canada Central                   the Canada Central section: TIER 0 - each
#                                                 region's pool and pipeline identity; PC only)
#   West US              shared/wus -> dev -> test -> prod
#   Canada Central (DR)  shared/cnc -> prod-dr   (prod-dr also waits for test,
#                                                 when the West US chain ran)
#   SQL alias            Plan -> Apply           (terraform/shared/sqlalias: which
#                                                 server prod's fixed database
#                                                 address points at; no region)
#
# DETECT CHANGES decides which chains run: it compares this commit with
# the one before it (for a PR, the PR's merge commit with main) and sets
# a flag per chain. A change under terraform/modules/ or to this file
# runs both regional chains; a change only under
# terraform/environments/prod-dr/ runs only the Canada Central chain -
# which is what lets the DR copy be changed through an ordinary PR while
# West US is down. Manual runs have two switches: runAll (every chain)
# and drOnly (only Canada Central and the SQL alias, for a West US
# outage). And regions-down.txt, changed by PR, leaves out the chains of
# any region declared down - in every run, PR dry runs included - so a
# module or pipeline change still passes the normal branch policy during
# an outage.
#
# Promotion: a merge walks the SAME commit through each chain in order,
# Plan then Apply, so what reaches prod is exactly what was applied to
# test. Every Apply runs only when its plan has changes (terraform plan
# -detailed-exitcode: 0 = nothing to do, 2 = changes, 1 = error), so
# merges that don't touch an environment don't ask for its approval.
# Approvals come from the Azure DevOps Environments: `production` (every
# shared root, prod, prod-dr) has an approval check; `dev` and `test`
# don't.
#
# A PR's dry run: Validate, Detect Changes, and the FIRST plan(s) of each
# chain the PR touches - never an apply.
#
# RESOURCE LOCKS (owner's rule, 2026-09-30): removing a delete lock always
# needs a manual verification, twice over. A PR whose diff turns a lock
# switch (storage_delete_locks) off or deletes lock code pauses at
# VerifyLockRemoval until the owner resumes or rejects it. And every plan
# checks whether it deletes a lock for ANY reason (a switch, a removed
# module, a replaced resource); if so, that environment's apply waits at
# VerifyLockDeletion - even dev/test, which otherwise apply automatically.
# Both are agentless Manual Validation steps (pool: server).
#
# Every step with logic is PowerShell 7 (`pwsh:`), which runs the same on
# the owner's Windows PC and on Linux agents (stage 08d); only one-line
# `script:` calls (python ...) remain. The PC agent must be started with
# run-clean.cmd - see docs/01-cicd-setup.md.

# Only changes that can affect what gets deployed - or the compliance
# evidence published about it - start a run: Terraform code (.tf),
# provider lock files, scripts Terraform runs (.ps1), the registers and
# secret lists Terraform reads (.json: *-matters.json, prod-secrets.json),
# the review app (app/, stage 07), the pipeline's scripts (scripts/), this
# pipeline definition, the compliance catalog and documents (compliance/),
# the runbooks the evidence links to (docs/), and the brand the evidence
# site is styled with (brand/). A docs-only change runs Validate (which
# rebuilds the evidence) but no Terraform chain. The pull-request branch
# policy's path filter matches this list (docs/01-cicd-setup.md; app/ and
# scripts/ were missing from both until 2026-10-25).
# Include-only on purpose - Azure DevOps
# doesn't reliably let a wildcard exclude carve files back out of an
# overlapping include (PRs #4 and #5 taught us that).
trigger:
  branches:
    include:
      - main
  paths:
    include:
      - terraform/**/*.tf
      - terraform/**/.terraform.lock.hcl
      - terraform/**/*.ps1
      - terraform/**/*.json
      - app/**
      - azure-pipelines.yml
      - compliance/**
      - brand/**
      - docs/**
      - scripts/**

# NO SCHEDULE (wind-down W-1, ADR-0016; owner 2026-10-29). Nightly drift
# detection (roadmap C4, owner 2026-10-06) ran every night at 07:00 UTC
# from 2026-10-06 to 2026-10-29: it planned every chain, applied nothing,
# and failed on any drift. It ended to save the $100 credit (about $4 to
# $5 a month in agent time). The scheduled-only jobs below (Report,
# Replicas, Holds, Disposed, Policy, SqlFirewall, PublicPosture) are kept
# but dormant: they run only when Build.Reason is Schedule. Restoring it is
# this block again (GAP-CA-NIGHTLY):
#   schedules:
#     - cron: "0 7 * * *"
#       displayName: "Nightly drift detection (plans only, never applies)"
#       branches:
#         include:
#           - main
#       always: true

# No `pr:` block on purpose: YAML pr: triggers only work for GitHub and
# Bitbucket. PR dry runs come from a build-validation branch policy on
# main (docs/01-cicd-setup.md Step 9), path filter
# /terraform/*;/azure-pipelines.yml;/compliance/*;/docs/*.

# Every `terraform init` uses -reconfigure (the agent keeps .terraform
# folders between runs; -reconfigure accepts changed backend settings
# without moving any state). The state location comes from variables:
# the West US and Canada Central chains use stateWus* / stateCnc* below
# (their own regions), the region-less roots the TFSTATE_RG / TFSTATE_SA
# pipeline variables (North Central US). No single-region outage needs
# either changed; only losing a region for good does
# (docs/02-break-glass.md).

parameters:
  # West US outage: run only Validate, Detect Changes, the Canada
  # Central chain (shared/cnc, prod-dr) and the SQL alias chain. Every
  # West US stage is left out of the run entirely.
  # Break-glass (stage 08d): run every stage on the owner's PC agent
  # (local-pc), signed in as the owner - for when neither Managed DevOps
  # Pool can run (both regions' pools broken, quota gone, or a firewall
  # rule that shuts them out - the PC is admitted by ADMIN_IP_ADDRESS).
  # Since stage 08f the Disaster Recovery drills' SQL checks run on the
  # pools: each region's SQL server admits its own region's agent subnet.
  # Tier 0 always runs on the PC.
  - name: runOnPc
    displayName: "Break-glass: run every stage on the owner's PC agent"
    type: boolean
    default: false
  - name: drOnly
    displayName: "DR only: Canada Central + SQL alias chains (West US outage)"
    type: boolean
    default: false
  # Run every chain regardless of what changed (e.g. to re-check
  # everything after an outage). Ignored when drOnly is ticked.
  - name: runAll
    displayName: "Run all chains, whatever changed"
    type: boolean
    default: false
  # Release a STALE Terraform state lock: one left behind by a run that was
  # canceled or crashed mid-plan (build 136, 2026-10-05). Every other run
  # then fails with "Error acquiring the state lock" for that root. Pick
  # the root and paste the lock ID from that error; the release waits for
  # the owner's approval (production environment) and runs before any
  # other stage. See docs/01-cicd-setup.md, "Troubleshooting: Error
  # acquiring the state lock".
  - name: unlockRoot
    displayName: "Release a stale state lock - root (none = don't)"
    type: string
    default: none
    values:
      - none
      - shared-state
      - shared-subscription
      - shared-identity
      - shared-cicd-wus
      - shared-cicd-cnc
      - shared-sqlalias
      - shared-wus
      - dev
      - test
      - prod
      - shared-cnc
      - prod-dr
  - name: unlockLockId
    displayName: "Release a stale state lock - lock ID (from the error)"
    type: string
    default: "-"

variables:
  # The ONE Terraform version this project runs. Validate fails if the
  # agent's terraform is anything else. Both versions come from
  # scripts/toolchain/versions.env (stage 08d), which the pools install from
  # (pinned, SHA-256 checked); on the PC: winget upgrade Hashicorp.Terraform.
  # To upgrade: a PR changing versions.env (and its hashes), then the PC.
  terraformVersion: "''' + VERSIONS['TERRAFORM_VERSION'] + r'''"
  # The ONE Checkov version the IaC security scan runs (roadmap C4, owner
  # 2026-10-06): pinned, from PyPI, chosen at least a week after release.
  # Pools install it hash-locked (scripts/toolchain/requirements-checkov.txt).
  checkovVersion: "''' + VERSIONS['CHECKOV_VERSION'] + r'''"
  moduleDir: "terraform/modules"
  sharedStateDir: "terraform/shared/state"
  sharedSubscriptionDir: "terraform/shared/subscription"
  sharedIdentityDir: "terraform/shared/identity"
  sharedCicdWusDir: "terraform/shared/cicd-wus"
  sharedCicdCncDir: "terraform/shared/cicd-cnc"
  sharedWusDir: "terraform/shared/wus"
  sharedCncDir: "terraform/shared/cnc"
  sharedSqlAliasDir: "terraform/shared/sqlalias"
  devDir: "terraform/environments/dev"
  testDir: "terraform/environments/test"
  prodDir: "terraform/environments/prod"
  prodDrDir: "terraform/environments/prod-dr"
  # R1: each regional chain keeps its state in its own region, so an
  # outage only blocks Terraform for resources that are down anyway. The
  # region-less roots (shared/state, subscription, sqlalias) use the
  # TFSTATE_RG / TFSTATE_SA pipeline variables (North Central US).
  # Moving a home - e.g. after losing a region for good - is a PR here.
  stateWusRg: "rg-iaclab-tfstate-wus"
  stateWusSa: "stiaclabtfstatewus"
  stateWusContainer: "tfstate-wus"
  stateCncRg: "rg-iaclab-tfstate-cnc"
  stateCncSa: "stiaclabtfstatecnc"
  stateCncContainer: "tfstate-cnc"

stages:
  # ---------------------------------------------------------------------
  # Validate: the agent's Terraform version, then syntax and internal
  # consistency only, no Azure credentials, every root - so it passes even
  # while a region is down. Every plan waits for it, so a version
  # mismatch stops the run before anything touches Azure. Runs on West
  # US's pool (Canada Central's on a DR-only run), without signing in.
  # ---------------------------------------------------------------------
  - stage: Validate
    displayName: "Validate (fmt + validate, no Azure credentials)"
''' + pool_block('    ', 'any') + r'''
    jobs:
      - job: ValidateTerraform
        steps:
''' + agent_setup('          ', 'any', login=False) + r'''          # A newer terraform.exe writes its version into every state file it
          # applies, and older versions may then refuse that state - so the
          # version only changes on purpose, through a PR.
          - pwsh: |
              $expected = '$(terraformVersion)'
              $actual = (terraform version -json | ConvertFrom-Json).terraform_version
              if ($actual -ne $expected) {
                  Write-Host "##vso[task.logissue type=error]The agent runs Terraform $actual, but the pipeline expects $expected (variable terraformVersion). Upgrade the PC with winget, or change terraformVersion in a PR - they must match."
                  exit 1
              }
              Write-Host "Terraform $actual - matches terraformVersion."
            displayName: "Check the agent's Terraform version is $(terraformVersion)"

          # -lockfile=readonly: init fails if a root's committed
          # .terraform.lock.hcl no longer matches what its .tf files require
          # (a provider added or dropped without the lock file updated in
          # the same PR), instead of silently fixing the agent's copy.
          - pwsh: |
              ''' + FAIL_FAST + '''
'''

roots = ['sharedStateDir', 'sharedSubscriptionDir', 'sharedIdentityDir', 'sharedCicdWusDir', 'sharedCicdCncDir', 'sharedWusDir', 'sharedCncDir', 'sharedSqlAliasDir', 'devDir', 'testDir', 'prodDir', 'prodDrDir']
val = ''
for r in roots:
    val += f'              terraform -chdir="$({r})" fmt -check -diff\n'
    val += f'              terraform -chdir="$({r})" init -backend=false -input=false -lockfile=readonly\n'
    val += f'              terraform -chdir="$({r})" validate\n'
val += '              terraform -chdir="$(moduleDir)" fmt -check -diff -recursive\n'
val += '            displayName: "terraform fmt -check && terraform validate (every root)"\n'
val += '''
          # This file is generated: fail if it was hand-edited, or if the
          # generator changed without regenerating it.
          - script: python scripts/generate-pipeline.py --check
            displayName: "azure-pipelines.yml matches scripts/generate-pipeline.py"

          # Owner's "no keys" rule (build 120): a root that manages a
          # storage account with shared keys off must use Entra ID for its
          # data plane (storage_use_azuread = true), or creating the account
          # leaves it tainted.
          - script: python scripts/check-storage-auth.py
            displayName: "Key-less storage: every root that manages one uses Entra ID"

          # Every inline PowerShell step parses (after deploy #20261027.9,
          # where "$account:" stopped Publish Evidence mid-deploy): a syntax
          # error fails here, on the pull request.
          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/scripts/check-pipeline-pwsh.ps1"
              exit $LASTEXITCODE
            displayName: "Every inline PowerShell step in the pipeline parses"
'''
val += '''
          # Roadmap R2: prod-dr must build everything prod does (same
          # modules, arguments, settings, variables, outputs), apart from
          # the intended differences listed in the script.
          - script: python scripts/check-dr-parity.py
            displayName: "DR parity: prod-dr builds everything prod does"

          # Static security scan of every root and module (roadmap C4,
          # owner 2026-10-06). Fails on ANY finding: each accepted one is a
          # "#checkov:skip=ID:reason" comment on its resource, reviewed in a
          # PR like any other line. Checkov is installed once per version
          # into the agent's tools folder (a Python virtual environment) and
          # reused; it reads only the .tf files (--skip-download: no
          # external modules; BC_SKIP_MAPPING: no call to the vendor's API).
          - pwsh: |
              $version = '$(checkovVersion)'
              # On a pool: installed hash-locked by the toolchain step, which
              # says where (IACLAB_TOOLS: the agent image's /opt/iaclab, or
              # the agent's tools folder). On the PC: its own virtual
              # environment, installed once.
              $venv = $IsLinux ? (Join-Path ($env:IACLAB_TOOLS ?? (Join-Path '$(Agent.ToolsDirectory)' 'iaclab')) 'checkov') : (Join-Path '$(Agent.ToolsDirectory)' "checkov-$version")
              # Run through the environment's own Python (python -m
              # checkov.main): the checkov.cmd launcher needs a .py file
              # association the agent doesn't have.
              $python = Join-Path $venv ($IsWindows ? 'Scripts/python.exe' : 'bin/python')
              if ($IsWindows -and (-not (Test-Path $python) -or -not (& $python -m pip show checkov 2>$null))) {
                  if (Test-Path $venv) { Remove-Item -Recurse -Force $venv }
                  Write-Host "Installing Checkov $version (first run of this version on this agent)."
                  python -m venv $venv
                  if ($LASTEXITCODE -ne 0) { exit 1 }
                  & $python -m pip install --disable-pip-version-check --quiet "checkov==$version"
                  if ($LASTEXITCODE -ne 0) { Remove-Item -Recurse -Force $venv; exit 1 }
              }
              $actual = "$(& $python -m checkov.main --version)".Trim()
              if ($actual -ne $version) { Write-Host "##vso[task.logissue type=error]Checkov in $venv is $actual, expected $version."; exit 1 }
              & $python -m checkov.main -d terraform --framework terraform --skip-download --compact --quiet
              if ($LASTEXITCODE -ne 0) {
                  Write-Host "##vso[task.logissue type=error]Checkov found insecure settings (listed above). Fix them - or, if one is an accepted risk, add #checkov:skip=<ID>:<reason> inside that resource. See docs/01-cicd-setup.md, IaC security scanning."
                  exit 1
              }
            displayName: "IaC security scan (Checkov $(checkovVersion)): no unreviewed findings"
            env:
              BC_SKIP_MAPPING: "TRUE"
'''
val += r'''
      # The compliance catalog must be complete and consistent (every new
      # resource type mapped to controls, every evidence link valid), and
      # the audit evidence site is rebuilt from this exact commit. Full git
      # history (fetchDepth: 0) for the change log. PowerShell 7 (pwsh).
      - job: Compliance
        displayName: "Compliance check + evidence site"
        # The public edition's leak check compares every page with the
        # contacts group's secret values (showcase S-2, AC-22).
        variables:
          - group: ''' + CONTACTS_GROUP + r'''
        steps:
          - checkout: self
            fetchDepth: 0
''' + agent_setup('          ', 'any', login=False) + r'''          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Test-Compliance.ps1"
              exit $LASTEXITCODE
            displayName: "Compliance completeness check"
          # Stage 07 (ADR-0014): a matter register entry is never removed,
          # and a status only moves forward (open -> closed -> disposed) -
          # a disposed matter's entry is its destruction certificate's record.
          - script: python scripts/check-matter-register.py
            displayName: "Matter registers: no entry removed, no status moved backwards"
          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Build-ComplianceSite.ps1" -OutDir "$(Build.ArtifactStagingDirectory)/compliance-site"
            displayName: "Build the compliance evidence site"
          - publish: "$(Build.ArtifactStagingDirectory)/compliance-site"
            artifact: compliance-site
            displayName: "Publish the site as a pipeline artifact (download to review)"
          # Showcase S-2 (ADR-0015, AC-22): the public edition, from the
          # same commit through the publication filter, and the leak check
          # that fails the run on anything that must not be published -
          # including the contacts group's own secret values, compared but
          # never printed.
          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Build-ComplianceSite.ps1" -OutDir "$(Build.ArtifactStagingDirectory)/compliance-site-public" -Edition Public
            displayName: "Build the public edition of the site"
          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Test-PublicEdition.ps1" -SiteDir "$(Build.ArtifactStagingDirectory)/compliance-site-public"
              exit $LASTEXITCODE
            displayName: "Public edition: nothing that must not be published (leak check)"
''' + LEAK_ENV + r'''          - publish: "$(Build.ArtifactStagingDirectory)/compliance-site-public"
            artifact: compliance-site-public
            displayName: "Publish the public edition as a pipeline artifact"
'''

DETECT = r'''
  # ---------------------------------------------------------------------
  # Detect Changes: which chains does this commit touch? Sets nine output
  # flags (true/false): state, subscription, identity, cicdwus, cicdcnc, wus,
  # cnc, sqlalias, and lockremoval (PRs only). Needs git history one commit deep
  # (fetchDepth: 2) to compare with the parent.
  # ---------------------------------------------------------------------
  - stage: DetectChanges
    displayName: "Detect Changes (which chains to run)"
    dependsOn:
      - ${{ if ne(parameters.unlockRoot, 'none') }}:
          - ReleaseStaleLock
''' + pool_block('    ', 'any') + r'''
    jobs:
      - job: Detect
        steps:
          - checkout: self
            fetchDepth: 2
''' + agent_setup('          ', 'any', login=False) + r'''          - pwsh: |
              $drOnly = '${{ parameters.drOnly }}' -eq 'True'
              $runAll = '${{ parameters.runAll }}' -eq 'True'
              $drift = '$(Build.Reason)' -eq 'Schedule'
              $flags = [ordered]@{ state = $false; subscription = $false; identity = $false; cicdwus = $false; cicdcnc = $false; image = $false; wus = $false; cnc = $false; sqlalias = $false; reviewapp = $false }
              $tier0Code = @{ identity = $false; cicdwus = $false; cicdcnc = $false; image = $false }

              if ($drOnly) {
                  $flags.cnc = $true
                  $flags.cicdcnc = $true
                  $flags.image = $true
                  $flags.sqlalias = $true
                  Write-Host "DR-only run: Canada Central and SQL alias chains only."
              } elseif ($runAll -or $drift) {
                  foreach ($k in @($flags.Keys)) { $flags[$k] = $true }
                  if ($drift) { Write-Host "Nightly drift detection: every chain is planned, nothing is applied." }
                  else { Write-Host "runAll: every chain." }
              } else {
                  # HEAD~1 is the first parent: for a PR build, main as it is
                  # now; for a merge to main, main before the merge.
                  $files = @(git diff --name-only HEAD~1 HEAD)
                  if ($LASTEXITCODE -ne 0) {
                      Write-Host "##vso[task.logissue type=warning]git diff failed - running every chain to be safe."
                      foreach ($k in @($flags.Keys)) { $flags[$k] = $true }
                  }
                  foreach ($f in $files) {
                      Write-Host "changed: $f"
                      if ($f -like '*.md') { continue }                 # docs never deploy anything
                      # The pipeline file plans every chain - but not the agent image,
                      # which depends only on images/ and scripts/toolchain/ (wind-down
                      # W-1, ADR-0016: an image build is agent time against the credit).
                      if ($f -eq 'azure-pipelines.yml') { foreach ($k in @($flags.Keys)) { if ($k -ne 'image') { $flags[$k] = $true } }; continue }
                      # The runners' module is used only by the tier-0 runner roots.
                      if ($f -like 'terraform/modules/agent-pool/*')     { $flags.cicdwus = $true; $flags.cicdcnc = $true; $tier0Code.cicdwus = $true; $tier0Code.cicdcnc = $true }
                      elseif ($f -like 'terraform/modules/*')            { $flags.wus = $true; $flags.cnc = $true }
                      # The write-once archive's North Central US copy lives in shared/state.
                      if ($f -like 'terraform/modules/archive/*')        { $flags.state = $true }
                      if ($f -like 'terraform/environments/dev/*')       { $flags.wus = $true }
                      if ($f -like 'terraform/environments/test/*')      { $flags.wus = $true }
                      if ($f -like 'terraform/environments/prod/*')      { $flags.wus = $true }  # not prod-dr/: no slash match
                      if ($f -like 'terraform/environments/prod-dr/*')   { $flags.cnc = $true }
                      if ($f -eq 'terraform/environments/prod-secrets.json') { $flags.wus = $true; $flags.cnc = $true }  # R2: both prod vaults
                      # Stage 07: the matter registers (dev's and prod's roots read
                      # them - a hold placed or released is a change to one alone),
                      # the matter documents and their loader (Matter Documents stage),
                      # and the review app (built, tested and deployed with that chain).
                      # The review app itself: its production deploy (which always asks
                      # for the owner's approval) runs only when this is set.
                      if ($f -like 'app/review/*' -or $f -eq 'scripts/Update-ReviewDatabase.ps1') { $flags.reviewapp = $true }
                      if ($f -like 'terraform/environments/*-matters.json' -or $f -like 'app/*' -or $f -eq 'scripts/Sync-MatterDocuments.ps1' -or $f -eq 'scripts/Update-ReviewDatabase.ps1') { $flags.wus = $true }
                      if ($f -like 'terraform/shared/wus/*')             { $flags.wus = $true }
                      if ($f -like 'terraform/shared/cnc/*')             { $flags.cnc = $true }
                      if ($f -like 'terraform/shared/subscription/*')    { $flags.subscription = $true }
                      if ($f -like 'terraform/shared/identity/*')        { $flags.identity = $true; $tier0Code.identity = $true }
                      if ($f -like 'terraform/shared/cicd-wus/*')        { $flags.cicdwus = $true; $tier0Code.cicdwus = $true }
                      if ($f -like 'terraform/shared/cicd-cnc/*')        { $flags.cicdcnc = $true; $tier0Code.cicdcnc = $true }
                      # The agent image (stage 08e): its Packer template, and the
                      # toolchain pins it bakes in and both runner roots read.
                      if ($f -like 'images/*' -or $f -like 'scripts/toolchain/*') {
                          $flags.image = $true; $flags.cicdwus = $true; $flags.cicdcnc = $true
                          $tier0Code.image = $true; $tier0Code.cicdwus = $true; $tier0Code.cicdcnc = $true
                      }
                      if ($f -like 'terraform/shared/state/*')           { $flags.state = $true }
                      if ($f -like 'terraform/shared/sqlalias/*')        { $flags.sqlalias = $true }
                  }
              }

              # Regions declared down by PR (regions-down.txt): their chains
              # are left out of every run, whatever changed, so module and
              # pipeline PRs still pass through the normal branch policy.
              $down = @()
              if (Test-Path regions-down.txt) {
                  $down = @(Get-Content regions-down.txt | ForEach-Object { ($_ -replace '#.*', '').Trim() } | Where-Object { $_ })
              }
              foreach ($r in $down) {
                  switch ($r) {
                      'wus'   { $flags.wus = $false; $flags.cicdwus = $false; $flags.reviewapp = $false }
                      'cnc'   { $flags.cnc = $false; $flags.cicdcnc = $false; $flags.image = $false }  # the image builds in Canada Central
                      'ncus'  { $flags.state = $false; $flags.subscription = $false; $flags.identity = $false; $flags.sqlalias = $false }
                      default { Write-Host "##vso[task.logissue type=error]regions-down.txt: unknown region '$r' - use wus, cnc or ncus."; exit 1 }
                  }
                  Write-Host "##vso[task.logissue type=warning]regions-down.txt declares $r down: its chains are skipped in this run."
              }

              # Tier 0 runs only on the owner's PC agent (stage 08d). When the
              # PC is offline, a tier-0 chain that is only being CHECKED - the
              # nightly drift run, a pipeline-file change, runAll - is skipped
              # with a warning instead of holding the whole run until the PC
              # is back. A change to tier-0 CODE still runs, and waits for the
              # PC: changing who can do what needs the owner at that machine.
              # If the agent's status can't be read, nothing is skipped.
              $tier0 = @('identity', 'cicdwus', 'cicdcnc', 'image') | Where-Object { $flags[$_] -and -not $tier0Code[$_] }
              if ($tier0) {
                  $online = $null
                  try {
                      $h = @{ Authorization = "Bearer $env:SYSTEM_ACCESSTOKEN" }
                      $pool = (Invoke-RestMethod -Headers $h -Uri '$(System.CollectionUri)_apis/distributedtask/pools?poolName=local-pc&api-version=7.1').value | Select-Object -First 1
                      # The run's token sees an organization-level pool only
                      # with Reader on it (docs/01-cicd-setup.md, Step 10).
                      if (-not $pool) { throw "this pipeline can't see the agent pool local-pc - give 'dw-azure-iac Build Service (ETSU-WATSOND4)' the Reader role on it (Organization settings > Agent pools > local-pc > Security)" }
                      $agents = (Invoke-RestMethod -Headers $h -Uri ('$(System.CollectionUri)_apis/distributedtask/pools/{0}/agents?api-version=7.1' -f $pool.id)).value
                      $online = [bool]($agents | Where-Object { $_.enabled -and $_.status -eq 'online' })
                  } catch {
                      Write-Host "##vso[task.logissue type=warning]Could not read whether the owner's PC agent is online ($($_.Exception.Message)) - tier 0 runs as usual and waits for it."
                  }
                  if ($online -eq $false) {
                      foreach ($k in $tier0) {
                          $flags[$k] = $false
                          Write-Host "##vso[task.logissue type=warning]Tier 0 not checked in this run ($k): the owner's PC agent (local-pc) is offline. It runs next time the PC is on."
                      }
                  }
              }

              # The DR review app (PR 07-9): deployed while prod-dr's dr_mode -
              # read from the code this run applies - is drill or failover, and
              # Canada Central's chain or the app itself changed (a new package
              # must reach the live DR app too). Not while Canada Central is down.
              $drMode = 'off'
              if ((Get-Content -Raw terraform/environments/prod-dr/main.tf) -match '(?m)^\s*dr_mode\s*=\s*"(\w+)"') { $drMode = $Matches[1] }
              $flags.drapp = ($drMode -ne 'off') -and ($down -notcontains 'cnc') -and ($flags.cnc -or $flags.reviewapp)
              Write-Host "prod-dr dr_mode = $drMode"

              # Owner's rule: a PR that removes a resource lock needs a manual
              # verification. Read from the code diff, not a plan, because a
              # PR's dry run never plans prod: a lock switch turned off, a
              # line passing one on removed, or lock code deleted. (Each
              # environment's apply also checks its real plan - see
              # VerifyLockDeletion.) Re-enabling a lock doesn't count.
              $flags.lockremoval = $false
              if ('$(Build.Reason)' -eq 'PullRequest') {
                  $diff = @(git diff -U0 HEAD~1 HEAD -- '*.tf')
                  if ($LASTEXITCODE -ne 0) { $flags.lockremoval = $true; Write-Host "git diff failed - asking for verification to be safe." }
                  foreach ($line in $diff) {
                      # Assignments only (the line starts with the switch), so
                      # comments and notes that mention it don't count.
                      # storage_delete_lock(s): the environment and state switches;
                      # delete_lock: the matter accounts' (a stage 07 disposition).
                      if (($line -match '^-\s*(storage_)?delete_locks?\s*=' -and $line -notmatch '=\s*false\b') -or
                          ($line -match '^\+\s*(storage_)?delete_locks?\s*=\s*false\b') -or
                          ($line -match '^-\s*resource\s+"azurerm_management_lock"')) {
                          $flags.lockremoval = $true
                          Write-Host "removes a lock: $line"
                      }
                  }
              }

              foreach ($k in $flags.Keys) {
                  $v = "$($flags[$k])".ToLower()
                  Write-Host "$k = $v"
                  Write-Host "##vso[task.setvariable variable=$k;isOutput=true]$v"
              }
            name: flags
            displayName: "Decide which chains run"
            env:
              SYSTEM_ACCESSTOKEN: $(System.AccessToken)

  # ---------------------------------------------------------------------
  # Pull requests that remove a resource lock wait here for the owner:
  # Azure DevOps shows Resume / Reject on the run, and the PR can't merge
  # until this build finishes. Agentless (pool: server), so it holds no
  # agent while it waits. Reject - or 3 days without an answer - fails
  # the build.
  # ---------------------------------------------------------------------
  - stage: VerifyLockRemoval
    displayName: "Manual verification: this PR removes resource locks"
    dependsOn: DetectChanges
    condition: and(succeeded(), ''' + PR + ''', eq(dependencies.DetectChanges.outputs['Detect.flags.lockremoval'], 'true'))
    jobs:
      - job: Verify
        pool: server
        timeoutInMinutes: 4320
        steps:
          - task: ManualValidation@1
            timeoutInMinutes: 4320
            inputs:
              notifyUsers: \'''' + NOTIFY + '''\'
              instructions: "This pull request removes a resource lock (lock-iaclab-cannotdelete): a lock switch (storage_delete_locks, or a matter account's delete_lock) is turned off, or lock code is deleted. The Detect Changes log lists the lines. Resume only if lifting the lock is intended (a replacement, a disaster-recovery step, a teardown, a matter's disposition) and a later PR will put it back; otherwise Reject."
              onTimeout: reject
'''

out = HEADER + val + DETECT

ind = '    '  # stages inside the ${{ if }} block
out += '''
  # =====================================================================
  # Everything below that touches West US or spans regions is left out of
  # a DR-only run entirely.
  # =====================================================================
  - ${{ if not(parameters.drOnly) }}:
    # -------------------------------------------------------------------
    # Shared state: the Terraform state accounts in all three regions
    # (spans all three regions - planned only when this folder changes).
    # -------------------------------------------------------------------
'''
out += plan_stage('SharedState', 'Shared State', 'sharedStateDir', 'bootstrap.tfstate',
                  ['Validate', 'DetectChanges'], f"and(succeeded(), eq({flag('state')}, 'true'))", ind=ind, env=ADMIN_ENV, groups=[CONTACTS_GROUP])
out += '\n' + apply_stage('SharedState', 'Shared State', 'sharedStateDir', 'bootstrap.tfstate', 'production', 'manual approval gate', ind=ind, env=ADMIN_ENV, groups=[CONTACTS_GROUP])
out += f'''
{ind}# -------------------------------------------------------------------
{ind}# Shared subscription: budget, Activity Log setting, alerts, policy (no
{ind}# region). The owner's contact details come from the variable group
{ind}# vg-iaclab-contacts (secret variables, mapped into env: by name).
{ind}# -------------------------------------------------------------------
'''
out += plan_stage('SharedSubscription', 'Shared Subscription', 'sharedSubscriptionDir', 'shared-subscription.tfstate',
                  ['Validate', 'DetectChanges'], f"and(succeeded(), eq({flag('subscription')}, 'true'))", env=CONTACTS_ENV, ind=ind, groups=[CONTACTS_GROUP])
out += '\n' + apply_stage('SharedSubscription', 'Shared Subscription', 'sharedSubscriptionDir', 'shared-subscription.tfstate', 'production', 'manual approval gate', env=CONTACTS_ENV, ind=ind, groups=[CONTACTS_GROUP])
out += f'''
{ind}# -------------------------------------------------------------------
{ind}# Shared identity - TIER 0 (owner, 2026-10-09): the pipeline
{ind}# identities' own permissions. Separation of duties: the identity that
{ind}# deploys may not change what it is allowed to do, so this root runs on
{ind}# the owner's PC agent (local-pc), signed in as the owner, never on the
{ind}# Managed DevOps Pools. Region-less, like shared/subscription.
{ind}# -------------------------------------------------------------------
'''
out += plan_stage('SharedIdentity', 'Shared Identity (tier 0)', 'sharedIdentityDir', 'shared-identity.tfstate',
                  ['Validate', 'DetectChanges'], f"and(succeeded(), eq({flag('identity')}, 'true'))", ind=ind)
out += '\n' + apply_stage('SharedIdentity', 'Shared Identity (tier 0)', 'sharedIdentityDir', 'shared-identity.tfstate', 'production', 'manual approval gate', ind=ind)
out += f'''
{ind}# -------------------------------------------------------------------
{ind}# Shared CI/CD West US - TIER 0 (owner, 2026-10-11, stage 08d): West
{ind}# US's pipeline runners (pool, pipeline identity). The pipeline may not
{ind}# change who it is or where it runs, so - like Shared Identity - this
{ind}# root runs only on the owner's PC agent, as the owner. Its apply waits
{ind}# for Build agent image (stage 08e: the pool's new image version must
{ind}# exist first); nothing waits for it.
{ind}# -------------------------------------------------------------------
'''
out += plan_stage('SharedCicdWus', 'Shared CI/CD West US (tier 0)', 'sharedCicdWusDir', 'shared-cicd-wus.tfstate',
                  ['Validate', 'DetectChanges'], f"and(succeeded(), eq({flag('cicdwus')}, 'true'))", ind=ind, home='wus')
out += '\n' + apply_stage('SharedCicdWus', 'Shared CI/CD West US (tier 0)', 'sharedCicdWusDir', 'shared-cicd-wus.tfstate', 'production', 'manual approval gate', ind=ind, home='wus', wait_for='BuildAgentImage')

out += f'''
{ind}# -------------------------------------------------------------------
{ind}# West US chain: shared/wus (Network Watcher, platform workspace), then
{ind}# dev -> test -> prod. A PR's dry run plans shared/wus and dev only.
{ind}# -------------------------------------------------------------------
'''
out += plan_stage('SharedWus', 'Shared West US', 'sharedWusDir', 'shared-wus.tfstate',
                  ['Validate', 'DetectChanges'], f"and(succeeded(), eq({flag('wus')}, 'true'))", ind=ind, home='wus', env=SHARED_REGION_ENV, groups=[CONTACTS_GROUP])
out += '\n' + apply_stage('SharedWus', 'Shared West US', 'sharedWusDir', 'shared-wus.tfstate', 'production', 'manual approval gate', ind=ind, home='wus', env=SHARED_REGION_ENV, groups=[CONTACTS_GROUP])
out += '\n' + plan_stage('Dev', 'Dev', 'devDir', 'dev.tfstate', ['PlanSharedWus', 'ApplySharedWus'], first('wus', 'SharedWus'), ind=ind, home='wus', env=ADMIN_ENV, groups=[CONTACTS_GROUP])
out += '\n' + apply_stage('Dev', 'Dev', 'devDir', 'dev.tfstate', 'dev', 'auto', ind=ind, home='wus', env=ADMIN_ENV, groups=[CONTACTS_GROUP])


def matter_documents_stage(sid, env, ind):
    """Stage 07 (ADR-0014): after the environment's apply - or its plan
    finding nothing to apply - load the matter documents and prove the
    legal holds (scripts/Sync-MatterDocuments.ps1). Deploys only. Nothing
    waits for it: no later stage depends on matter documents (dev: PR 07-6a;
    prod: PR 07-7b)."""
    return f'''
{ind}# -------------------------------------------------------------------
{ind}# Matter Documents ({env}): every live matter's synthetic documents
{ind}# into its container (documents/, never overwriting), each legal hold
{ind}# proven by an overwrite Azure must refuse, and every hold checked
{ind}# against the register. Runs whenever this chain's plan ran on a
{ind}# deploy - also when the apply had nothing to change, so a new
{ind}# document is loaded without any Terraform change. As the pipeline
{ind}# identity (role-iaclab-matter-loader: read and create only), so on a
{ind}# pool only: the owner's PC holds no matter data access.
{ind}# -------------------------------------------------------------------
{ind}- stage: MatterDocuments{sid}
{ind}  displayName: "Matter Documents ({env}): load, and prove the legal holds"
{ind}  dependsOn:
{ind}    - Plan{sid}
{ind}    - Apply{sid}
{ind}  condition: and(not(canceled()), {DEPLOY}, eq(dependencies.Plan{sid}.result, 'Succeeded'), in(dependencies.Apply{sid}.result, 'Succeeded', 'Skipped'))
{pool_block(ind + '  ', 'wus')}
{ind}  jobs:
{ind}    - job: Load
{ind}      steps:
{ind}        - checkout: self
{ind}          fetchDepth: 1
{agent_setup(ind + '        ', 'wus')}{ind}        - pwsh: |
{ind}            & "$(System.DefaultWorkingDirectory)/scripts/Sync-MatterDocuments.ps1" -Environment {env} -Mode Load
{ind}            exit $LASTEXITCODE
{ind}          displayName: "Load the matter documents; Azure must refuse an overwrite under each hold"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
'''


out += matter_documents_stage('Dev', 'dev', ind).rstrip(chr(10)) + chr(10)
out += '\n' + plan_stage('Test', 'Test', 'testDir', 'test.tfstate', ['PlanDev', 'ApplyDev'], after('Dev'), ind=ind, home='wus', env=ADMIN_ENV, groups=[CONTACTS_GROUP])
out += '\n' + apply_stage('Test', 'Test', 'testDir', 'test.tfstate', 'test', 'auto', ind=ind, home='wus', env=ADMIN_ENV, groups=[CONTACTS_GROUP])


# ---- The review app (stage 07, PR 07-8b; design section 9). Built and
# ---- tested on every run that touches the West US chain (PR dry runs
# ---- too: the ethical-wall test gates the merge); deployed after each
# ---- environment's apply, then smoke-tested from an agent - the only
# ---- place besides the owner's PC the app admits (decision D2).
REVIEW_APPS = {  # environment -> (resource group, app); prod joins in PR 07-8c
    'Test': ('rg-iaclab-test-wus', 'app-iaclab-review-test-wus'),
}


def build_review_app_stage(ind):
    return f'''
{ind}# -------------------------------------------------------------------
{ind}# Build and test the review app (app/review): npm ci from the lockfile
{ind}# (every package pinned by hash; install scripts off), npm audit of
{ind}# the runtime packages, the type check, the tests - the ethical-wall
{ind}# test among them: every persona against every document of every
{ind}# matter - then the package, with its build ID inside. Azure access
{ind}# only to read the showcase's frozen content (wind-down W-2, below).
{ind}# With it, for the audit workspace (PR 07-8e): the
{ind}# compliance site Validate built from this commit, prod's matter
{ind}# register, and the tests' results (evidence/tests.json). Also for the
{ind}# DR app (PR 07-9), so on the region-less pool: Canada Central's on a
{ind}# DR-only run, when West US is down.
{ind}# -------------------------------------------------------------------
{ind}- stage: BuildReviewApp
{ind}  displayName: "Build and test the review app"
{ind}  dependsOn:
{ind}    - Validate
{ind}    - DetectChanges
{ind}  condition: and(succeeded(), or(eq({flag('wus')}, 'true'), eq({flag('drapp')}, 'true')))
{pool_block(ind + '  ', 'any')}
{ind}  jobs:
{ind}    - job: Build
{ind}      steps:
{ind}        - checkout: self
{ind}          fetchDepth: 1
{agent_setup(ind + '        ', 'any')}{ind}        - pwsh: |
{ind}            {FAIL_FAST}
{ind}            Set-Location app/review
{ind}            npm ci --ignore-scripts --no-audit --no-fund
{ind}            npm audit --omit=dev --audit-level=high
{ind}            npm run typecheck
{ind}            New-Item -ItemType Directory -Force test-results | Out-Null
{ind}            npm run test:evidence
{ind}          displayName: "Build and test the review app (type check, tests, ethical-wall test)"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
{ind}        - download: current
{ind}          artifact: compliance-site-public
{ind}          displayName: "Download the compliance site's public edition (Validate, this commit)"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
{ind}        - pwsh: |
{ind}            {FAIL_FAST}
{ind}            # Wind-down W-2 (ADR-0016): the showcase's final content, so the
{ind}            # app reads no storage. From this region's write-once evidence
{ind}            # account (the pool's identity has a data role on public-showcase;
{ind}            # its firewall admits this region's agents): every posture file up
{ind}            # to the pinned one, and the pinned public edition with its
{ind}            # manifest - each file checked against the manifest's SHA-256, or
{ind}            # no package. Pinned in app/review/frozen.json.
{ind}            $pin = Get-Content -Raw -LiteralPath app/review/frozen.json | ConvertFrom-Json
{ind}            $region = if ('${{{{ parameters.drOnly }}}}' -eq 'True') {{ 'cnc' }} else {{ 'wus' }}
{ind}            $account = $pin.accounts.$region
{ind}            $ctr = $pin.container
{ind}            $dir = "$(Agent.TempDirectory)/frozen"
{ind}            New-Item -ItemType Directory -Force "$dir/posture", "$dir/site" | Out-Null
{ind}            function Order([string] $n) {{ if ($n -match '(\\d{{4}}-\\d\\d-\\d\\d)-build(\\d+)') {{ '{{0}}-{{1:D9}}' -f $Matches[1], [int]$Matches[2] }} else {{ '' }} }}
{ind}            $names = @(az storage blob list --auth-mode login --account-name $account --container-name $ctr --prefix posture/ --query "[].name" -o tsv --only-show-errors) | Where-Object {{ $_ -like '*.json' }}
{ind}            if ($names -notcontains $pin.posture) {{ Write-Host "##vso[task.logissue type=error]$($pin.posture) is not in $account/$ctr."; exit 1 }}
{ind}            $keep = @($names | Where-Object {{ (Order $_) -le (Order $pin.posture) }})
{ind}            foreach ($n in $keep) {{ az storage blob download --auth-mode login --account-name $account --container-name $ctr --name $n --file "$dir/$n" --no-progress --only-show-errors -o none }}
{ind}            $snap = $pin.snapshot
{ind}            az storage blob download --auth-mode login --account-name $account --container-name $ctr --name "site/$snap.json" --file "$dir/site/$snap.json" --no-progress --only-show-errors -o none
{ind}            az storage blob download-batch --auth-mode login --account-name $account --source $ctr --pattern "site/$snap/*" --destination $dir --no-progress --only-show-errors -o none
{ind}            $manifest = Get-Content -Raw -LiteralPath "$dir/site/$snap.json" | ConvertFrom-Json
{ind}            if ($manifest.edition -ne 'public' -or $manifest.snapshot -ne $snap) {{ Write-Host "##vso[task.logissue type=error]site/$snap.json is not the public edition $snap."; exit 1 }}
{ind}            foreach ($f in $manifest.files) {{
{ind}                $file = Join-Path "$dir/site/$snap" $f.path
{ind}                if (-not (Test-Path -LiteralPath $file) -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLower() -ne $f.sha256.ToLower()) {{
{ind}                    Write-Host "##vso[task.logissue type=error]site/$snap/$($f.path) is missing or does not match its manifest."; exit 1
{ind}                }}
{ind}            }}
{ind}            $extra = @(Get-ChildItem -LiteralPath "$dir/site/$snap" -Recurse -File).Count - @($manifest.files).Count
{ind}            if ($extra -ne 0) {{ Write-Host "##vso[task.logissue type=error]site/$snap has $extra file(s) its manifest does not list."; exit 1 }}
{ind}            Write-Host "Frozen showcase from $account/${{ctr}}: $($keep.Count) posture file(s), the newest $($pin.posture) (SHA-256 $((Get-FileHash -LiteralPath "$dir/$($pin.posture)" -Algorithm SHA256).Hash.ToLower())); public edition $snap, $(@($manifest.files).Count) files, each matching its manifest (manifest SHA-256 $((Get-FileHash -LiteralPath "$dir/site/$snap.json" -Algorithm SHA256).Hash.ToLower()))."
{ind}          displayName: "Copy the showcase's frozen content from the write-once evidence (wind-down W-2)"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
{ind}        - pwsh: |
{ind}            {FAIL_FAST}
{ind}            # What runs on App Service: the server, its stylesheet, the
{ind}            # bundled synthetic matters (their metadata and SHA-256s; test's
{ind}            # STORE=memory also serves their text), the runtime packages
{ind}            # (installed from the lockfile, no development tools, no install
{ind}            # scripts) and the build ID. For the audit workspace: the compliance
{ind}            # site's PUBLIC edition (showcase S-3a: anyone may be the auditor
{ind}            # persona once the site is open; the private edition stays the
{ind}            # audit record in the evidence snapshots), the matter register and
{ind}            # the tests' results.
{ind}            $stage = "$(Agent.TempDirectory)/review-app"
{ind}            New-Item -ItemType Directory -Force "$stage/data", "$stage/evidence" | Out-Null
{ind}            Copy-Item -Recurse app/review/src, app/review/static, app/review/package.json, app/review/package-lock.json $stage
{ind}            Copy-Item -Recurse app/review/data/matters "$stage/data/matters"
{ind}            Copy-Item -Recurse "$(Pipeline.Workspace)/compliance-site-public" "$stage/site"
{ind}            Copy-Item -Recurse "$(Agent.TempDirectory)/frozen" "$stage/frozen"
{ind}            Copy-Item -LiteralPath terraform/environments/prod-matters.json -Destination "$stage/register.json"
{ind}            Copy-Item -LiteralPath app/review/test-results/tests.json -Destination "$stage/evidence/tests.json"
{ind}            Push-Location $stage
{ind}            npm ci --omit=dev --ignore-scripts --no-audit --no-fund
{ind}            Pop-Location
{ind}            $build = '$(Build.BuildNumber)-' + '$(Build.SourceVersion)'.Substring(0, 7)
{ind}            # Named parameters: "Set-Content -NoNewline <path> <value>" binds them
{ind}            # differently and silently writes another file (deploy #20261020.3).
{ind}            Set-Content -LiteralPath "$stage/build-id.txt" -Value $build -NoNewline
{ind}            $out = "$(Build.ArtifactStagingDirectory)/review-app"
{ind}            New-Item -ItemType Directory -Force $out | Out-Null
{ind}            Compress-Archive -Path "$stage/*" -DestinationPath "$out/review-app.zip"
{ind}            Set-Content -LiteralPath "$out/build-id.txt" -Value $build -NoNewline
{ind}            Add-Type -AssemblyName System.IO.Compression.FileSystem
{ind}            $zip = [IO.Compression.ZipFile]::OpenRead("$out/review-app.zip")
{ind}            $entries = @($zip.Entries.FullName)
{ind}            $zip.Dispose()
{ind}            if (-not ($entries -contains 'build-id.txt') -or -not (Test-Path "$out/build-id.txt")) {{ Write-Host "##vso[task.logissue type=error]build-id.txt missing from the package or the artifact."; exit 1 }}
{ind}            $pin = Get-Content -Raw -LiteralPath app/review/frozen.json | ConvertFrom-Json
{ind}            foreach ($need in 'site/index.html', 'register.json', 'evidence/tests.json', "frozen/$($pin.posture)", "frozen/site/$($pin.snapshot).json", "frozen/site/$($pin.snapshot)/index.html") {{
{ind}                if ($entries -notcontains $need) {{ Write-Host "##vso[task.logissue type=error]$need missing from the package (the audit workspace needs it)."; exit 1 }}
{ind}            }}
{ind}            Write-Host "Package $build, SHA-256 $((Get-FileHash -Algorithm SHA256 "$out/review-app.zip").Hash.ToLower())"
{ind}          displayName: "Package the review app"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
{ind}        - publish: "$(Build.ArtifactStagingDirectory)/review-app"
{ind}          artifact: review-app
{ind}          displayName: "Publish the package as a pipeline artifact"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
'''


def deploy_review_app_stage(sid, ind):
    rg, app = REVIEW_APPS[sid]
    return f'''
{ind}# -------------------------------------------------------------------
{ind}# Deploy the review app ({sid.lower()}): after this environment's apply
{ind}# (or its plan finding nothing to change), deploys only. OneDeploy with
{ind}# the pipeline identity's own token (publishing basic authentication is
{ind}# off), to the SCM site, which admits only the agent subnet; the app
{ind}# runs the package read-only (WEBSITE_RUN_FROM_PACKAGE=1). Then the
{ind}# smoke test: the new build answers, every reviewer opens a document,
{ind}# a cross-matter request is refused.
{ind}# -------------------------------------------------------------------
{ind}- stage: DeployReviewApp{sid}
{ind}  displayName: "Deploy the review app ({sid.lower()})"
{ind}  dependsOn:
{ind}    - Plan{sid}
{ind}    - Apply{sid}
{ind}    - BuildReviewApp
{ind}  condition: and(not(canceled()), {DEPLOY}, eq(dependencies.Plan{sid}.result, 'Succeeded'), in(dependencies.Apply{sid}.result, 'Succeeded', 'Skipped'), eq(dependencies.BuildReviewApp.result, 'Succeeded'))
{pool_block(ind + '  ', 'wus')}
{ind}  jobs:
{ind}    - job: Deploy
{ind}      steps:
{ind}        - checkout: self
{ind}          fetchDepth: 1
{agent_setup(ind + '        ', 'wus')}{ind}        - download: current
{ind}          artifact: review-app
{ind}        - pwsh: |
{ind}            {FAIL_FAST}
{ind}            $zip = "$(Pipeline.Workspace)/review-app/review-app.zip"
{ind}            $token = az account get-access-token --resource https://management.azure.com/ --query accessToken -o tsv
{ind}            Invoke-RestMethod -Method Post -Uri "https://{app}.scm.azurewebsites.net/api/publish?type=zip" -Headers @{{ Authorization = "Bearer $token" }} -InFile $zip -ContentType 'application/zip' -TimeoutSec 600 | Out-Null
{ind}            Write-Host "Deployed $(Get-Content "$(Pipeline.Workspace)/review-app/build-id.txt") to {app} ({rg})."
{ind}          displayName: "Deploy the review app"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
{ind}        # --productions: a whole production as well (PR 07-8d2) - test only,
{ind}        # where the store is in memory; in prod a production is permanent.
{ind}        - pwsh: |
{ind}            node app/review/scripts/smoke.ts "https://{app}.azurewebsites.net" (Get-Content "$(Pipeline.Workspace)/review-app/build-id.txt") --productions
{ind}            exit $LASTEXITCODE
{ind}          displayName: "Smoke test the review app"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
'''


REVIEW_DATABASES = {  # environment -> (server, database); prod joins in PR 07-8c2
    'Dev': ('sql-iaclab-dev-wus.database.windows.net', 'sqldb-iaclab-dev'),
}


def review_database_stage(sid, ind):
    server, database = REVIEW_DATABASES[sid]
    return f'''
{ind}# -------------------------------------------------------------------
{ind}# Database users for the app ({sid.lower()}): the review app's pending
{ind}# SQL migrations (app/review/db/migrations: sessions, and the append-
{ind}# only ledger tables for coding and audit events), applied by
{ind}# scripts/Update-ReviewDatabase.ps1 as the pipeline identity (a member
{ind}# of the servers' Entra admin group). After this environment's apply
{ind}# or a plan with nothing to change; deploys only, so unmerged code
{ind}# never changes a database. The app's own users (by SID) join with
{ind}# production's app (PR 07-8c2).
{ind}# -------------------------------------------------------------------
{ind}- stage: ReviewDatabase{sid}
{ind}  displayName: "Database users for the app ({sid.lower()})"
{ind}  dependsOn:
{ind}    - Plan{sid}
{ind}    - Apply{sid}
{ind}  condition: and(not(canceled()), {DEPLOY}, eq(dependencies.Plan{sid}.result, 'Succeeded'), in(dependencies.Apply{sid}.result, 'Succeeded', 'Skipped'))
{pool_block(ind + '  ', 'wus')}
{ind}  jobs:
{ind}    - job: Migrate
{ind}      steps:
{ind}        - checkout: self
{ind}          fetchDepth: 1
{agent_setup(ind + '        ', 'wus')}{ind}        - pwsh: |
{ind}            & "$(System.DefaultWorkingDirectory)/scripts/Update-ReviewDatabase.ps1" -Server {server} -Database {database}
{ind}            exit $LASTEXITCODE
{ind}          displayName: "Apply the review app's database migrations"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
'''


def integration_test_stage(ind):
    server, database = REVIEW_DATABASES['Dev']
    return f'''
{ind}# -------------------------------------------------------------------
{ind}# Integration test the review app: its Azure store against dev - the
{ind}# test matter dw-2026-9002's documents read from dev's matter account
{ind}# and checked against their SHA-256, sessions and ledger coding in
{ind}# dev's database - as the pipeline identity (TOKEN_SOURCE=azure-cli).
{ind}# After dev's migrations and document load; deploys only.
{ind}# -------------------------------------------------------------------
{ind}- stage: IntegrationTestReviewApp
{ind}  displayName: "Integration test the review app"
{ind}  dependsOn:
{ind}    - BuildReviewApp
{ind}    - ReviewDatabaseDev
{ind}    - MatterDocumentsDev
{ind}  condition: and(not(canceled()), {DEPLOY}, eq(dependencies.BuildReviewApp.result, 'Succeeded'), eq(dependencies.ReviewDatabaseDev.result, 'Succeeded'), eq(dependencies.MatterDocumentsDev.result, 'Succeeded'))
{pool_block(ind + '  ', 'wus')}
{ind}  jobs:
{ind}    - job: Integration
{ind}      steps:
{ind}        - checkout: self
{ind}          fetchDepth: 1
{agent_setup(ind + '        ', 'wus')}{ind}        - pwsh: |
{ind}            {FAIL_FAST}
{ind}            Set-Location app/review
{ind}            npm ci --ignore-scripts --no-audit --no-fund
{ind}            node --test --test-reporter=spec test/integration.test.ts
{ind}          displayName: "Integration test the review app (dev database and matter storage)"
{ind}          condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
{ind}          env:
{ind}            INTEGRATION: "1"
{ind}            SQL_SERVER: "{server}"
{ind}            SQL_DATABASE: "{database}"
{ind}            STORAGE_ACCOUNT: "stiaclabmatterdevwus"
'''


# The review apps' identities (tier 0, shared/cicd-wus and cicd-cnc): their
# database users are created by SID in prod's database - both, so a
# geo-restored copy in Canada Central already holds the DR app's user.
REVIEW_APP_IDENTITIES = {
    'id-iaclab-review-prod-wus': '00000000-0000-0000-0000-000000000006',
    'id-iaclab-review-prod-cnc': '00000000-0000-0000-0000-000000000005',
}


def deploy_review_app_prod_stage(ind):
    rg, app = 'rg-iaclab-prod-wus', 'app-iaclab-review-prod-wus'
    users = ', '.join(f"'{n}={c}'" for n, c in REVIEW_APP_IDENTITIES.items())
    return f'''
{ind}# -------------------------------------------------------------------
{ind}# Deploy the review app (prod): ALWAYS behind the owner's approval (a
{ind}# deployment job in the production environment, owner 2026-10-20) -
{ind}# even when Apply Prod had nothing to change - and only when the app
{ind}# itself changed (Detect Changes' reviewapp flag), after dev's
{ind}# integration tests and test's smoke test passed with the same package.
{ind}# In order: prod's migrations and the apps' database users (by SID,
{ind}# per-table grants), the package (OneDeploy, the pipeline identity's
{ind}# token), the smoke test from the agent subnet.
{ind}# -------------------------------------------------------------------
{ind}- stage: DeployReviewAppProd
{ind}  displayName: "Deploy the review app (prod)"
{ind}  dependsOn:
{ind}    - DetectChanges
{ind}    - PlanProd
{ind}    - ApplyProd
{ind}    - IntegrationTestReviewApp
{ind}    - DeployReviewAppTest
{ind}  condition: and(not(canceled()), {DEPLOY}, eq({flag('reviewapp')}, 'true'), eq(dependencies.PlanProd.result, 'Succeeded'), in(dependencies.ApplyProd.result, 'Succeeded', 'Skipped'), eq(dependencies.IntegrationTestReviewApp.result, 'Succeeded'), eq(dependencies.DeployReviewAppTest.result, 'Succeeded'))
{pool_block(ind + '  ', 'wus')}
{ind}  jobs:
{ind}    - deployment: Deploy
{ind}      environment: production
{ind}      strategy:
{ind}        runOnce:
{ind}          deploy:
{ind}            steps:
{ind}              - checkout: self
{ind}                fetchDepth: 1
{agent_setup(ind + '              ', 'wus')}{ind}              - download: current
{ind}                artifact: review-app
{ind}              - pwsh: |
{ind}                  & "$(System.DefaultWorkingDirectory)/scripts/Update-ReviewDatabase.ps1" -Server sql-iaclab-prod-wus.database.windows.net -Database sqldb-iaclab-prod -AppUsers @({users})
{ind}                  exit $LASTEXITCODE
{ind}                displayName: "Database users for the app (prod): migrations and the apps' users"
{ind}                condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
{ind}              - pwsh: |
{ind}                  {FAIL_FAST}
{ind}                  $zip = "$(Pipeline.Workspace)/review-app/review-app.zip"
{ind}                  $token = az account get-access-token --resource https://management.azure.com/ --query accessToken -o tsv
{ind}                  Invoke-RestMethod -Method Post -Uri "https://{app}.scm.azurewebsites.net/api/publish?type=zip" -Headers @{{ Authorization = "Bearer $token" }} -InFile $zip -ContentType 'application/zip' -TimeoutSec 600 | Out-Null
{ind}                  Write-Host "Deployed $(Get-Content "$(Pipeline.Workspace)/review-app/build-id.txt") to {app} ({rg})."
{ind}                displayName: "Deploy the review app"
{ind}                condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
{ind}              # Signs in as each reviewer and opens a document, from the agent
{ind}              # subnet. No --live-holds since wind-down W-3: the app reads no
{ind}              # storage now (STORE=memory), so it has no holds of Azure's to show.
{ind}              - pwsh: |
{ind}                  node app/review/scripts/smoke.ts "https://{app}.azurewebsites.net" (Get-Content "$(Pipeline.Workspace)/review-app/build-id.txt") --showcase
{ind}                  exit $LASTEXITCODE
{ind}                displayName: "Smoke test the review app"
{ind}                condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
'''


def deploy_review_app_dr_stage(ind):
    rg, app = 'rg-iaclab-prod-cnc', 'app-iaclab-review-prod-cnc'
    return f'''
{ind}# -------------------------------------------------------------------
{ind}# Deploy the review app (prod-dr), PR 07-9: the cold DR app exists only
{ind}# while prod-dr's dr_mode is drill or failover (Detect Changes' drapp
{ind}# flag), so this runs only then - after Apply Prod DR built it (or found
{ind}# nothing to change) - and, like prod's, behind the owner's approval.
{ind}# No database step: the restored copy carries prod's migrations and both
{ind}# apps' users. The smoke test runs in the mode's own variant (banner,
{ind}# productions off) and reads every hold from the matter account's
{ind}# read-only secondary with the DR app's identity.
{ind}# -------------------------------------------------------------------
{ind}- stage: DeployReviewAppProdDR
{ind}  displayName: "Deploy the review app (prod-dr)"
{ind}  dependsOn:
{ind}    - DetectChanges
{ind}    - PlanProdDR
{ind}    - ApplyProdDR
{ind}    - BuildReviewApp
{ind}  condition: and(not(canceled()), {DEPLOY}, eq({flag('drapp')}, 'true'), eq(dependencies.PlanProdDR.result, 'Succeeded'), in(dependencies.ApplyProdDR.result, 'Succeeded', 'Skipped'), eq(dependencies.BuildReviewApp.result, 'Succeeded'))
{pool_block(ind + '  ', 'cnc')}
{ind}  jobs:
{ind}    - deployment: Deploy
{ind}      environment: production
{ind}      strategy:
{ind}        runOnce:
{ind}          deploy:
{ind}            steps:
{ind}              - checkout: self
{ind}                fetchDepth: 1
{agent_setup(ind + '              ', 'cnc')}{ind}              - download: current
{ind}                artifact: review-app
{ind}              - pwsh: |
{ind}                  {FAIL_FAST}
{ind}                  $zip = "$(Pipeline.Workspace)/review-app/review-app.zip"
{ind}                  $token = az account get-access-token --resource https://management.azure.com/ --query accessToken -o tsv
{ind}                  Invoke-RestMethod -Method Post -Uri "https://{app}.scm.azurewebsites.net/api/publish?type=zip" -Headers @{{ Authorization = "Bearer $token" }} -InFile $zip -ContentType 'application/zip' -TimeoutSec 600 | Out-Null
{ind}                  Write-Host "Deployed $(Get-Content "$(Pipeline.Workspace)/review-app/build-id.txt") to {app} ({rg})."
{ind}                displayName: "Deploy the review app"
{ind}                condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
{ind}              - pwsh: |
{ind}                  if ((Get-Content -Raw terraform/environments/prod-dr/main.tf) -notmatch '(?m)^\\s*dr_mode\\s*=\\s*"(drill|failover)"') {{ Write-Host "##vso[task.logissue type=error]prod-dr's dr_mode is not drill or failover."; exit 1 }}
{ind}                  node app/review/scripts/smoke.ts "https://{app}.azurewebsites.net" (Get-Content "$(Pipeline.Workspace)/review-app/build-id.txt") --live-holds --showcase "--$($Matches[1])"
{ind}                  exit $LASTEXITCODE
{ind}                displayName: "Smoke test the review app (DR mode, holds read from the secondary)"
{ind}                condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
'''


out += build_review_app_stage(ind).rstrip(chr(10)) + chr(10)
out += deploy_review_app_stage('Test', ind).rstrip(chr(10)) + chr(10)
out += review_database_stage('Dev', ind).rstrip(chr(10)) + chr(10)
out += integration_test_stage(ind).rstrip(chr(10)) + chr(10)
out += deploy_review_app_prod_stage(ind).rstrip(chr(10)) + chr(10)
out += '\n' + plan_stage('Prod', 'Prod', 'prodDir', 'prod.tfstate', ['PlanTest', 'ApplyTest'], after('Test'), ind=ind, home='wus', secrets=True, env=ADMIN_ENV, groups=[CONTACTS_GROUP])
out += '\n' + apply_stage('Prod', 'Prod', 'prodDir', 'prod.tfstate', 'production', 'manual approval gate', ind=ind, home='wus', post_steps=PROD_CHECK.replace('\n              ', '\n                '), secrets=True, env=ADMIN_ENV, groups=[CONTACTS_GROUP])
# Prod's six matters (PR 07-7b): loaded after the approved apply, every
# hold proven by an overwrite Azure must refuse.
out += matter_documents_stage('Prod', 'prod', ind).rstrip(chr(10)) + chr(10)

# ---- Build agent image (stage 08e, owner 2026-10-12). TIER 0: whoever
# ---- publishes the image controls every agent, so Packer runs on the
# ---- owner's PC agent, signed in as the owner. A PR's dry run only checks
# ---- the template; the deploy builds AGENT_IMAGE_VERSION (from
# ---- versions.env) behind the production approval when that version
# ---- doesn't exist yet, and both runner applies wait for it.
IMAGE_BUILD_SCRIPT = r"""              $PSNativeCommandUseErrorActionPreference = $true
              $pins = @{}
              foreach ($line in Get-Content scripts/toolchain/versions.env) { if ($line -match '^([A-Z0-9_]+)=(.*)$') { $pins[$Matches[1]] = $Matches[2] } }
              $v = $pins.AGENT_IMAGE_VERSION
              $rg = 'rg-iaclab-cicd-cnc'; $gallery = 'gal_iaclab_cicd_cnc'; $definition = 'img-iaclab-agent-ubuntu2404-arm64'
              az account set --subscription """ + SUBSCRIPTION_GUID + r"""
              $PSNativeCommandUseErrorActionPreference = $false
              $existing = az sig image-version show --resource-group $rg --gallery-name $gallery --gallery-image-definition $definition --gallery-image-version $v --query name -o tsv 2>$null
              $PSNativeCommandUseErrorActionPreference = $true
              if ($existing) {
                  Write-Host "Agent image $v already exists in $gallery - nothing to build."
                  Write-Host "##vso[task.setvariable variable=built;isOutput=true]false"
                  exit 0
              }
              # The build VM accepts SSH only from the owner's PC.
              if ($env:PKR_VAR_allowed_ip -notmatch '^\d{1,3}(\.\d{1,3}){3}$') {
                  Write-Host "##vso[task.logissue type=error]ADMIN_IP_ADDRESS (vg-iaclab-contacts) must be this PC's public IPv4 address to build the image - the build VM accepts SSH only from it."
                  exit 1
              }
              # The exact Canonical image to build from, recorded with the
              # evidence, so the build is reproducible. Azure's own "latest" is
              # the newest version it will deploy: the version list can show a
              # release still being published, which a deployment rejects as not
              # found (24.04.202610090, deploy #20261012.9).
              $base = az vm image show --location canadacentral --urn canonical:ubuntu-24_04-lts:server-arm64:latest --query name -o tsv
              if (-not $base) { Write-Host "##vso[task.logissue type=error]No Canonical ubuntu-24_04-lts server-arm64 image found in canadacentral."; exit 1 }
              Write-Host "Building agent image $v from Canonical server-arm64 $base."
              $evidence = Join-Path '$(Build.ArtifactStagingDirectory)' 'agent-image'
              New-Item -ItemType Directory -Force $evidence | Out-Null
              & $env:PACKER build -color=false -var "subscription_id=""" + SUBSCRIPTION_GUID + r"""" -var "image_version=$v" -var "base_image_version=$base" -var "evidence_dir=$evidence" images/agent/agent.pkr.hcl
              Write-Host "##vso[task.setvariable variable=built;isOutput=true]true"
              Write-Host "##vso[task.setvariable variable=imageVersion;isOutput=true]$v"
"""


def build_image_stage():
    return """
  # ---------------------------------------------------------------------
  # Build agent image - TIER 0 (stage 08e): the golden image both pools
  # run, from images/agent with Packer, on the owner's PC agent as the
  # owner. Dry runs only check the template; a deploy builds the version
  # in scripts/toolchain/versions.env if it doesn't exist (production
  # approval), scans it (Trivy: fixable critical vulnerabilities fail the
  # build) and publishes it to Canada Central's gallery. The runner applies
  # wait for it; Publish Evidence stores its SBOM and scan report.
  # ---------------------------------------------------------------------
  - stage: BuildAgentImage
    displayName: "Build agent image (tier 0)"
    dependsOn:
      - Validate
      - DetectChanges
    condition: and(succeeded(), eq(""" + flag('image') + """, 'true'), ne(variables['Build.Reason'], 'Schedule'))
    variables:
      - group: """ + CONTACTS_GROUP + """
""" + pool_block('    ', 'tier0') + """
    jobs:
      - job: Check
        displayName: "Check the image template"
        steps:
          - checkout: self
          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/scripts/toolchain/install-packer.ps1"
            displayName: "Install the pinned Packer"
          - pwsh: |
              $PSNativeCommandUseErrorActionPreference = $true
              & $env:PACKER fmt -check -diff images/agent
              & $env:PACKER validate -syntax-only images/agent/agent.pkr.hcl
            displayName: "packer fmt + validate"

      - deployment: Build
        displayName: "Build, scan and publish the image"
        dependsOn: Check
        condition: and(succeeded(), """ + DEPLOY + """)
        timeoutInMinutes: 120
        environment: production
        strategy:
          runOnce:
            deploy:
              steps:
                - checkout: self
                - pwsh: |
                    & "$(System.DefaultWorkingDirectory)/scripts/toolchain/install-packer.ps1"
                  displayName: "Install the pinned Packer"
                - pwsh: |
""" + IMAGE_BUILD_SCRIPT.replace('\n              ', '\n                    ').replace('              $PSNative', '                    $PSNative', 1) + """                  name: packer
                  displayName: "packer build (skipped if the version exists)"
                  env:
                    PKR_VAR_allowed_ip: $(ADMIN_IP_ADDRESS)
                - publish: "$(Build.ArtifactStagingDirectory)/agent-image"
                  artifact: agent-image-evidence
                  condition: and(succeeded(), eq(variables['packer.built'], 'true'))
"""


# Canada Central chain (always in the YAML)
out += '''
  # ---------------------------------------------------------------------
  # Canada Central chain: shared/cnc (Network Watcher), then prod-dr, the
  # pre-staged Disaster Recovery copy of prod. Independent of West US:
  # on a normal merge that also ran the West US chain, prod-dr waits for
  # test to succeed (so it only gets changes test has already taken), but
  # when West US wasn't touched - or on a DR-only run - it doesn't wait.
  # ---------------------------------------------------------------------
'''
out += build_image_stage()
out += '''
  # Shared CI/CD Canada Central - TIER 0 (stage 08d): Canada Central's
  # pipeline runners (pool, pipeline identity, and the Dev Center and
  # project both pools use). PC agent only, as the owner. Its apply waits
  # for Build agent image (stage 08e); nothing waits for it.
'''
out += plan_stage('SharedCicdCnc', 'Shared CI/CD Canada Central (tier 0)', 'sharedCicdCncDir', 'shared-cicd-cnc.tfstate',
                  ['Validate', 'DetectChanges'], f"and(succeeded(), eq({flag('cicdcnc')}, 'true'))", home='cnc')
out += '\n' + apply_stage('SharedCicdCnc', 'Shared CI/CD Canada Central (tier 0)', 'sharedCicdCncDir', 'shared-cicd-cnc.tfstate', 'production', 'manual approval gate', home='cnc', wait_for='BuildAgentImage')
out += '\n'
out += plan_stage('SharedCnc', 'Shared Canada Central', 'sharedCncDir', 'shared-cnc.tfstate',
                  ['Validate', 'DetectChanges'], f"and(succeeded(), eq({flag('cnc')}, 'true'))", home='cnc', env=SHARED_REGION_ENV, groups=[CONTACTS_GROUP])
out += '\n' + apply_stage('SharedCnc', 'Shared Canada Central', 'sharedCncDir', 'shared-cnc.tfstate', 'production', 'manual approval gate', home='cnc', env=SHARED_REGION_ENV, groups=[CONTACTS_GROUP])

cnc_first = first('cnc', 'SharedCnc')
out += '''
  - stage: PlanProdDR
    displayName: "Plan Prod DR (dry run)"
    dependsOn:
      - DetectChanges
      - PlanSharedCnc
      - ApplySharedCnc
      - ${{ if not(parameters.drOnly) }}:
          - PlanTest
          - ApplyTest
    # Shared Canada Central succeeded (or had nothing to apply), AND the
    # West US chain is either not part of this run, or this is a PR (dry
    # run: no waiting), or test was planned and applied successfully.
    ${{ if parameters.drOnly }}:
      condition: ''' + cnc_first + '''
    ${{ else }}:
      condition: and(''' + cnc_first + f''', or(ne({flag('wus')}, 'true'), {PR}, and(eq(dependencies.PlanTest.result, 'Succeeded'), in(dependencies.ApplyTest.result, 'Succeeded', 'Skipped'))))
    variables:
      - group: ''' + CONTACTS_GROUP + '''
''' + pool_block('    ', 'cnc') + '''
    jobs:
      - job: TerraformPlan
        steps:
''' + agent_setup('          ', 'cnc') + secrets_placeholders('          ') + '''
          - pwsh: |
''' + plan_script('prodDrDir', 'prod-dr.tfstate', 'cnc', '              ') + '''
            name: plan
            displayName: "terraform init + plan (prod dr)"
            env:
              TF_VAR_prod_secret_values: $(prodSecretValues)
              TF_VAR_admin_ip_address: $(ADMIN_IP_ADDRESS)
''' + lock_check('prodDrDir', '  ') + drift_list('prodDrDir', '  ') + '''
          - publish: "$(prodDrDir)/tfplan"
            artifact: tfplan-ProdDR
'''
out += '\n' + apply_stage('ProdDR', 'Prod DR', 'prodDrDir', 'prod-dr.tfstate', 'production', 'manual approval gate', post_steps=PROD_DR_CHECK, home='cnc', secrets=True, env=ADMIN_ENV, groups=[CONTACTS_GROUP])
out += deploy_review_app_dr_stage('  ').rstrip(chr(10)) + chr(10)

# SQL alias chain (always in the YAML, including DR-only runs)
out += '''
  # ---------------------------------------------------------------------
  # SQL alias: which server prod's fixed database address
  # (sqlalias-iaclab-prod.database.windows.net) points at. Its own chain,
  # waiting for nothing: planning it reads no region, so a failover PR
  # that moves the alias to Canada Central runs while West US is down,
  # and vice versa.
  # ---------------------------------------------------------------------
'''
out += plan_stage('SharedSqlAlias', 'Shared SQL Alias', 'sharedSqlAliasDir', 'shared-sqlalias.tfstate',
                  ['Validate', 'DetectChanges'], f"and(succeeded(), eq({flag('sqlalias')}, 'true'))")
out += '\n' + apply_stage('SharedSqlAlias', 'Shared SQL Alias', 'sharedSqlAliasDir', 'shared-sqlalias.tfstate', 'production', 'manual approval gate', post_steps=ALIAS_CHECK)

out += release_lock_stage()

# ---- Access checks (stage 08g-1, owner 2026-10-11): a continuous control
# ---- test on every run - PR dry runs, deploys and the nightly drift run.
# ---- It proves, from the pipeline identity itself, the separation of
# ---- duties tier 0 is built on: it cannot touch tier 0's state, cannot
# ---- grant roles, and cannot change identities or runners. Read-only;
# ---- runs only on a pool (on the PC the owner CAN do all of this).
STATE_ACCOUNTS = ['stiaclabtfstated4zp8b', 'stiaclabtfstatewus', 'stiaclabtfstatecnc']
TIER0_STATE = [('tfstate', 'shared-identity.tfstate'), ('tfstate-wus', 'shared-cicd-wus.tfstate'), ('tfstate-cnc', 'shared-cicd-cnc.tfstate')]
TIER1_PROBE = ('stiaclabtfstated4zp8b', 'tfstate', 'shared-subscription.tfstate')
DEPLOYER_EXCLUSIONS = [
    'Microsoft.ManagedIdentity/userAssignedIdentities/write', 'Microsoft.ManagedIdentity/userAssignedIdentities/delete',
    'Microsoft.ManagedIdentity/userAssignedIdentities/*/write', 'Microsoft.ManagedIdentity/userAssignedIdentities/*/delete',
    'Microsoft.ManagedIdentity/userAssignedIdentities/*/action',
    'Microsoft.DevOpsInfrastructure/*/write', 'Microsoft.DevOpsInfrastructure/*/delete', 'Microsoft.DevOpsInfrastructure/*/action',
    'Microsoft.DevCenter/*/write', 'Microsoft.DevCenter/*/delete', 'Microsoft.DevCenter/*/action',
]
# Stage 07 (PR 07-4b): the only identities the pipeline may attach - Managed
# Identity Operator on each of these, nowhere else (terraform/shared/identity,
# workload-roles.tf). Object IDs of the pipeline identities, and the role's ID.
PIPELINE_PRINCIPALS = {'wus': '00000000-0000-0000-0000-000000000001', 'cnc': '00000000-0000-0000-0000-000000000003'}
OPERATOR_ROLE = 'f1a07417-d97a-45cb-824c-7a7467783830'  # Managed Identity Operator
ATTACHABLE_IDENTITIES = [
    f'/subscriptions/{SUBSCRIPTION_GUID}/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-review-prod-wus',
    f'/subscriptions/{SUBSCRIPTION_GUID}/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-review-prod-cnc',
    f'/subscriptions/{SUBSCRIPTION_GUID}/resourceGroups/rg-iaclab-dev-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-matter-dev-wus',
    f'/subscriptions/{SUBSCRIPTION_GUID}/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-matter-prod-wus',
]


def access_checks_stage():
    tier0 = ', '.join(f"@('{a}', '{c}', '{k}')" for a in STATE_ACCOUNTS for c, k in TIER0_STATE)
    excl = ', '.join(f"'{x}'" for x in DEPLOYER_EXCLUSIONS)
    principals = ', '.join(f"'{x}'" for x in PIPELINE_PRINCIPALS.values())
    attachable = ', '.join(f"'{x.lower()}'" for x in ATTACHABLE_IDENTITIES)
    a, c, k = TIER1_PROBE
    return f"""
  # ---------------------------------------------------------------------
  # Access checks: the pipeline identity proves its own limits (separation
  # of duties, NIST 800-53 AC-5 / AC-6). Fails the run if it can read a
  # tier-0 state file, holds a role-granting permission, lacks the
  # deployer role's exclusions, or may attach any identity but the four
  # stage 07 workload identities. Every run, in parallel with the plans.
  # ---------------------------------------------------------------------
  - stage: AccessChecks
    displayName: "Access checks (the pipeline identity's own limits)"
    dependsOn: Validate
{pool_block('    ', 'any')}
    jobs:
      - job: Check
        steps:
{agent_setup('          ', 'any')}          - pwsh: |
              $failed = @()
              # 1. Tier-0 state: every copy must be REFUSED (403). "Not
              #    found" would mean the read was allowed.
              foreach ($t in @({tier0})) {{
                  $acct, $ctr, $key = $t
                  $out = az storage blob show --auth-mode login --account-name $acct --container-name $ctr --name $key --query name -o tsv 2>&1
                  if ($LASTEXITCODE -eq 0) {{ $failed += "CAN READ tier-0 state $acct/$ctr/$key" }}
                  # A refusal is a 403: Azure Storage's own codes, or the
                  #    Azure CLI's wording for them ("You do not have the
                  #    required permissions..."). Not found is a 404
                  #    (BlobNotFound) - a failure, as it means read was allowed.
                  elseif ("$out" -match 'AuthorizationPermissionMismatch|AuthorizationFailure|not authorized|You do not have the required permissions') {{ Write-Host "refused, as required: $acct/$ctr/$key" }}
                  else {{ $failed += "unexpected answer for $acct/$ctr/$key (not a refusal): $("$out".Trim())" }}
                }}
              # 2. Control: a tier-1 state file must be readable, or check 1
              #    proves nothing.
              az storage blob show --auth-mode login --account-name {a} --container-name {c} --name {k} --query name -o tsv | Out-Null
              if ($LASTEXITCODE -ne 0) {{ $failed += "control failed: cannot read tier-1 state {a}/{c}/{k}" }} else {{ Write-Host "readable, as required: {a}/{c}/{k}" }}
              # 3. Effective permissions at the subscription (Azure's own
              #    answer for this identity): no role-granting, and every
              #    "*" grant carries the deployer role's exclusions.
              $perms = az rest --method get --url "https://management.azure.com/subscriptions/{SUBSCRIPTION_GUID}/providers/Microsoft.Authorization/permissions?api-version=2022-04-01" | ConvertFrom-Json
              if ($LASTEXITCODE -ne 0 -or -not $perms.value) {{ $failed += 'could not read the effective permissions' }}
              foreach ($p in @($perms.value)) {{
                  foreach ($a in @($p.actions)) {{
                      if ($a -match '^(\\*|Microsoft\\.Authorization/(\\*|roleAssignments/.*|\\*/write))$') {{
                          if ($a -eq '*') {{
                              $missing = @({excl}) | Where-Object {{ $_ -notin @($p.notActions) }}
                              if ($missing) {{ $failed += "'*' granted without the deployer exclusions: $($missing -join ', ')" }}
                              if ('Microsoft.Authorization/*/Write' -notin @($p.notActions)) {{ $failed += "'*' granted without excluding Microsoft.Authorization writes" }}
                          }} else {{ $failed += "role-granting permission held: $a" }}
                      }}
                  }}
              }}
              if (-not $failed) {{ Write-Host "Effective permissions: no role-granting; identities, pools and Dev Centers excluded." }}
              # 4. Managed Identity Operator (attach an identity): each
              #    pipeline identity holds it on exactly the four stage 07
              #    workload identities - no other identity, no wider scope,
              #    none missing (so an empty answer can't pass). ($principal,
              #    not $pid: PowerShell's $PID is read-only.)
              $allowed = @({attachable})
              foreach ($principal in @({principals})) {{
                  $ra = az rest --method get --url "https://management.azure.com/subscriptions/{SUBSCRIPTION_GUID}/providers/Microsoft.Authorization/roleAssignments?api-version=2022-04-01&`$filter=principalId eq '$principal'" | ConvertFrom-Json
                  if ($LASTEXITCODE -ne 0) {{ $failed += "could not read the role assignments of $principal"; continue }}
                  $scopes = @($ra.value | Where-Object {{ $_.properties.roleDefinitionId -like '*/{OPERATOR_ROLE}' }} | ForEach-Object {{ $_.properties.scope.ToLower() }})
                  foreach ($s in $scopes) {{ if ($s -notin $allowed) {{ $failed += "$principal may attach identities at $s (allowed: the four stage 07 workload identities only)" }} }}
                  foreach ($s in $allowed) {{ if ($s -notin $scopes) {{ $failed += "$principal lacks Managed Identity Operator on $s (tier 0, shared/identity workload-roles.tf)" }} }}
                  Write-Host "Managed Identity Operator for ${{principal}}: $($scopes.Count) assignment(s), on exactly the four stage 07 workload identities."
              }}
              if ($failed) {{
                  foreach ($f in $failed) {{ Write-Host "##vso[task.logissue type=error]$f" }}
                  exit 1
              }}
            displayName: "The pipeline identity can't touch tier 0"
            condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
"""

out += access_checks_stage()

# ---- Publish Evidence (roadmap C3 part 2). After every deploy to main: the
# ---- compliance site with that moment's Azure Policy results, uploaded as a
# ---- dated snapshot to BOTH immutable evidence accounts (module evidence).
EVIDENCE_ACCOUNTS = {'wus': 'stiaclabevidencewus', 'cnc': 'stiaclabevidencecnc'}
out += """
  # ---------------------------------------------------------------------
  # Publish Evidence: after every deploy to main (never on a PR), whether
  # each apply ran, had nothing to do or failed - the evidence records the
  # run either way. Needs Validate (the compliance check) to have passed.
  # Uploads to each region's evidence account separately; a region
  # declared in regions-down.txt is skipped, one failed upload makes the
  # run "succeeded with issues", and only both failing fails the stage.
  # Runs after every apply, so it can never block a deploy.
  # ---------------------------------------------------------------------
  - stage: PublishEvidence
    displayName: "Publish Evidence (immutable snapshot in both regions)"
    dependsOn:
      - Validate
      - DetectChanges
      - BuildAgentImage
      - ApplySharedCicdCnc
      - ApplySharedCnc
      - ApplyProdDR
      - ApplySharedSqlAlias
      - ${{ if not(parameters.drOnly) }}:
          - ApplySharedState
          - ApplySharedSubscription
          - ApplySharedIdentity
          - ApplySharedCicdWus
          - ApplySharedWus
          - ApplyDev
          - ApplyTest
          - ApplyProd
    condition: and(not(canceled()), eq(dependencies.Validate.result, 'Succeeded'), """ + DEPLOY + """)
""" + pool_block('    ', 'any') + """
    jobs:
      - job: Publish
        variables:
          # The public edition's leak check (showcase S-4c).
          - group: """ + CONTACTS_GROUP + """
          # Set only when this run built a new agent image (stage 08e).
          - name: imageBuilt
            value: $[ stageDependencies.BuildAgentImage.Build.outputs['Build.packer.built'] ]
          - name: imageVersion
            value: $[ stageDependencies.BuildAgentImage.Build.outputs['Build.packer.imageVersion'] ]
        steps:
          - checkout: self
            fetchDepth: 0
""" + agent_setup('          ', 'any') + """          # If Azure Policy can't be read, publish anyway: GEN-POLICY then
          # says the results weren't available for this snapshot.
          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Export-PolicyResults.ps1" -OutPath "$(Agent.TempDirectory)/policy-results.json"
            displayName: "Export Azure Policy results"
            continueOnError: true
          - pwsh: |
              $site = "$(Agent.TempDirectory)/evidence-site"
              $policy = "$(Agent.TempDirectory)/policy-results.json"
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Build-ComplianceSite.ps1" -OutDir $site -PolicyResultsPath $policy
              if (Test-Path $policy) { Copy-Item $policy (Join-Path $site 'policy-results.json') }
            displayName: "Build the evidence site with the policy results"
          # A new agent image's software bill of materials and vulnerability
          # report (stage 08e), stored with this snapshot.
          - download: current
            artifact: agent-image-evidence
            condition: and(succeeded(), eq(variables['imageBuilt'], 'true'))
          - pwsh: |
              $to = Join-Path "$(Agent.TempDirectory)/evidence-site" "agent-image/$(imageVersion)"
              New-Item -ItemType Directory -Force $to | Out-Null
              Copy-Item -Recurse "$(Pipeline.Workspace)/agent-image-evidence/*" $to
              Write-Host "Agent image $(imageVersion): SBOM and vulnerability report added to the snapshot."
            displayName: "Add the agent image's SBOM and scan report"
            condition: and(succeeded(), eq(variables['imageBuilt'], 'true'))
          - pwsh: |
              $site = "$(Agent.TempDirectory)/evidence-site"
              # <date>-build<id>-<commit> (owner-approved); a re-run gets its
              # own folder - immutable blobs can't be overwritten.
              $snap = '{0}-build{1}-{2}' -f (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd'), '$(Build.BuildId)', '$(Build.SourceVersion)'.Substring(0, 7)
              if ([int]'$(System.JobAttempt)' -gt 1) { $snap += '-attempt$(System.JobAttempt)' }
              $down = @()
              if (Test-Path regions-down.txt) { $down = @(Get-Content regions-down.txt | ForEach-Object { ($_ -replace '#.*', '').Trim() } | Where-Object { $_ }) }
              $stored = @(); $failed = @()
              foreach ($r in @(""" + ', '.join(f"'{k}'" for k in EVIDENCE_ACCOUNTS) + """)) {
                  $account = 'stiaclabevidence' + $r
                  if ($r -in $down) { Write-Host "##vso[task.logissue type=warning]regions-down.txt declares $r down: snapshot $snap not stored in $account."; $failed += $r; continue }
                  az storage blob upload-batch --auth-mode login --account-name $account --destination compliance-evidence --destination-path $snap --source $site --no-progress --only-show-errors -o none
                  if ($LASTEXITCODE -eq 0) { $stored += $account; Write-Host "Snapshot $snap stored in $account (immutable for 365 days)." }
                  else { Write-Host "##vso[task.logissue type=warning]Upload of $snap to $account failed."; $failed += $r }
              }
              if (-not $stored) { Write-Host "##vso[task.logissue type=error]Snapshot $snap was stored in no region."; exit 1 }
              if ($failed) { Write-Host "##vso[task.complete result=SucceededWithIssues;]Stored in $($stored -join ', ') only." }
              Write-Host "Auditor link: scripts/New-AuditorLink.ps1 -Snapshot $snap"
              Write-Host "##vso[task.setvariable variable=snap]$snap"
            displayName: "Upload the snapshot to both evidence accounts"
          # Showcase S-4c (owner, 2026-10-27): the public edition, with this
          # deploy's policy results, refreshed by every deploy - the review
          # app serves the newest from public-showcase (its read role covers
          # that container alone). Leak-checked first; a hit fails the stage
          # and the app keeps the last good copy. Each file under
          # site/<snapshot>/, then the manifest (every file's SHA-256, which
          # the app checks) last, as the sign that the snapshot is complete.
          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Build-ComplianceSite.ps1" -OutDir "$(Agent.TempDirectory)/public-site" -Edition Public -PolicyResultsPath "$(Agent.TempDirectory)/policy-results.json"
            displayName: "Build the public edition with the policy results"
          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Test-PublicEdition.ps1" -SiteDir "$(Agent.TempDirectory)/public-site"
              exit $LASTEXITCODE
            displayName: "Public edition: nothing that must not be published (leak check)"
""" + LEAK_ENV + """          - pwsh: |
              $site = "$(Agent.TempDirectory)/public-site"
              $snap = '$(snap)'
              $files = @(Get-ChildItem -LiteralPath $site -Recurse -File | Sort-Object FullName | ForEach-Object {
                  [ordered]@{ path = [IO.Path]::GetRelativePath($site, $_.FullName) -replace '\\\\', '/'; sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLower() }
              })
              $manifest = "$(Agent.TempDirectory)/public-manifest.json"
              [IO.File]::WriteAllText($manifest, ([ordered]@{ snapshot = $snap; edition = 'public'; commit = '$(Build.SourceVersion)'; files = $files } | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
              $down = @()
              if (Test-Path regions-down.txt) { $down = @(Get-Content regions-down.txt | ForEach-Object { ($_ -replace '#.*', '').Trim() } | Where-Object { $_ }) }
              $stored = @()
              foreach ($r in @(""" + ', '.join(f"'{k}'" for k in EVIDENCE_ACCOUNTS) + """)) {
                  $account = 'stiaclabevidence' + $r
                  if ($r -in $down) { Write-Host "##vso[task.logissue type=warning]regions-down.txt declares $r down: the public edition $snap is not in $account."; continue }
                  az storage blob upload-batch --auth-mode login --account-name $account --destination public-showcase --destination-path "site/$snap" --source $site --no-progress --only-show-errors -o none
                  if ($LASTEXITCODE -eq 0) { az storage blob upload --auth-mode login --account-name $account --container-name public-showcase --name "site/$snap.json" --file $manifest --no-progress --only-show-errors -o none }
                  if ($LASTEXITCODE -eq 0) { $stored += $account; Write-Host "Public edition $snap ($($files.Count) files) stored in $account/public-showcase." }
                  else { Write-Host "##vso[task.logissue type=warning]The public edition $snap could not be stored in ${account}: the app there keeps its last good copy." }
              }
              if (-not $stored) { Write-Host "##vso[task.complete result=SucceededWithIssues;]The public edition was stored in no region." }
            displayName: "Upload the public edition to both evidence accounts"
"""


# ---- Drift Report (roadmap C4). The nightly scheduled run only: every
# ---- chain was planned (Detect Changes treats a schedule like runAll) and
# ---- nothing applied. Reads each plan's result and hasChanges output.
DRIFT_ROOTS = [  # (stage id, display, West US-or-region-less: left out of drOnly YAML)
    ('SharedState', 'shared/state', True), ('SharedSubscription', 'shared/subscription', True),
    ('SharedIdentity', 'shared/identity', True),
    ('SharedCicdWus', 'shared/cicd-wus', True), ('SharedCicdCnc', 'shared/cicd-cnc', False),
    ('SharedWus', 'shared/wus', True), ('Dev', 'environments/dev', True),
    ('Test', 'environments/test', True), ('Prod', 'environments/prod', True),
    ('SharedCnc', 'shared/cnc', False), ('ProdDR', 'environments/prod-dr', False),
    ('SharedSqlAlias', 'shared/sqlalias', False),
]
dep_always = ''.join(f'      - Plan{s}' + chr(10) for s, d, g in DRIFT_ROOTS if not g)
dep_wus = ''.join(f'          - Plan{s}' + chr(10) for s, d, g in DRIFT_ROOTS if g)
def _vars(guarded, ind):
    return ''.join(
        f"{ind}{kind}_{s}: $[ stageDependencies.Plan{s}.TerraformPlan.{expr} ]" + chr(10)
        for s, d, g in DRIFT_ROOTS if g == guarded
        for kind, expr in (('res', 'result'), ('chg', "outputs['plan.hasChanges']")))
roots_ps = ', '.join(f"@('{s}', '{d}')" for s, d, g in DRIFT_ROOTS)
out += """
  # ---------------------------------------------------------------------
  # Drift Report: the nightly run's verdict. A root whose plan has changes
  # has DRIFTED (main is what's deployed, so the difference was made
  # outside Terraform); a root whose plan failed couldn't be checked. Both
  # fail the run. A skipped root (its region declared down in
  # regions-down.txt) is a warning. What to do: docs/01-cicd-setup.md,
  # "Nightly drift detection".
  # ---------------------------------------------------------------------
  - stage: DriftReport
    displayName: "Drift Report (nightly: does Azure still match the code?)"
    dependsOn:
""" + dep_always + """      - ${{ if not(parameters.drOnly) }}:
""" + dep_wus + """    condition: and(not(canceled()), """ + SCHEDULE + """)
""" + pool_block('    ', 'any') + """
    jobs:
      - job: Report
        variables:
""" + _vars(False, '          ') + """          ${{ if not(parameters.drOnly) }}:
""" + _vars(True, '            ') + """        steps:
          - checkout: self
            fetchDepth: 1
""" + agent_setup('          ', 'any', login=False) + """          - pwsh: |
              $drifted = @(); $failed = @()
              foreach ($root in @(""" + roots_ps + """)) {
                  $id, $name = $root
                  $res = [Environment]::GetEnvironmentVariable("RES_$id")
                  $chg = [Environment]::GetEnvironmentVariable("CHG_$id")
                  if ($res -eq 'Succeeded' -and $chg -eq 'true') { $drifted += $name; Write-Host "DRIFT     $name" }
                  elseif ($res -eq 'Succeeded') { Write-Host "no drift  $name" }
                  elseif ($res -in @('Skipped', '') -or $res -like '$(*') { Write-Host "##vso[task.logissue type=warning]$name was not checked (its chain was skipped - region declared down, or a tier-0 root while the owner's PC was offline)." }
                  else { $failed += $name; Write-Host "##vso[task.logissue type=error]$name could not be checked: its plan $res." }
              }
              if ($drifted) { Write-Host "##vso[task.logissue type=error]Drift in: $($drifted -join ', '). Azure no longer matches the code - see the Drift steps in those Plan stages for the resources, and docs/01-cicd-setup.md (Nightly drift detection) for what to do." }
              if ($drifted -or $failed) { exit 1 }
              Write-Host "No drift: every checked root matches the code."
            displayName: "Which roots drifted?"
            env:
""" + ''.join(f"              RES_{s}: $(res_{s})" + chr(10) + f"              CHG_{s}: $(chg_{s})" + chr(10) for s, d, g in DRIFT_ROOTS) + """
      # State replicas (ADR-0013): every state file in its home container
      # must have an identical copy (same Content-MD5) in the other two
      # accounts. A replica that differs or is missing fails the run; an
      # account in a region declared down (regions-down.txt) is skipped
      # with a warning. Listing is all it needs: names and hashes, never
      # contents (listing is allowed even on tier-0 paths).
      - job: Replicas
        displayName: "State replicas match their home"
        steps:
          - checkout: self
            fetchDepth: 1
""" + agent_setup('          ', 'any') + """          - pwsh: |
              $down = @(Get-Content regions-down.txt | ForEach-Object { ($_ -replace '#.*', '').Trim() } | Where-Object { $_ })
              $accounts = @(""" + ', '.join(f"@('{a}', '{r}')" for a, c, r in [('stiaclabtfstated4zp8b', 'tfstate', 'ncus'), ('stiaclabtfstatewus', 'tfstate-wus', 'wus'), ('stiaclabtfstatecnc', 'tfstate-cnc', 'cnc')]) + """)
              $homes = @(""" + ', '.join(f"@('{c}', '{a}', '{r}')" for a, c, r in [('stiaclabtfstated4zp8b', 'tfstate', 'ncus'), ('stiaclabtfstatewus', 'tfstate-wus', 'wus'), ('stiaclabtfstatecnc', 'tfstate-cnc', 'cnc')]) + """)
              function Get-Hashes($account, $container) {
                  $json = az storage blob list --auth-mode login --account-name $account --container-name $container --query "[].{n:name, md5:properties.contentSettings.contentMd5}" -o json --only-show-errors
                  if ($LASTEXITCODE) { return $null }
                  $h = @{}; foreach ($b in ($json | ConvertFrom-Json)) { $h[$b.n] = $b.md5 }; $h
              }
              $problems = @()
              foreach ($entry in $homes) {
                  $container, $homeAccount, $homeRegion = $entry
                  if ($homeRegion -in $down) { Write-Host "##vso[task.logissue type=warning]$container not checked: its home region $homeRegion is declared down."; continue }
                  $source = Get-Hashes $homeAccount $container
                  if ($null -eq $source) { $problems += "$container`: its home $homeAccount could not be listed"; continue }
                  foreach ($acct in $accounts) {
                      $account, $region = $acct
                      if ($account -eq $homeAccount) { continue }
                      if ($region -in $down) { Write-Host "##vso[task.logissue type=warning]$account/$container not checked: region $region is declared down."; continue }
                      $replica = Get-Hashes $account $container
                      if ($null -eq $replica) { $problems += "$account/$container could not be listed"; continue }
                      $differ = @($source.Keys | Where-Object { $replica[$_] -ne $source[$_] })
                      if ($differ) { $problems += "$account/$container differs from its home for: $($differ -join ', ')" }
                      else { Write-Host "match     $account/$container ($($source.Count) files)" }
                  }
              }
              if ($problems) {
                  foreach ($p in $problems) { Write-Host "##vso[task.logissue type=error]State replica: $p." }
                  Write-Host "##vso[task.logissue type=error]A state replica differs from its home: the next apply of that root copies it again; see terraform/shared/state/README.md (How the copies stay current)."
                  exit 1
              }
              Write-Host "Every state replica matches its home."
            displayName: "Do the state replicas match their home?"

      # Legal holds (stage 07, ADR-0014): every live matter's container
      # must carry exactly the hold its register says - placed with the
      # register's tag, or none. Terraform's plan can't see this: a hold is
      # an action, not a resource it reads back. Read-only (Azure Resource
      # Manager). The matter accounts are in West US: skipped with a
      # warning while regions-down.txt declares it down.
      - job: Holds
        displayName: "Legal holds match the register"
        steps:
          - checkout: self
            fetchDepth: 1
""" + agent_setup('          ', 'any') + """          - pwsh: |
              $down = @(Get-Content regions-down.txt | ForEach-Object { ($_ -replace '#.*', '').Trim() } | Where-Object { $_ })
              if ('wus' -in $down) { Write-Host "##vso[task.logissue type=warning]Legal holds not checked: West US is declared down."; exit 0 }
              $failed = $false
              foreach ($e in @('dev', 'prod')) {
                  if (-not (Test-Path "terraform/environments/$e-matters.json")) { Write-Host "$e has no matter register yet."; continue }
                  & "$(System.DefaultWorkingDirectory)/scripts/Sync-MatterDocuments.ps1" -Environment $e -Mode CheckHolds
                  if ($LASTEXITCODE) { $failed = $true }
              }
              if ($failed) { Write-Host "##vso[task.logissue type=error]A legal hold differs from its register: a hold is placed or released only by PR (SOD-07) - see terraform/modules/matter-storage/README.md (Legal holds)."; exit 1 }
            displayName: "Do the legal holds match the register?"
            condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))

      # Disposed matters (stage 07, design section 6.4): every matter the
      # register says is disposed is crypto-shredded - container deleted
      # (soft-deleted for 7 days: a warning until Azure removes it),
      # encryption scope disabled, key deleted. Read-only. Skipped with a
      # warning while regions-down.txt declares West US down.
      - job: Disposed
        displayName: "Closed matters are gone"
        steps:
          - checkout: self
            fetchDepth: 1
""" + agent_setup('          ', 'any') + """          - pwsh: |
              $down = @(Get-Content regions-down.txt | ForEach-Object { ($_ -replace '#.*', '').Trim() } | Where-Object { $_ })
              if ('wus' -in $down) { Write-Host "##vso[task.logissue type=warning]Disposed matters not checked: West US is declared down."; exit 0 }
              $failed = $false
              foreach ($e in @('dev', 'prod')) {
                  if (-not (Test-Path "terraform/environments/$e-matters.json")) { Write-Host "$e has no matter register yet."; continue }
                  & "$(System.DefaultWorkingDirectory)/scripts/Sync-MatterDocuments.ps1" -Environment $e -Mode CheckDisposed
                  if ($LASTEXITCODE) { $failed = $true }
              }
              if ($failed) { Write-Host "##vso[task.logissue type=error]A disposed matter is not fully gone: see terraform/modules/matter-storage/README.md (Disposition)."; exit 1 }
            displayName: "Are the disposed matters' container, scope and key gone?"
            condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))

      # Azure Policy (owner, 2026-10-21): every finding of our report-only
      # assignments (pa-iaclab-*, exactly what GEN-POLICY counts) must be
      # fixed or exempted by PR - an exempted one reports "Exempt", not
      # "NonCompliant". Catches a new resource whose policy consequences a
      # PR missed (stages 07-7a/07-8, 21 findings on 2026-10-21). Policies
      # assigned by the organization above this subscription are not ours
      # and are left out. Azure evaluates a new resource within about 30
      # minutes, and re-scans everything once a day.
      - job: Policy
        displayName: "Our policy findings are fixed or exempted"
        steps:
          - checkout: self
            fetchDepth: 1
""" + agent_setup('          ', 'any') + """          - pwsh: |
              $json = az policy state list --filter "complianceState eq 'NonCompliant'" --top 5000 --query "[?starts_with(policyAssignmentName, 'pa-iaclab-')].{resource:resourceId, policy:policyDefinitionName, reference:policyDefinitionReferenceId, assignment:policyAssignmentName, evaluated:timestamp}" -o json --only-show-errors
              if ($LASTEXITCODE) { Write-Host "##vso[task.logissue type=error]Azure Policy's results could not be read."; exit 1 }
              $states = @($json | ConvertFrom-Json)
              if (-not $states) { Write-Host "No open findings: every pa-iaclab-* result is compliant or exempted by PR."; exit 0 }
              foreach ($g in ($states | Group-Object { $_.resource.Split('/')[-1] + ' | ' + ($_.reference ?? $_.policy) })) {
                  $assignments = ($g.Group | ForEach-Object { $_.assignment -replace '^pa-iaclab-(audit-)?' } | Sort-Object -Unique) -join ', '
                  Write-Host "##vso[task.logissue type=error]Policy finding: $($g.Name) ($assignments; evaluated $(($g.Group | Select-Object -First 1).evaluated))."
              }
              Write-Host "##vso[task.logissue type=error]$($states.Count) open finding(s) in our audit assignments: fix the resource, or exempt it with a stated reason by PR (terraform/shared/subscription/exemptions.tf)."
              exit 1
            displayName: "Are all our policy findings fixed or exempted?"
            condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))

      # SQL firewalls (IR-2026-001, owner 2026-10-22): a server's firewall
      # rules are its children, and a plan sees only the ones Terraform
      # manages - the rule the Azure portal's Query editor added for an
      # ETSU administrator on 2026-10-21 was invisible to the drift run.
      # Every rule on every SQL server in the subscription must be one
      # Terraform makes: allow-admin-pc (modules/database). The subnets'
      # access is virtual network rules, which Azure lists separately.
      # Names only - never an address. Read-only; a server in a region
      # declared down in regions-down.txt is skipped with a warning.
      - job: SqlFirewall
        displayName: "SQL firewall rules are only Terraform's"
        steps:
          - checkout: self
            fetchDepth: 1
""" + agent_setup('          ', 'any') + """          - pwsh: |
              $allowed = @('allow-admin-pc')
              $regions = @{ westus = 'wus'; canadacentral = 'cnc' }
              $down = @(Get-Content regions-down.txt | ForEach-Object { ($_ -replace '#.*', '').Trim() } | Where-Object { $_ })
              $servers = @(az sql server list --query "[].{name:name, rg:resourceGroup, location:location}" -o json --only-show-errors | ConvertFrom-Json)
              if ($LASTEXITCODE) { Write-Host "##vso[task.logissue type=error]The SQL servers could not be listed."; exit 1 }
              $found = 0
              foreach ($server in $servers) {
                  if ($regions[$server.location] -in $down) { Write-Host "##vso[task.logissue type=warning]$($server.name) not checked: its region is declared down."; continue }
                  $names = @(az sql server firewall-rule list --resource-group $server.rg --server $server.name --query "[].name" -o json --only-show-errors | ConvertFrom-Json)
                  if ($LASTEXITCODE) { Write-Host "##vso[task.logissue type=error]$($server.name): firewall rules could not be read."; $found++; continue }
                  foreach ($name in ($names | Where-Object { $_ -notin $allowed })) {
                      Write-Host "##vso[task.logissue type=error]$($server.name): firewall rule '$name' was not made by Terraform."
                      $found++
                  }
                  Write-Host "$($server.name): $($names.Count) rule(s) checked."
              }
              if ($found) { Write-Host "##vso[task.logissue type=error]Remove it by PR (see IR-2026-001: terraform/environments/prod/main.tf) and find out who added it (Activity Log: Microsoft.Sql/servers/firewallRules/write)."; exit 1 }
              Write-Host "Every SQL firewall rule is one Terraform makes."
            displayName: "Are all SQL firewall rules Terraform's?"
            condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))

      # Showcase S-4c (owner, 2026-10-27; design docs/design-showcase.md
      # section 8): the public posture - Azure Policy for every assignment
      # that applies to the subscription (ours by name, the rest counted and
      # disclosed) and every check above - as one write-once file in
      # public-showcase in both evidence accounts. After the checks, so it
      # reports them; whatever they returned, it publishes, because a
      # failure is part of the posture. Leak-checked before upload.
      - job: PublicPosture
        displayName: "Publish the public posture"
        dependsOn: [Report, Replicas, Holds, Disposed, Policy, SqlFirewall]
        condition: not(canceled())
        variables:
          - group: """ + CONTACTS_GROUP + """
          - name: resReport
            value: $[ dependencies.Report.result ]
          - name: resReplicas
            value: $[ dependencies.Replicas.result ]
          - name: resHolds
            value: $[ dependencies.Holds.result ]
          - name: resDisposed
            value: $[ dependencies.Disposed.result ]
          - name: resPolicy
            value: $[ dependencies.Policy.result ]
          - name: resSqlFirewall
            value: $[ dependencies.SqlFirewall.result ]
        steps:
          - checkout: self
            fetchDepth: 1
""" + agent_setup('          ', 'any') + """          - pwsh: |
              $name = '{0}-build{1}' -f (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd'), '$(Build.BuildId)'
              if ([int]'$(System.JobAttempt)' -gt 1) { $name += '-attempt$(System.JobAttempt)' }
              $checks = 'Drift Report=$(resReport);State replicas match their home=$(resReplicas);Legal holds match the register=$(resHolds);Closed matters are gone=$(resDisposed);Our policy findings are fixed or exempted=$(resPolicy);SQL firewall rules are only Terraform''s=$(resSqlFirewall)'
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Export-PublicPosture.ps1" -OutPath "$(Agent.TempDirectory)/posture/$name.json" -Run '$(Build.BuildNumber)' -Commit '$(Build.SourceVersion)' -Checks $checks
              Write-Host "##vso[task.setvariable variable=postureName]$name"
            displayName: "Write the posture file"
            condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
          - pwsh: |
              & "$(System.DefaultWorkingDirectory)/compliance/tools/Test-PublicEdition.ps1" -SiteDir "$(Agent.TempDirectory)/posture"
              exit $LASTEXITCODE
            displayName: "The posture: nothing that must not be published (leak check)"
            condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
""" + LEAK_ENV + """          - pwsh: |
              $file = "$(Agent.TempDirectory)/posture/$(postureName).json"
              $down = @(Get-Content regions-down.txt | ForEach-Object { ($_ -replace '#.*', '').Trim() } | Where-Object { $_ })
              $stored = @()
              foreach ($r in @(""" + ', '.join(f"'{k}'" for k in EVIDENCE_ACCOUNTS) + """)) {
                  $account = 'stiaclabevidence' + $r
                  if ($r -in $down) { Write-Host "##vso[task.logissue type=warning]regions-down.txt declares $r down: the posture is not in $account."; continue }
                  az storage blob upload --auth-mode login --account-name $account --container-name public-showcase --name "posture/$(postureName).json" --file $file --no-progress --only-show-errors -o none
                  if ($LASTEXITCODE -eq 0) { $stored += $account; Write-Host "Posture $(postureName) stored in $account/public-showcase (write-once, 365 days)." }
                  else { Write-Host "##vso[task.logissue type=warning]The posture could not be stored in $account." }
              }
              if (-not $stored) { Write-Host "##vso[task.logissue type=error]The posture was stored in no region."; exit 1 }
            displayName: "Upload the posture to both evidence accounts"
            condition: and(succeeded(), eq(variables['Agent.OS'], 'Linux'))
"""


if '--check' in sys.argv:
    with open('azure-pipelines.yml', encoding='utf-8') as f:
        current = f.read().replace('\r\n', '\n')
    if current != out:
        print('azure-pipelines.yml is out of date with scripts/generate-pipeline.py - '
              'run "python scripts/generate-pipeline.py" and commit the result.')
        sys.exit(1)
    print('azure-pipelines.yml matches scripts/generate-pipeline.py.')
else:
    open('azure-pipelines.yml', 'w', encoding='utf-8', newline='\n').write(out)
    print('written', len(out.splitlines()), 'lines')
