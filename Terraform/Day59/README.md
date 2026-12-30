# Day 59/90 — Terraform CI/CD with GitHub Actions

> DevOps Winter Arc | Hands-on Infrastructure as Code validation | December 30, 2026

[![Terraform CI](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/workflows/terraform-ci.yml/badge.svg?branch=main)](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/workflows/terraform-ci.yml)

## 1. Objective and outcome

Build a continuous integration (CI) pipeline that automatically checks Terraform configuration on pushes to `main` and pull requests targeting `main`. Demonstrate both successful execution and intentional failure, then correct the failure and verify recovery. This is a plan-only, local-provider lab: no AWS resources, cloud credentials, or automatic deployment.

| Experiment | Commit | Verified result |
|---|---|---|
| Initial push to main | `85745b9` | Success |
| Intentional formatting error in PR #1 | `9aa1830` | Failure at Format; later checks skipped |
| Formatting correction in PR #1 | `efd4377` | Success |
| Final local verification | `85745b9` baseline | Format exit 0, valid configuration, successful plan |
| Security knowledge assessment | — | 4/4 |
| Test PR cleanup | PR #1 | Closed without merging |

**Environment:** Debian on WSL2, Terraform 1.17.3, HashiCorp local provider 2.9.1, Git, GitHub Actions hosted Ubuntu runner. No `terraform apply` was executed; no generated resource or state file was found during final local verification. AWS resource cost: zero; GitHub Actions usage is subject to applicable account limits.

## 2. Concepts and architecture

**Infrastructure as Code (IaC)** means describing infrastructure in version-controlled configuration rather than manually creating it. Terraform reads HCL (HashiCorp Configuration Language), compares desired configuration with known infrastructure, and proposes changes.

**Continuous integration (CI)** automatically checks changes early. **Continuous delivery** keeps changes ready for deployment, typically with an approval decision. **Continuous deployment** automatically deploys qualifying changes. This lab implements CI, not automated deployment.

```mermaid
flowchart TD
    A[Push to main or PR targeting main] --> B[GitHub Actions workflow]
    B --> C[Ubuntu runner: checkout and setup Terraform]
    C --> D[Format check]
    D -->|Pass| E[Initialize providers]
    E --> F[Validate configuration]
    F --> G[Generate plan]
    D -->|Fail| H[Failed check; later steps skipped]
    G --> I[Successful CI status; no apply]
```

| Term | Meaning in this lab |
|---|---|
| Workflow | YAML automation definition in `.github/workflows/` |
| Event / trigger | GitHub activity that starts a workflow |
| Job | A group of steps executed on a runner |
| Runner | Machine executing the job; `ubuntu-latest` selects a hosted Ubuntu image |
| Step | Individual command or reusable action |
| Action | Reusable automation invoked using `uses` |
| `run` | Shell command executed on the runner |
| Pull request (PR) | Proposal to merge a source branch into a target branch |
| Status check | Result associated with a commit or PR |
| Fail fast | Stop subsequent ordinary steps when an earlier check fails |
| Feedback loop | Detect a problem, correct it, and automatically verify the correction |

A push to the test branch alone does not trigger this workflow because the push filter names only `main`. Opening a PR targeting `main` triggers it; pushing a correction to the open PR triggers another run. The PR branch filter refers to the **target** branch, not the source branch.

## 3. Repository structure and configuration

```text
90-Days-of-DevOps/
├── .github/workflows/
│   ├── docker-ci.yml       # Existing workflow; not modified
│   └── terraform-ci.yml    # Day 59 workflow
└── Terraform/Day59/
    ├── .gitignore
    ├── .terraform.lock.hcl
    ├── main.tf
    └── README.md           # This documentation, to be committed
```

Create the lab directory from the repository root:

```bash
cd ~/90-Days-of-DevOps
mkdir -p Terraform/Day59
cd Terraform/Day59
terraform version
```

`mkdir -p` creates missing directories without failing if they already exist. `cd` changes the current working directory. `terraform version` verifies the installed CLI.

