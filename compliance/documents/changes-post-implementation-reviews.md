# Post-implementation reviews (failed and emergency changes)

> **Status: populated.** It changes only through pull requests. Started 2026-10-17 ({{link:PROC-CHANGE}} sections 4 and 5).

Every **failed** change is reviewed here within five working days. A failed
change is a deploy run on `main` that fails, or a change that has to be
reversed. So is every **emergency** change, whether or not it succeeded.

A failed change is never repaired by hand: it is fixed forward by another
pull request, named in its review.

## Reviews

### PIR-2026-010: the state accounts refused their update, still naming the destroyed agent subnets (#20261031.12)

| | |
|---|---|
| Change | A manual run of main with runAll (every chain), queued by the assistant after PR 198, 2026-10-31 |
| Run | #20261031.12 |
| What failed | **Apply Shared State**: all four state and archive accounts, "NetworkAclsValidationFailure ... Resource group 'rg-iaclab-cicd-cnc' could not be found" - their firewall rules still named the agent subnets BD-B destroyed. **Build agent image**: Packer found no rg-iaclab-cicd-cnc. **Apply Prod** and **Apply Prod DR**: AnotherOperationInProgress on a subnet (transient). **Apply Shared Identity**: the four grants under prod's flow-log accounts, still locked until prod applies |
| What else happened | Every plan passed, including prod and prod-dr with PR 198's Key Vault grant |
| Impact | None to the site. State was not changed: Azure refused the updates whole |
| Detection | The failed stages, seen by the assistant watching the run |
| Root cause | BD-B destroyed the agent subnets but left them in shared/state's firewall list and left the image stage in the pipeline; Azure validates every rule on each account update |
| Fix | Pull request 199: shared/state's subnet list emptied, the image stage removed; its merge run plans every chain and retries the transient failures |
| Prevent recurrence | Before destroying a resource, every root and stage that names it is found and changed in the same pull request |

### PIR-2026-009: prod and prod-dr could not plan their destroy, refused by Key Vault (#20261031.10)

| | |
|---|---|
| Change | Pull request 197, "Burn-down B: both cloud pools and everything under them; the owner's roles narrowed" (normal) |
| Run | #20261031.10, merge of PR 197, 2026-10-31 |
| What failed | **Plan Prod** and **Plan Prod DR**: 403 "Caller is not authorized" reading prod's matter keys in kv-iaclab-keys-prod-wus and the sql-connection-string secrets. **Apply Shared Identity** failed again on ScopeLocked, as expected: the locks came off later in the same run |
| What else happened | Dev's last resources, both Managed DevOps Pools and everything under them, and every shared root applied. The evidence and archive locks are gone |
| Impact | None to the site: prod was not applied, and it kept serving. The prod-dr copy and prod's leftovers ran one day longer |
| Detection | The failed stages, seen by the assistant watching the run |
| Root cause | BD-B narrowed the owner's standing data roles to the groups that would remain, before the two roots that still held Key Vault keys and secrets had destroyed them. Terraform reads every key and secret on refresh, even in a plan that only destroys |
| Fix | Pull request 198: Key Vault Administrator for the owner on the subscription for the rest of the teardown, removed with the other teardown grants at its end |
| Prevent recurrence | A grant is removed only after every root that reads through it has applied its destroy; scope teardown grants where the deletions cannot take them away |

### PIR-2026-008: the first run on the owner's PC could not deploy the app (#20261031.8)

| | |
|---|---|
| Change | Pull request 194, "Teardown mode: no gates, every job on the owner's PC, a site guard in every plan; prod's plan to F1" (normal) |
| Run | #20261031.8, merge of PR 194, 2026-10-31 |
| What failed | **Deploy the review app (prod)**, step "Download": "Artifact review-app was not found". On the PC agent the review app's build steps, Linux-only by design, skipped themselves, so no package was published |
| What else happened | Everything else succeeded on the PC, the first such run since stage 08: all 12 plans (each passing the new site guard) and Apply Prod, which moved the plan to F1 (W-5 done). The site kept its package and kept serving |
| Impact | None: the app was not redeployed, and its package is the frozen one (W-2) |
| Detection | The failed stage, seen by the assistant watching the run |
| Root cause | Teardown mode moved every job to the PC but left the app's build and deploy stages, which can only work on a Linux pool |
| Fix | Pull request 196 (burn-down A), already prepared: the app's build and deploy stages are removed - the site is frozen in its package and is never rebuilt |
| Prevent recurrence | When the runner changes, every stage is checked for steps limited to the old runner's operating system |

### PIR-2026-007: Apply Prod refused the move to the Free plan, because of always-on (#20261031.4)

