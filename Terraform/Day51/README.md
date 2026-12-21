# Day 51/90 — Terraform Fundamentals & Infrastructure as Code

**DevOps Winter Arc | 21 December 2026**

A beginner-friendly, hands-on Terraform lab that explains the entire infrastructure lifecycle using a local text file instead of paid cloud infrastructure.

> **Outcome:** Successfully initialized Terraform, validated HCL, reviewed and applied saved plans, experimented with drift and configuration changes, introduced variables and outputs, inspected state, protected generated files with Git ignore rules, and safely destroyed the managed resource. Final verification confirmed zero managed resources and removal of the generated file.

## Table of contents

- [Learning objectives](#learning-objectives)
- [Environment and safety](#environment-and-safety)
- [Why Infrastructure as Code](#why-infrastructure-as-code)
- [Terraform architecture and core concepts](#terraform-architecture-and-core-concepts)
- [Understanding the configuration](#understanding-the-configuration)
- [Lab A — Initialization and validation](#lab-a--initialization-and-validation)
- [Lab B — Plan and apply](#lab-b--plan-and-apply)
- [Lab C — Drift and configuration changes](#lab-c--drift-and-configuration-changes)
- [Lab D — Variables and outputs](#lab-d--variables-and-outputs)
- [Lab E — State inspection](#lab-e--state-inspection)
- [Lab F — Git and state protection](#lab-f--git-and-state-protection)
- [Lab G — Safe cleanup](#lab-g--safe-cleanup)
- [Production troubleshooting](#production-troubleshooting)
- [Interview preparation](#interview-preparation)
- [Repository structure and completion](#repository-structure-and-completion)

## Learning objectives

By completing this exercise, a learner should be able to:

- Explain declarative Infrastructure as Code (IaC) versus manual provisioning.
- Understand HCL, providers, resources, input variables, outputs and state.
- Follow the Terraform write → initialize → validate → plan → apply workflow.
- Recognize drift and understand why a resource may be replaced instead of updated.
- Inspect resource addresses and attributes without manually editing state.
- Distinguish source files from generated working files and sensitive artifacts.
- Review destructive changes before executing them.

## Environment and safety

| Component | Value |
|---|---|
| Environment | Linux terminal on WSL2 |
| Working directory | `~/90-Days-of-DevOps/Terraform/Day51` |
| Provider | `hashicorp/local` |
| Provider version observed | 2.9.1 |
| Resource address | `local_file.demo` |
| Managed file | `./hello.txt` |
| Cloud resources | None created |
| AWS infrastructure cost | Zero for this lab |
| Completion date | 21 December 2026 |

The exact Terraform CLI version was not captured in the supplied terminal excerpts; run `terraform version` to record it. The snippets marked as examples are reproducible learning exercises, not verbatim historical transcripts.

**Prerequisites:** a Linux shell, Terraform installed, Git for source control, and network access when downloading a provider for the first time. No AWS account or credentials are needed.

## Why Infrastructure as Code

Imagine a platform team that must provision the same infrastructure for development, pre-production and production.

Without IaC, engineers may manually create servers, networking and security settings through a console. Repeating those operations introduces configuration differences and makes review difficult.

With IaC, the desired configuration is stored in version-controlled files. Engineers can review changes before provisioning and reproduce configurations across environments using controlled inputs.

| Manual provisioning | Infrastructure as Code |
|---|---|
| Clicks and one-off commands | Declarative, versioned configuration |
| Differences are difficult to audit | Changes reviewed in pull requests and plans |
| Repetition requires human effort | Reusable configurations and modules |
| Recovery relies on documentation | Configuration and protected state support recovery |
| Changes may not be recorded | Intent is recorded in Git; actual changes still need auditing |

Terraform describes **what** should exist. The provider implements the operations required to reach that desired configuration. Terraform is not a continuous controller: it checks infrastructure when operations such as plan and apply are run.

**Analogy:** a house blueprint is the configuration; the contractor is the provider; the house is the resource; the inventory of completed work is the state. Changing the blueprint does not change the house until the work is performed.

## Terraform architecture and core concepts

```mermaid
flowchart LR
    H["HCL configuration<br/>main.tf"] --> T["Terraform CLI and core"]
    V["Input variables"] --> T
    S["Protected state"] <--> T
    T --> P["Local provider"]
    P <--> R["Actual file: hello.txt"]
    T --> O["Output values"]
```

| Concept | Meaning | Example |
|---|---|---|
| HCL | HashiCorp Configuration Language | `main.tf` |
| Provider | Plugin implementing resource and data-source operations | `hashicorp/local` |
| Resource | Object Terraform manages | `local_file.demo` |
| Data source | Reads existing information, rather than managing its lifecycle | `data "local_file" "existing"` |
| Variable | Input used to customize configuration | `var.project_name` |
| Output | Value exposed from a module/state | `created_file_path` |
| State | Record associating resource addresses with real objects and attributes | `terraform.tfstate` |
| Backend | Determines where state is stored and related state operations occur | Local backend in this lab |
| Lock file | Records selected provider versions and checksums | `.terraform.lock.hcl` |
| Plan | Proposed changes calculated before execution | `variables.tfplan` |

### The Terraform workflow

```mermaid
flowchart TD
    A["Write or modify configuration"] --> B["terraform init"]
    B --> C["terraform fmt and validate"]
    C --> D["terraform plan"]
    D --> E{"Expected changes?"}
    E -->|"No"| A
    E -->|"Yes"| F["Apply reviewed plan"]
    F --> G["Verify resource and outputs"]
    G --> H["Inspect state"]
    H --> I["Review destroy plan for lab"]
    I --> J["Apply approved cleanup"]
    J --> K["Verify state and actual resource"]
```

A plan can refresh information from existing resources and calculate changes; it does not apply the proposed infrastructure changes. An apply can create, update, replace or delete resources depending on the plan.

## Understanding the configuration

The following is a teaching reconstruction of the final configuration from the assignment and observed resource attributes. The exact contents of the local `main.tf` were not supplied in the transcript, so retain the actual project file as the authoritative source.

```hcl
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

provider "local" {}

variable "project_name" {
  description = "Name to include in the welcome file"
  type        = string
  default     = "winter-arc-day51"
}

resource "local_file" "demo" {
  filename = "${path.module}/hello.txt"
  content  = "Hello from Terraform: ${var.project_name}"
}

output "created_file_path" {
  value = local_file.demo.filename
}
```

| Section | Why it is needed |
|---|---|
| `terraform { required_providers ... }` | Declares the provider source and acceptable versions |
| `source = "hashicorp/local"` | Identifies the provider in the registry |
| `version = "~> 2.5"` | Allows compatible releases from 2.5 up to, but excluding, 3.0 |
| `provider "local" {}` | Configures the provider; no cloud credentials required |
| `variable "project_name"` | Provides a reusable input rather than hard-coding a name |
| `resource "local_file" "demo"` | Declares a managed file with resource address `local_file.demo` |
| `path.module` | Path of the module containing the configuration |
| `var.project_name` | References the input variable |
| `output "created_file_path"` | Exposes the managed file path |

In a root module run from this directory, `path.module` produced `.`, so the observed filename was `./hello.txt`.

## Lab A — Initialization and validation

For a fresh practice directory, create a folder, enter it, and save the sample configuration as `main.tf`. For this existing exercise, use the Day51 directory instead.

```bash
cd ~/90-Days-of-DevOps/Terraform/Day51
terraform version
terraform init
terraform fmt
terraform validate
```

| Command | What happens | Why it matters |
|---|---|---|
| `terraform version` | Displays CLI and available provider information | Check the tool before troubleshooting |
| `terraform init` | Initializes the backend and installs or reuses providers/modules | Terraform needs its working dependencies |
| `terraform fmt` | Formats HCL consistently | Produces readable, reviewable code |
| `terraform validate` | Checks configuration syntax and internal consistency | Finds errors before infrastructure changes |

Observed initialization output:

```text
Initializing the backend...
Initializing provider plugins...
- Reusing version 2.9.1 of hashicorp/local from the dependency lock file
- Using previously-installed hashicorp/local v2.9.1

Terraform has been successfully initialized!
```

Observed validation:

```text
Success! The configuration is valid.
```

Validation does not prove every runtime operation will succeed. For example, it cannot guarantee that an OS permits writing a particular file or a cloud account permits creating a resource.

## Lab B — Plan and apply

```bash
terraform plan -out=tfplan
terraform show tfplan
```

For a completely fresh state and absent managed file, expect:

```text
# local_file.demo will be created
Plan: 1 to add, 0 to change, 0 to destroy.
```

Review the resource address, filename, content and number of operations. If the plan is correct:

```bash
terraform apply tfplan
cat hello.txt; echo
terraform output
```

A saved plan lets the engineer apply the reviewed execution plan rather than silently creating a fresh one. Applying a saved plan does not ask for a second yes/no confirmation; the review is therefore essential. If the plan is stale or the environment changes, investigate and generate a new plan.

### Understanding plan symbols

| Symbol | Meaning | Example |
|---|---|---|
| `+` | Create | File does not exist in managed state |
| `~` | Update in place | An attribute changes and the provider supports updating |
| `-` | Destroy | Managed resource is removed |
| `-/+` | Destroy then create a replacement | A change cannot be performed in place |
| `+/-` | Create then destroy a replacement | A supported replacement uses create-before-destroy ordering |

Do not assume that all changes are safe because a plan says "change". Always read the resource-level changes and impact.

## Lab C — Drift and configuration changes

**Drift** means the actual managed resource differs from its expected configuration or recorded state, often due to an out-of-band manual change.

```mermaid
flowchart TD
    A["Configuration: desired file content"] --> B["Terraform creates managed file"]
    B --> C["Manual edit outside Terraform"]
    C --> D["Terraform plan reads actual resource"]
    D --> E["Proposed reconciliation"]
    E --> F["Review and apply if appropriate"]
    F --> G["Verify desired content restored"]
```

### Reproduce safely (optional, in the lab directory only)

First ensure that `local_file.demo` exists in state and that the file is a disposable exercise artifact.

```bash
terraform state list
cat hello.txt; echo
printf 'Manual change\n' > hello.txt
terraform plan -out=drift.tfplan
terraform show drift.tfplan
```

The provider can detect that the managed file's recorded content differs. The proposed action can vary by provider and resource; this local-file scenario can require recreating the resource. Do not assume every provider repairs drift in the same way.

After confirming only the intended lab resource is affected:

```bash
terraform apply drift.tfplan
cat hello.txt; echo
```

**Recorded evidence:** the working-directory listing contained `drift.tfplan`, and subsequent operations refreshed an existing `local_file.demo`. The full earlier drift plan transcript is not available here, so its exact action symbols and result counts are not presented as historical facts.

**Production example:** someone manually opens an extra inbound rule in a Terraform-managed security group. The next plan may identify the difference. Review whether it was an approved emergency change or an unauthorized change before deciding whether to update code or revert the live modification.

## Lab D — Variables and outputs

Variables make the same configuration reusable. Instead of writing a static project name into every resource, pass a named input.

```hcl
variable "project_name" {
  type    = string
  default = "winter-arc-day51"
}

# Used inside local_file.demo:
# content = "Hello from Terraform: ${var.project_name}"
```

For example, a learner can use a temporary override in a separate plan:

```bash
terraform plan -var='project_name=dev-environment' -out=custom.tfplan
terraform show custom.tfplan
```

This optional example was not executed in the recorded lab. Only apply it if deliberately practicing another change; otherwise no additional resources are needed.

The actual variable exercise used:

```bash
terraform fmt
terraform validate
terraform plan -out=variables.tfplan
terraform apply variables.tfplan
cat hello.txt; echo
terraform output
```

**Observed output:**

```text
local_file.demo: Destroying... [id=42086c02e03bf671ddf621ed9922f52f2c7a605c]
local_file.demo: Destruction complete after 0s
local_file.demo: Creating...
local_file.demo: Creation complete after 0s [id=bfafcdb2e4eac5946c860b0042d40b3f3926ef1d]
Apply complete! Resources: 1 added, 0 changed, 1 destroyed.

Outputs:
created_file_path = "./hello.txt"
```

```text
Hello from Terraform: winter-arc-day51
```

### Why was the file destroyed and recreated?

The change affected the content of this Terraform-managed local file. The observed plan application replaced it: the old resource ID disappeared and the new resource ID was produced. Different resources and providers may support an in-place update instead.

| Before | After |
|---|---|
| ID: 42086c02... | ID: bfafcdb2... |
| Previous managed file | New managed content |
| Existing resource | Replacement completed |

The text originally appeared next to the shell prompt because the content had no trailing newline. `cat hello.txt; echo` makes the output readable without modifying the file.

### Outputs versus variables

Variables bring information into Terraform. Outputs expose information from Terraform, such as an IP address, load-balancer hostname or generated file path. Outputs reference attributes rather than duplicating values manually.

## Lab E — State inspection

```bash
terraform state list
terraform state show local_file.demo
```

Observed resource address:

```text
local_file.demo
```

Selected attributes from the actual state inspection (hashes shortened):

```text
# local_file.demo:
resource "local_file" "demo" {
    content              = "Hello from Terraform: winter-arc-day51"
    content_sha1         = "bfafcdb2e4eac5946c860b0042d40b3f3926ef1d"
    directory_permission = "0777"
    file_permission      = "0644"
    filename             = "./hello.txt"
    id                   = "bfafcdb2e4eac5946c860b0042d40b3f3926ef1d"
}
```

| Attribute | Interpretation |
|---|---|
| `local_file.demo` | Type plus logical name; Terraform state address |
| `content` | Resource content recorded in state |
| `filename` | Managed file path |
| `file_permission = 0644` | Owner read/write, group and others read |
| `directory_permission = 0777` | Provider setting for directories it creates; not proof the existing parent directory was changed |
| `content_sha1`, `content_sha256` | Content fingerprints stored by the provider |
| `id` | Provider's resource identifier; here it matches the SHA-1 content hash |

State is not the configuration and is not a substitute for checking the real object. It stores the association between a logical resource and the real resource, plus attributes needed for planning.

**Production caution:** state may contain passwords, connection strings and other confidential data even when variables or outputs have been marked sensitive. Sensitive markings hide values in some CLI output; they do not automatically encrypt state. Use appropriate access controls and encryption for the production backend, backups and locking where supported. Never blindly delete or manually edit state to resolve a problem.

## Lab F — Git and state protection

Observed project files included source code, the provider lock file, provider working directory, state, state backup, plan files and a temporary configuration backup.

The following ignore rules were created during the exercise:

```gitignore
.terraform/
*.tfstate
*.tfstate.*
*.tfvars
*.tfplan
tfplan
*.tf.bak
crash.log
!example.tfvars
```

```bash
git status --short --ignored -- .
```

Actual result before cleanup:

```text
?? ./
!! .terraform/
!! drift.tfplan
!! main1.tf.bak
!! terraform.tfstate
!! terraform.tfstate.backup
!! tfplan
!! variables.tfplan
```

`??` denotes untracked files or a directory; `!!` denotes ignored entries. Ignore rules do not untrack a file already in Git, and do not remove leaked secrets from history.

| File | Git policy | Reason |
|---|---|---|
| main.tf | Commit after reviewing | Desired configuration |
| README.md | Commit | Reproducible instructions and evidence |
| .gitignore | Commit | Prevent accidental staging of artifacts |
| .terraform.lock.hcl | Normally commit | Provider selection and verification |
| .terraform/ | Ignore | Downloaded dependencies and local working files |
| terraform.tfstate and backups | Protect; do not publish | Potential confidential resource data |
| Saved execution plans | Protect; do not publish | May contain configuration and sensitive values |
| Actual secret variable files | Ignore/untracked | Do not expose secrets |

For team use, a secured shared backend is preferable to transferring local state between people. Never commit real secrets in an example file.

## Lab G — Safe cleanup

Do not destroy infrastructure simply because an exercise is finished. First check the workspace, state, resource scope and proposed operations. This lab has only one disposable local file.

```bash
terraform plan -destroy -out=destroy.tfplan
```

**Actual reviewed result:**

```text
# local_file.demo will be destroyed
Plan: 0 to add, 0 to change, 1 to destroy.

Changes to Outputs:
  - created_file_path = "./hello.txt" -> null

Saved the plan to: destroy.tfplan
```

After confirming no other resources were affected:

```bash
terraform apply destroy.tfplan
```

Observed:

```text
local_file.demo: Destroying... [id=bfafcdb2e4eac5946c860b0042d40b3f3926ef1d]
local_file.demo: Destruction complete after 0s
Apply complete! Resources: 0 added, 0 changed, 1 destroyed.
```

### Verify both Terraform state and actual infrastructure

```bash
terraform state list
test ! -e hello.txt && echo "Cleanup successful"
terraform output
```

| Check | Actual observed result |
|---|---|
| `terraform state list` | Empty output |
| File existence test | Cleanup successful |
| `terraform output` | Warning: No outputs found |
| Destroy summary | 0 added, 0 changed, 1 destroyed |

The output warning is expected because the resource and its output have been removed from state. It is not a reason to refresh or recreate the file.

The configuration and lock file remain; a future normal plan can propose creating the local file again. Cleanup does not automatically remove provider downloads, saved plans or state files. Keep all generated artifacts protected.

## Production troubleshooting

| Symptom | Investigate first | Safe next action |
|---|---|---|
| Terraform command not found | `command -v terraform`, PATH | Install from the official Terraform distribution |
| Init cannot obtain a provider | Network, registry source, version constraints | Correct the dependency/network issue and rerun init |
| HCL configuration invalid | `terraform fmt`, `terraform validate`, reported line | Fix the syntax or references |
| Permission denied creating a local file | `pwd`, `ls -ld .`, OS permissions | Fix appropriate ownership/permissions, not broad permissions |
| Unexpected replacement | Plan resource address and changed attributes | Stop and assess downtime and dependencies |
| Drift detected | Actual configuration, change history, state | Decide whether to reconcile or document an approved change |
| State lock error | Active pipeline, backend and lock owner | Wait and coordinate; do not force unlock an active operation |
| Saved plan stale | Recent state/config changes | Generate and review a new plan |
| Apply partly fails | Exact error and resulting state | Inspect actual resources; replan rather than assume automatic rollback |

```mermaid
flowchart TD
    A["Unexpected Terraform result"] --> B{"Where did it fail?"}
    B -->|"Init"| C["Check provider or backend"]
    B -->|"Validate"| D["Check HCL and references"]
    B -->|"Plan"| E["Check drift, state and proposed changes"]
    B -->|"Apply"| F["Check permissions, API errors and state"]
    C --> G["Identify root cause"]
    D --> G
    E --> G
    F --> G
    G --> H["Correct config or environment"]
    H --> I["Generate and review a new plan"]
    I --> J["Apply only if approved; verify"]
```

### How this maps to a real DevOps project

The local file is a safe substitute for production infrastructure. The same principles apply to a VPC, EC2 instance or load balancer, but cloud resources have additional permissions, dependencies, costs and availability considerations.

Example production process:

1. Developer submits a Terraform code change in a pull request.
2. CI checks formatting and validation and creates an environment-specific plan.
3. Reviewer checks destructive actions, security changes, cost and dependencies.
4. Approved deployment job applies the reviewed plan using least-privilege credentials.
5. Team verifies infrastructure and application health, monitors drift and retains protected audit evidence.

Never run these local cleanup commands against a production workspace.

## Interview preparation

1. **What is IaC?** Managing infrastructure through machine-readable, versioned configuration instead of relying only on manual operations.
2. **Why Terraform?** It supports declarative, provider-based provisioning and previews proposed changes before execution.
3. **What is a provider?** A plugin translating Terraform operations into resource-specific operations through APIs or other interfaces.
4. **Resource vs data source?** A resource manages an object lifecycle; a data source reads information without managing that lifecycle.
5. **What does init do?** Initializes the working directory, backend, provider dependencies and modules as applicable.
6. **What is the difference between fmt and validate?** Format standardizes style; validate checks configuration correctness. Neither deploys infrastructure.
7. **What is a plan?** A calculation of the proposed actions based on configuration, state and resource observations.
8. **Plan vs apply?** Plan previews; apply executes a plan and records results.
9. **What is Terraform state?** A record mapping declared addresses to real objects and their attributes.
10. **Why should state not be public?** It can contain sensitive data and detailed infrastructure information.
11. **What is infrastructure drift?** A mismatch between expected managed configuration and real infrastructure.
12. **Why would Terraform replace a resource?** Some changes cannot be updated in place; provider behavior and lifecycle settings determine replacement.
13. **What is a resource address?** A logical identifier such as `local_file.demo` identifying a resource in configuration/state.
14. **What do variables and outputs do?** Variables accept inputs; outputs expose useful results.
15. **Why commit the provider lock file?** It records selected versions and checksums to improve reproducibility and verification.
16. **How would you handle a plan that unexpectedly destroys a database?** Do not apply; investigate the exact change, state, configuration, dependencies and deletion protection; seek review and confirm recovery arrangements before proceeding.
17. **How do you verify cleanup?** Check the apply result, state list, real infrastructure and any remaining dependent resources.
18. **Does Terraform continuously fix drift?** No. It checks and plans changes when invoked, or when external automation invokes it.

### Memory trick

**IFVPAISD** — Init, Format, Validate, Plan, Apply, Inspect, Secure state, Destroy only when approved.

## Repository structure and completion

Recommended tracked files:

```text
Terraform/Day51/
├── main.tf
├── README.md
├── .gitignore
└── .terraform.lock.hcl
```

Excluded local artifacts include `.terraform/`, state and backup, `tfplan`, `drift.tfplan`, `variables.tfplan`, `destroy.tfplan` and `main1.tf.bak`.

If available, add up to five actual screenshots from the assignment: CLI version/project folder, successful initialization/validation, create plan, file and output, state inspection. No screenshot files were supplied for this README, so none are linked.

Before committing:

```bash
git add main.tf README.md .gitignore .terraform.lock.hcl
git diff --cached --name-only
git diff --cached --stat
```

Review all staged changes before committing. When only the intended Day51 files are staged:

```bash
git commit -m "Day 51: Terraform fundamentals and local IaC lifecycle"
git status
```

Push to the intended upstream branch after confirming remote and branch configuration.

### Final checklist

- [x] Understand IaC, providers, resources, variables and outputs.
- [x] Initialize, format, validate, plan and apply.
- [x] Inspect saved plans and observe managed resource replacement.
- [x] Inspect state and protect sensitive working files.
- [x] Review and apply cleanup plan.
- [x] Confirm zero managed resources and generated file removal.
- [ ] Commit and push documentation and configuration (not yet verified).
- [ ] Add actual screenshots if available.

---

**Day 51 practical completed successfully.**

**Winter Arc milestone: Day 51/90 (56.7% of the roadmap).**

**Write → Review → Apply → Verify → Protect → Clean up.**