### main.tf (actual configuration)

```hcl
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "report" {
  filename        = "${path.module}/day59.txt"
  content         = "Terraform CI pipeline validation."
  file_permission = "0644"
}
```

- `required_providers` declares provider dependencies. A provider is a plugin that implements resource operations.
- `source` identifies the provider publisher and name. `~> 2.5` permits compatible 2.x versions from 2.5 onward, below 3.0. Initialization selected 2.9.1.
- `resource "local_file" "report"` declares a local file with logical address `local_file.report`.
- `${path.module}` interpolates the directory of the module containing this configuration.
- `content` defines the proposed file contents; `0644` allows owner read/write and group/other read permissions, subject to operating-system behavior.
- The file is only proposed by `plan`; it is not created without `apply`.

### .gitignore (actual configuration)

```gitignore
# Terraform provider cache
.terraform/

# State files and backups
*.tfstate
*.tfstate.*

# Saved plans
*.tfplan

# Potentially sensitive variables
*.tfvars
*.tfvars.json

# Generated file
/day59.txt

# Crash logs
crash.log
crash.*.log
```

`.terraform/` contains downloaded providers and working metadata. State records Terraform's resource mappings and may contain secrets. Saved plans and variable files can also contain sensitive values. The dependency lock file `.terraform.lock.hcl` records selected provider versions and checksums; unlike state, it should normally be committed. Ignore rules do not remove previously tracked files or prevent every possible secret from being committed.

## 4. Workflow implementation and local checks

Create `.github/workflows/terraform-ci.yml` at the repository root, not inside Day59.

```yaml
name: Terraform CI

on:
  push:
    branches: ["main"]

  pull_request:
    branches: ["main"]

permissions:
  contents: read

jobs:
  terraform-check:
    runs-on: ubuntu-latest

    defaults:
      run:
        working-directory: Terraform/Day59

    steps:
      - uses: actions/checkout@v4

      - uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: "1.17.3"

      - name: Format
        run: terraform fmt -check -recursive

      - name: Initialize
        run: terraform init -backend=false

      - name: Validate
        run: terraform validate

      - name: Plan
        run: terraform plan -input=false -lock=false
```

### Workflow explained

YAML is an indentation-based configuration format. `name` is the display name. `on` defines events. `permissions` restricts the workflow's GitHub token; `contents: read` permits reading repository content. `jobs` defines execution units, here `terraform-check`. `defaults.run.working-directory` sets the directory for shell steps (not for `uses` actions). `checkout` downloads the repository into the runner workspace. `setup-terraform` installs the CLI; the explicit version matches the local lab. Action tags `@v4` and `@v3` select major versions, not immutable commits.

| Command | Purpose |
|---|---|
| `terraform fmt -check -recursive` | Check canonical formatting in the directory and nested directories without rewriting files |
| `terraform init -backend=false` | Initialize providers/modules while skipping backend initialization |
| `terraform validate` | Check configuration syntax and internal consistency after initialization |
| `terraform plan -input=false -lock=false` | Preview changes without interactive input or state locking |

`-backend=false` is suitable here because the lab has no remote backend. It does not make every remote-backend configuration capable of planning without backend access. `-lock=false` is used only for this isolated local lab; disabling locking on shared production state is unsafe. `plan` may read real infrastructure in other configurations, so it is not universally credential-free. `validate` does not prove a deployment will succeed.

### Run the same checks locally

```bash
cd ~/90-Days-of-DevOps/Terraform/Day59
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
terraform plan -input=false -lock=false
```

Observed initialization and validation:

```text
- Installing hashicorp/local v2.9.1...
- Installed hashicorp/local v2.9.1 (signed by HashiCorp)
Terraform has been successfully initialized!
Success! The configuration is valid.
```

Observed plan summary:

```text
# local_file.report will be created
Plan: 1 to add, 0 to change, 0 to destroy.
```

No saved plan was requested with `-out`, so the plan is a preview, not an immutable deployment artifact. No apply followed.

## 5. Practical experiments and troubleshooting

### Experiment A — Successful push to main