| | |
|---|---|
| Change | Pull request 192, "Wind-down W-5: prod's review app on the Free plan (F1), in place; test's pipeline grants removed" (normal) |
| Run | #20261031.4, merge of PR 192, 2026-10-31 |
| What failed | **Apply Prod** at 06:00 UTC. The plan was the expected two in-place updates: the App Service plan B1 -> F1 and the app's `always_on` true -> false. Azure refused the first with 409 Conflict: "Cannot update the site 'app-iaclab-review-prod-wus' because it uses AlwaysOn feature which is not allowed in the target compute mode." The second never ran |
| What else happened | Nothing changed: the plan stayed B1 and the app kept serving (build 20261031.2, frozen strip, `/posture` and `/site/` answering). By their conditions, the stages after Apply Prod were skipped. Shared Identity had nothing to change |
| Impact | None to the site. Main held a prod plan that could not apply, so every later deploy would have failed the same way until fixed |
| Detection | The failed stage, seen by the assistant watching the run; the 409's message in the apply log |
| Root cause | Order. The app refers to its plan, so Terraform updates the plan first, and Azure checks every app on a plan before moving it to F1. Pre-flight checked that the web module turns always-on off on F1 (`always_on = !free_tier`), and test had always run F1 with it off, but test was created on F1 and never moved: the order of the two updates was never tested |
| Fix | The pull request that adds this review: prod back to `sku_name = "B1"` with the new `always_on = false` input, so this apply turns always-on off alone. The next pull request moves the plan to F1 |
| Prevent recurrence | A tier change of an existing plan is pre-flighted against the target tier's feature limits for every app on it, and changed in two applies when the app has to give up a feature first |

### PIR-2026-006: the DR review app could not reach SQL in its first drill (#20261025.16)

| | |
|---|---|
| Change | Pull request 174, "Stage 07 PR 07-9b: DR drill with the review app (dr_mode = drill)" (normal), on the cold DR web tier of pull request 173 |
| Run | #20261025.16, merge of PR 174, 2026-10-25 |
| What failed | **Deploy the review app (prod-dr)**, step "Smoke test the review app (DR mode, holds read from the secondary)": 25 checks failed. The app answered with the right build, the drill banner and productions off (503), but every sign-in failed, and every check after one |
| What else happened | Apply Prod DR succeeded: prod's database geo-restored into Canada Central in 33m41s, and the pipeline's own login through `sqlalias-iaclab-drill` passed. Prod, its app and its alias were not touched. The drill stays up (owner, 2026-10-25) so the fix's deploy re-runs the smoke test against the same copy |
| Impact | None outside the lab: a drill, both regions up, synthetic data |
| Detection | The failed stage, seen by the assistant watching the run; then the DR app's console log in `log-iaclab-prod-cnc`: "Failed to connect to ...:11014 (redirected from sqlalias-iaclab-drill.database.windows.net:1433) in 30000ms" |
| Root cause | Azure SQL's default **Redirect** connection policy: inside Azure, after the gateway login on 1433 the client is handed to the database's own node on a port in 11000-11999. `AllowSqlServiceOutbound` on `nsg-app-<env>` allowed only 1433, so the session timed out. Prod never met it: its app uses the private endpoint, which needs only 1433. The pipeline's check passed because the agent subnets have no such rule. Pre-flight checked that the rule existed, not which ports Redirect needs |
| Fix | The pull request that adds this review: the rule also allows 11000-11999, still only to the region's Sql service tag (owner chose this over the Proxy policy, 2026-10-25) |
| Prevent recurrence | A new network path to a PaaS (platform as a service) endpoint is pre-flighted against the service's documented port list, not only its well-known port, and proved from the workload's own subnet before a drill depends on it |

### PIR-2026-005: Database users for the app (dev) failed on its own ledger check (#20261022.6)

| | |
|---|---|
| Change | Pull request 166, "Stage 07 PR 07-8d2: productions - Bates numbers, privilege log, the client's approval, expiring links with an access code" (normal) |
| Run | #20261022.6, merge of PR 166, 2026-10-22 |
| What failed | **Database users for the app (dev)**, step "Apply the review app's database migrations". Migration `002-productions.sql` **applied** (10 batches) and was recorded with its SHA-256, and the step listed all eight tables as `APPEND_ONLY_LEDGER_TABLE`. Then the script's own check threw: "These must all be append-only ledger tables" |
| What else happened | By their conditions, the dev integration test and **Deploy the review app (prod)** were skipped: prod's database and app were not touched. The test app deployed, and its smoke test **passed a whole production** (build, the client's approval, a link, the access code, 2 of 2 files matching the manifest, revocation, 410). No Terraform plan had changes |
| Impact | None outside the lab. Dev holds synthetic data only. Productions reach prod only with the fix |
| Detection | The failed stage, seen by the assistant watching the run. The log printed all eight table names on one line, the sign of a nested array |
| Root cause | `$ledger = @(Invoke-Sql ...)`, new in PR 166. `Invoke-Sql` already returns an array (`return , $rows`, so that 0 or 1 rows are still an array). The `@()` nested it: one item holding every row, a count of 1 against 8 expected. The check failed safe: it could only throw, never pass a wrong table. Reproduced on the owner's PC with PowerShell 7 and no database: with `@()` the count is 1 whatever the rows. Nothing ran the script before the merge: it runs only in deploys, against a database |
| Fix | The pull request that adds this review: `$ledger = Invoke-Sql ...`, with a comment on why. Tested against the same reproduction: it passes only on eight append-only tables, and throws on seven, a non-ledger table, one row or none. Re-running is safe: in dev, migration 002 is already recorded, so the next deploy skips it, runs the check, and applies 002 in prod |
| Prevent recurrence | A script that runs only in deploys has its checks tested locally against right and wrong inputs before the pull request, as the fix was |

### PIR-2026-001: Apply Prod failed on the long-term backup policy (#20261016.6)

| | |
|---|---|
| Change | Pull request 128, "Write-once archives in all three regions; immutable long-term SQL backups (Unlocked)" (normal) |
| Run | #20261016.6, merge of PR 128, 2026-10-16 07:26-08:09 UTC |
| What failed | **Apply Prod** at 08:08 UTC. Azure refused the new write-once setting on production's long-term backup policy (`azapi_update_resource.ltr_immutability`) with `LongTermRetentionMissingWeekOfYear`. |
| What else happened | Shared State, Shared West US and Shared Canada Central had already applied. In Prod, Terraform keeps whatever it completed before the error, in state, and stops. Prod DR was planned but not applied in this run. Publish Evidence ran |
| Impact | None outside the lab: no client data, and no outage. Production ran with its previous, non-write-once backup policy until the fix |
| Detection | The failed stage, seen by the owner and the assistant watching the run |
| Root cause | When Azure reads the policy back, it reports week of year `0` and yearly retention `PT0S`. It refuses that same pair when it is written. The request sent exactly what Azure reports. Neither the dry run nor dev or test could catch this: a `terraform plan` doesn't send the request, and dev and test use the free SQL offer, which has no long-term backups. Production was the first environment to send it |
| Fix | PR 129: the two values are sent with `sensitive_body` (written on every apply, never compared), with week of year `1` (Azure stores it back as `0`). Deploy **#20261016.8** succeeded. Verified in Azure (2026-10-17): time-based immutability **Enabled**, mode **Unlocked** on `sqldb-iaclab-prod`. Production DR holds no database outside a drill or failover, so its policy is applied when one exists |
| Prevent recurrence | An `azapi` request body is validated only by Azure at apply time. A new request to an API that only production uses is therefore marked in its pull request as untested before production, and watched at the Apply Prod gate. The quirk is recorded in a comment next to the request (`terraform/modules/database/main.tf`) |

### PIR-2026-002: Apply Shared West US failed on the state copy (#20261017.1)

| | |
|---|---|
| Change | Pull request 131, "Write-once copies: every production and shared log, and state after every apply" (normal) |
| Run | #20261017.1, merge of PR 131, 2026-10-17 00:20-01:39 UTC |
| What failed | **Apply Shared West US** at 00:50 UTC. Its `terraform apply` **succeeded**. The new step that copies the state into the write-once archive (`stiaclabarchivewus`) failed, and the stage failed with it. Dev, Test and Prod did not run in that run. The other chains applied: Shared State, Shared Identity, both CI/CD roots and Shared Canada Central |
| Impact | None outside the lab. The West US chain's later environments waited for the next run. **One state copy is missing:** shared/wus after this apply. The state itself was safe, in the three replicated state accounts |
| Detection | The failed stage, seen by the owner and the assistant watching the run |
| Root cause | Two faults. (1) **Order:** the copy needs a new role (`role-iaclab-state-archive-writer`) that Shared Identity grants in the same run. Shared Identity applied at 00:54, four minutes after the copy ran. (2) **Error handling:** the step was meant only to warn on failure, but the failed upload's exit code was left as the step's result, so Azure DevOps failed the stage |
| Fix | PR 132: the upload is retried three times, 60 seconds apart, for role propagation, and the step ends with an explicit `exit 0`. A failed copy is now a warning and "succeeded with issues", never a failed stage. Deploy **#20261017.3** succeeded; later runs copied state within seconds of each apply |
| Prevent recurrence | A step that depends on a permission granted in the same run must tolerate the permission arriving late. A warn-only PowerShell step must end with `exit 0`. Both are applied in the state-copy step of the pipeline generator (`scripts/generate-pipeline.py`) |
| Open | The missing shared/wus copy is replaced by the next Shared West US apply. Each apply makes a new, complete copy |