From the repository root, stage only Day59 files and its workflow. Staging selects changes for the next commit; a commit records a snapshot; pushing transfers commits to the remote repository.

```bash
cd ~/90-Days-of-DevOps
git add .github/workflows/terraform-ci.yml \
  Terraform/Day59/main.tf \
  Terraform/Day59/.gitignore \
  Terraform/Day59/.terraform.lock.hcl
git diff --cached --name-status
git commit -m "Day 59: Terraform CI with GitHub Actions"
git push origin main
```

Commit `85745b9` recorded four files and 95 insertions. The unrelated untracked Day58 log was deliberately not staged.

#### PAT authentication problem

The first push was rejected:

```text
refusing to allow a Personal Access Token to create or update workflow
.github/workflows/terraform-ci.yml without workflow scope
```

A PAT (personal access token) authenticates Git HTTPS operations. Workflow-file changes require appropriate workflow permissions in addition to repository access. This is different from the workflow's runtime `GITHUB_TOKEN` and its `contents: read` permission.

The configured credential helper was `cache --timeout=86400`. Clearing the matching cached credential and retrying did not resolve the rejection on that attempt. The following command succeeded with an accepted token:

```bash
git -c credential.helper= push origin main
```

The `-c` option overrides Git configuration for that invocation. An empty credential helper bypasses configured helpers. Enter the authorized PAT at the password prompt; never paste a token into a command, README, or log. For a classic PAT, workflow changes generally require the `workflow` scope and appropriate repository access; for a fine-grained token, grant the selected repository appropriate Contents and Workflows write permissions. Use the narrowest access supported by the operation. The precise reason the earlier credential was rejected beyond the reported missing scope was not independently established.

Verified push:

```text
6855468..85745b9  main -> main
```