### PIR-2026-003: Apply Shared Subscription failed on a description's length (#20261017.9)

| | |
|---|---|
| Change | Pull request 135, "Deny guardrail G9: no expired storage keys, no classic storage" (normal) |
| Run | #20261017.9, merge of PR 135, 2026-10-17 05:36-05:51 UTC |
| What failed | **Apply Shared Subscription** at 05:50 UTC. Azure refused the guardrail initiative `psd-iaclab-deny-guardrails` with `InvalidCreatePolicySetDefinitionRequest`: its description had grown to 516 characters, and the limit is 512 |
| What else happened | Nothing changed in Azure. The initiative was refused before anything was written, so its assignment was not attempted. The state lock was released, and no state copy was due. G1-G8 stayed in force throughout; G9 was not yet active |
| Impact | None: the two new rules matched no resource. Guardrail coverage was unchanged until the fix |
| Detection | The failed stage, seen by the owner and the assistant watching the run |
| Root cause | The G9 pull request lengthened the description to list the two new rules. Azure checks the length only when the request is sent, at apply, so neither the dry run's plan nor the validation could see it. **A pre-flight miss:** the same 512-character limit on policy exemption descriptions was already known (`terraform/shared/subscription/exemptions.tf`). Text fields in policy objects were not checked against it |
| Fix | Pull request 137: the description is shortened to 497 characters and moved to a local value. A Terraform **precondition** now fails the **plan**, and so the dry run, if it ever exceeds 512 |
| Prevent recurrence | A known API limit is enforced in code, as a precondition or a variable validation, where the dry run can see it, not only in a comment. The pre-flight now checks text lengths on policy objects |

### PIR-2026-004: Deploy the review app (test) failed on the build ID (#20261020.3)

| | |
|---|---|
| Change | Pull request 159, "Stage 07 PR 07-8b: the review app's core and its test environment" (normal) |
| Run | #20261020.3, merge of PR 159, 2026-10-20 |
| What failed | **Deploy the review app (test)**. Its upload **succeeded**: OneDeploy with the pipeline identity's token, publishing basic authentication off, the first use of that path. The step then failed on its last line, which reads `build-id.txt` from the package's artifact: the file wasn't there. The smoke test, next, did not run. Every other stage succeeded |
| What else happened | The test app ran the new package, but reported its build as `local`, because `build-id.txt` was missing from the package too. Nothing else in Azure was affected |
| Impact | None outside the lab: the test environment holds synthetic data only and admits only the owner's address and the agent subnet. The smoke test's checks waited for the fix |
| Detection | The failed stage, seen by the assistant watching the run; then the test app's health answer (`build: local`), read from the owner's address |
| Root cause | `Set-Content -NoNewline "<path>" $value` in the packaging step: with the switch before the positional arguments, PowerShell 7 bound them differently than they read and **wrote a different file, without an error**. Reproduced on the owner's PC with PowerShell 7.6.6: the same command with named parameters writes the right file. The packaging step had no check of its own output, so the mistake surfaced one stage later |
| Fix | Pull request 160: `Set-Content -LiteralPath ... -Value ... -NoNewline`, and the packaging step now **fails** if `build-id.txt` is missing from the zip or the artifact. Deploy **#20261020.5** succeeded: the test app serves the build it was given, and the first smoke test passed (13 personas, 6 reviewers each open a document, a cross-matter request refused with 404) |
| Prevent recurrence | A step that produces something checks what it produced, so a silent mistake fails where it happens. PowerShell cmdlets in pipeline steps take named parameters |

## Change failure rate

Failed deploy runs on `main` (merges; scheduled drift runs excluded),
counted from Azure DevOps on 2026-10-17:

| Period | Deploy runs | Failed | Rate |
|---|---|---|---|
| 2026-09 | 42 | 6 | 14% |
| 2026-10 (to the 17th) | 88 | 9 | 10% |

Failures before 2026-10-16 came before this register. Each was fixed
forward by a later pull request, listed in {{link:GEN-CHANGELOG}}, with the
run in the Azure DevOps history. The rate is reviewed each year in
{{link:REC-MGMT-REVIEW}}.

## Emergency changes

None so far.