[Successful CI run #52770642212](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/runs/52770642212) — push event, all checks passed; actual plan summary was one addition, zero changes, zero destroys.

### Experiment B — Intentional failure on a test branch

```bash
cd ~/90-Days-of-DevOps
git status -sb
git switch -c day59-ci-failure-test
git branch --show-current
cd Terraform/Day59
sed -i 's/file_permission = "0644"/file_permission="0644"/' main.tf
git diff -- main.tf
terraform fmt -check -recursive
echo "Exit code: $?"
```

`git status -sb` shows concise branch and working-tree status. `git switch -c` creates and selects a branch. `sed -i` edits a file in place; the substitution removes spaces around `=`. `git diff` shows the change. `$?` is the previous shell command's exit status.

```diff
-  file_permission = "0644"
+  file_permission="0644"
```

This is intentionally noncanonical formatting, not necessarily invalid HCL syntax.

Actual local result:

```text
main.tf
Exit code: 3
```

Commit and push the test branch:

```bash
cd ~/90-Days-of-DevOps
git add Terraform/Day59/main.tf
git commit -m "Day 59: Test intentional Terraform formatting failure"
git -c credential.helper= push -u origin day59-ci-failure-test
```

`-u` establishes upstream tracking. Open a PR from `day59-ci-failure-test` into `main`. The PR event is necessary because the workflow does not run on arbitrary branch pushes. Do not merge the broken code.

[PR #1](https://github.com/manasabitra1989/90-Days-of-DevOps/pull/1) | [Failed CI run #52779223100](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/runs/52779223100) | [Failed job logs](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/runs/52779223100/job/163363533314)

Actual GitHub log excerpt:

```text
Run terraform fmt -check -recursive
main.tf
Process completed with exit code 1.
```

The local CLI returned 3 while the Actions step reported 1. The wrapper may account for this difference; its exact internal behavior was not independently tested. Both are nonzero failures. Checkout and setup passed; Format failed; Initialize, Validate and Plan were skipped. Cleanup steps still ran. This is fail-fast behavior.

### Experiment C — Correct formatting and verify recovery

```bash
cd ~/90-Days-of-DevOps/Terraform/Day59
terraform fmt
terraform fmt -check -recursive
echo "Exit code: $?"
git diff -- main.tf
cd ~/90-Days-of-DevOps
git add Terraform/Day59/main.tf
git commit -m "Day 59: Fix Terraform formatting after CI failure"
git -c credential.helper= push origin day59-ci-failure-test
```

`terraform fmt` rewrites configuration to canonical formatting. The subsequent check verifies the fix without modifying it. Actual output:

```text
main.tf
Exit code: 0
```

Commit `efd4377` restored the original line. The open PR automatically received the new commit and a new CI run. No second PR was necessary.

[Recovered CI run #52780482948](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/runs/52780482948) — all steps passed.

| Step | Initial push | Broken PR | Fixed PR |
|---|---|---|---|
| Checkout | Pass | Pass | Pass |
| Setup Terraform | Pass | Pass | Pass |
| Format | Pass | Fail | Pass |
| Initialize | Pass | Skipped | Pass |
| Validate | Pass | Skipped | Pass |
| Plan | Pass | Skipped | Pass |

The test PR was closed without merging because the final configuration was restored to the main baseline. GitHub confirmed the PR was closed and not merged. The test branch and run history were retained as evidence.

## 6. Security, production design and final verification

### Security concepts (reviewed, not activated)

Branch protection and rulesets can require PRs, reviewer approvals, passing status checks, current base-branch compatibility, and restrictions on force pushes/deletions. A CI failure alone does not guarantee a merge is blocked: configure required checks such as `terraform-check` and appropriate bypass restrictions. No repository protection settings were changed in this lab.

Least privilege means granting only necessary permissions. The workflow reads repository content and has no deployment step. GitHub Secrets can supply sensitive values when required, but this lab uses none. In cloud CI, prefer short-lived federated credentials (for example OIDC) where supported, scoped roles, and protected environments. Never expose deployment credentials to untrusted PR code. Review third-party actions and pin trusted immutable commit SHAs in production; the lab uses version tags for simplicity.

A future production delivery pipeline could separate PR checks, trusted plan generation, human plan review, protected environment approval, and application of the reviewed plan. Plans themselves require secure storage and restricted access. Shared state should use an appropriate remote backend, encryption, access controls, and locking. Do not copy the lab's `-lock=false` into a shared production workflow. Approval gates were studied only; no deployment or approval gate was configured.

### Return to main and verify

```bash
cd ~/90-Days-of-DevOps
git switch main
git pull --ff-only origin main
git branch --show-current
cd Terraform/Day59
terraform fmt -check -recursive
echo "Format exit code: $?"
terraform validate
terraform plan -input=false -lock=false
```

`--ff-only` permits synchronization only when no merge commit is needed. Actual results: main was already up to date, formatting exit 0, valid configuration, plan 1 add/0 change/0 destroy.

```bash
git check-ignore -v .terraform/ terraform.tfstate terraform.tfstate.backup \
  saved.tfplan secret.tfvars secret.tfvars.json day59.txt
git ls-files -- .
ls -la
find . -maxdepth 1 -type f \
  \( -name '*.tfstate*' -o -name '*.tfplan' -o -name 'day59.txt' \) -print
```

`git check-ignore -v` identifies the matching ignore rule without creating files. `git ls-files` lists tracked paths. `find` searches only the current directory for matching regular files. All seven ignore probes matched; tracked files at verification were `.gitignore`, `.terraform.lock.hcl`, and `main.tf`. The `find` command printed nothing. No destroy was necessary because no apply occurred. The ignored provider cache was retained.

```bash
cd ~/90-Days-of-DevOps
cat .github/workflows/terraform-ci.yml
git diff 85745b9 HEAD -- .github/workflows/docker-ci.yml
git status -sb
```

The workflow still contained only read permissions and plan-only checks. The Docker workflow diff was empty; the original workflow was not changed during Day59. Final status showed main synchronized and the unrelated Day58 log untracked. Ignore checks are not a comprehensive secret scan; no claim is made that the entire repository history is secret-free.

## 7. Evidence and submission

| Evidence | Link |
|---|---|
| Day59 configuration | [Repository folder](https://github.com/manasabitra1989/90-Days-of-DevOps/tree/main/Terraform/Day59) |
| Workflow YAML | [terraform-ci.yml](https://github.com/manasabitra1989/90-Days-of-DevOps/blob/main/.github/workflows/terraform-ci.yml) |
| Workflow history | [Terraform CI](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/workflows/terraform-ci.yml) |
| Initial success | [Run 52770642212](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/runs/52770642212) |
| Intentional failure | [Run 52779223100](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/runs/52779223100) |
| Corrected success | [Run 52780482948](https://github.com/manasabitra1989/90-Days-of-DevOps/actions/runs/52780482948) |
| Pull request | [PR #1 — closed, not merged](https://github.com/manasabitra1989/90-Days-of-DevOps/pull/1) |

Suggested screenshots to retain: initial successful job and plan; failed Format log and skipped steps; corrected successful job; PR checks and closure; final local verification. Screenshot files were not independently inspected or embedded in this README. GitHub run logs may be subject to retention limits.

## 8. Interview revision

**1. What is CI for Terraform?** Automated formatting, initialization, validation, and planning checks on proposed infrastructure changes before deployment.

**2. What is the difference between CI and CD?** CI verifies changes; continuous delivery prepares them for controlled release; continuous deployment automatically releases qualifying changes.

**3. What is a GitHub Actions workflow?** A YAML definition of events, jobs, permissions and steps executed by GitHub Actions.

**4. What is a runner?** A machine that executes a job. This lab uses a GitHub-hosted Ubuntu runner.

**5. What is the difference between `uses` and `run`?** `uses` invokes a reusable action; `run` executes shell commands.

**6. What is the difference between push and pull_request triggers?** Push reacts to commits pushed to matching branches; pull_request reacts to matching PR activity. Here the PR filter matches the target branch main.

**7. Why set working-directory?** Terraform configuration is in a subdirectory, so shell commands must execute there rather than at the repository root.

**8. What does fmt -check do?** It checks canonical formatting without rewriting files and returns nonzero for formatting problems.

**9. Why run init before validate?** Initialization installs required providers and modules so Terraform can validate their configuration schemas.

**10. What does init -backend=false mean?** Skip backend initialization. It is useful for isolated checks but does not eliminate backend requirements for all plans.

**11. How does validate differ from plan?** Validate checks configuration consistency; plan evaluates proposed changes using configuration, available state and provider information.

**12. Why use -input=false?** Prevent interactive prompts in unattended CI; missing required inputs should cause a failure instead of waiting for a person.

**13. Why is -lock=false risky?** It disables state locking and can permit concurrent operations against shared state. It is restricted here to an isolated local lab.

**14. What happened when formatting failed?** The Format step failed and ordinary subsequent steps were skipped. The main branch remained unchanged. Fixing the formatting triggered a successful PR run.

**15. Why not automatically apply every PR?** Unreviewed code could create, change or destroy infrastructure. Deployment should use trusted code, scoped credentials, reviewed plans and appropriate approvals.

**16. How does branch protection differ from CI?** CI reports results; protection rules enforce requirements before updates or merges, subject to configured bypass permissions.

**17. Why use contents: read?** The job only needs to read repository content, so write access is unnecessary. This follows least privilege.

**18. Why commit the lock file but not state?** The lock file records dependency selections and checksums. State can expose sensitive resource data and should be protected separately.

**19. How would you troubleshoot a failed workflow-file push?** Inspect the rejection, verify repository and workflow permissions on the PAT, check credential helper behavior, and retry with an authorized credential without exposing it.

**20. How would you secure a production Terraform pipeline?** Use protected branches, required checks, reviewed actions pinned to immutable SHAs, short-lived scoped credentials, secure remote state with locking, restricted plan artifacts and approved deployment gates.

---

**Final takeaway:** A reliable CI pipeline must demonstrate not only that correct code passes, but also that incorrect code fails safely and corrected code passes again. Day59 demonstrated all three outcomes without creating infrastructure.
