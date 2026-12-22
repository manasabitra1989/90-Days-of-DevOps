# Day 52 — Terraform Variables, Outputs & Data Sources

> 90 Days of DevOps | Terraform hands-on learning | Infrastructure as Code

**Lab status:** Completed and verified on 22 December 2026. Managed resources destroyed; external reference file preserved. No cloud resources provisioned.

## Table of contents

- [Objectives](#objectives)
- [Environment and architecture](#environment-and-architecture)
- [Configuration files](#configuration-files)
- [Hands-on walkthrough](#hands-on-walkthrough)
- [Variable precedence](#variable-precedence)
- [Input validation](#input-validation)
- [Sensitive values and state](#sensitive-values-and-state)
- [Data sources](#data-sources)
- [External data refresh](#external-data-refresh)
- [Destroy and cleanup](#destroy-and-cleanup)
- [GitHub publishing](#github-publishing)
- [Production applications](#production-applications)
- [Troubleshooting](#troubleshooting)
- [Interview questions](#interview-questions)
- [Results and references](#results-and-references)

## Objectives

Build a reusable Terraform configuration without hardcoding environment-specific values into resource definitions. Learn to pass inputs, derive local values, expose outputs, validate configuration, understand sensitive values, and read external information without managing its lifecycle.

By the end of this lab, a learner should be able to:

- Define typed input variables with descriptions and defaults.
- Supply values through tfvars files, environment variables and CLI arguments.
- Predict which value wins when multiple sources define the same variable.
- Use locals for reusable expressions and outputs for useful results.
- Interpret a replacement plan and verify idempotency.
- Reject invalid environment names using custom validation.
- Demonstrate why sensitive masking is not encryption.
- Read an existing file through a data source and verify its checksum.
- Distinguish a managed resource from a read-only data source.
- Destroy resources and prepare a safe, reproducible Git repository.

## Environment and architecture

| Component | Observed lab environment |
|---|---|
| Operating system | Debian Linux on WSL2 |
| Terraform | v1.17.3, linux_amd64 |
| Provider | hashicorp/local v2.9.1 |
| Provider constraint | `~> 2.5` |
| Backend | Default local state |
| Repository directory | `Terraform/Day52` |
| Cloud infrastructure cost | None; local provider only |

The provider constraint permits compatible 2.x releases from 2.5 onward, below 3.0. The lock file records the selected provider version and checksums. Terraform itself is not pinned by this constraint.

```mermaid
flowchart TD
    A[Input values: tfvars / CLI / environment] --> B[variables.tf: types and validation]
    B --> C[locals.tf: computed filename]
    B --> D[main.tf: local_file resource]
    C --> D
    D --> E[Managed generated file]
    F[Existing reference.txt] --> G[data.tf: local_file data source]
    D --> H[outputs.tf]
    G --> H
    H --> I[Terraform state and CLI outputs]
```

Terraform loads all `.tf` files in the working directory as one root module. The filenames organize the configuration for humans; they do not dictate execution order. Terraform builds a dependency graph from references.

### Final repository layout

```text
Terraform/Day52/
├── .gitignore
├── .terraform.lock.hcl
├── README.md
├── versions.tf
├── variables.tf
├── locals.tf
├── main.tf
├── data.tf
├── outputs.tf
├── reference.txt
├── terraform.tfvars.example
├── dev.tfvars.example
└── prod.tfvars.example
```

The actual `.tfvars` files, local state, provider cache and saved plans are excluded from Git. The sample reference file is retained intentionally.

## Configuration files

The following is the final configuration after the temporary sensitive-value experiment was removed. To reproduce the original chronological experiment, start with the first two outputs only and add `data.tf` and the last two outputs at the data-source stage. If using the final repository directly, the data source will already be present in the initial plan.

### versions.tf

```hcl
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}
```

`required_providers` declares the plugin dependency. `source` identifies the provider namespace and name. `version` constrains acceptable versions. `terraform init` installs the selected plugin.

### variables.tf

```hcl
variable "project_name" {
  type        = string
  description = "Name of the project"
  default     = "winter-arc"
}

variable "environment" {
  type        = string
  description = "Deployment environment"
  default     = "development"

  validation {
    condition = contains(
      ["development", "practice", "qa", "preprod", "production"],
      var.environment
    )
    error_message = "Environment must be development, practice, qa, preprod, or production."
  }
}

variable "message" {
  type        = string
  description = "Content of the generated file"
  default     = "Terraform Day 52 lab"
}
```

`variable` declares a configurable input. `type` constrains its shape, `description` documents its purpose, and `default` supplies a fallback. A variable without a default must receive a value. Access variables with `var.<name>`.

Common types: `string`, `number`, `bool`, `list(string)`, `set(string)`, `map(string)`, `object({...})`, and `tuple([...])`. Only string inputs were exercised in this lab.

### locals.tf

```hcl
locals {
  output_filename = "${var.project_name}-${var.environment}.txt"
}
```

A local is a named expression inside a module, not an externally supplied input. Interpolation combines the project and environment into a filename. Reference it as `local.output_filename` (singular `local`, despite the plural block keyword).

### main.tf

```hcl
resource "local_file" "demo" {
  filename = local.output_filename
  content  = var.message
}
```

`local_file` is the provider resource type; `demo` is its Terraform label. Its address is `local_file.demo`. The provider manages the file's lifecycle. `filename` and `content` come from reusable expressions.

### data.tf

```hcl
data "local_file" "reference" {
  filename = "${path.module}/reference.txt"
}
```

This reads a file that already exists. `path.module` points to the directory containing this module. The address is `data.local_file.reference`.

### outputs.tf

```hcl
output "created_file_path" {
  value       = local_file.demo.filename
  description = "Path of the generated file"
}

output "project_environment" {
  value       = "${var.project_name} / ${var.environment}"
  description = "Project name and deployment environment"
}

output "reference_file_content" {
  value       = data.local_file.reference.content
  description = "Content retrieved from an existing file"
}

output "reference_file_id" {
  value       = data.local_file.reference.id
  description = "Identifier of the existing file"
}
```

Outputs expose results from the root module through the CLI and state. Child-module outputs can also be consumed by parent modules. Outputs are not a mechanism for supplying input values.

### Example variable files

`terraform.tfvars.example`:

```hcl
project_name = "billing"
environment  = "preprod"
message      = "Billing application preproduction configuration"
```

`dev.tfvars.example`:

```hcl
project_name = "billing"
environment  = "development"
message      = "Billing application development configuration"
```

`prod.tfvars.example`:

```hcl
project_name = "billing"
environment  = "production"
message      = "Billing application production configuration"
```

`reference.txt` (final retained fixture):

```text
Application: Billing
Owner: Platform Engineering
Environment: Preproduction
Status: Ready for deployment
```

## Hands-on walkthrough

### 1. Prepare the directory

```bash
cd ~/90-Days-of-DevOps/Terraform
mkdir -p Day52
cd Day52
pwd
terraform version
```

`mkdir -p` creates the directory if necessary. `pwd` confirms the working directory before Terraform reads configuration or state. The observed Terraform version was v1.17.3.

For a fresh clone containing the final files, run the following from the Day52 directory:

```bash
cp terraform.tfvars.example terraform.tfvars
cp dev.tfvars.example dev.tfvars
cp prod.tfvars.example prod.tfvars
```

To replay the original first deployment, temporarily set the inputs below. The original lab did not yet have the data source at this point.

```bash
cat > terraform.tfvars <<'VARS'
project_name = "day52"
environment  = "practice"
message      = "Hello from Terraform variables and outputs!"
VARS
```

A quoted heredoc delimiter prevents shell expansion of its contents. `>` overwrites the destination file.

### 2. Initialize, format and validate

```bash
terraform init
terraform fmt -recursive
terraform validate
```

- `init`: prepares the backend and downloads providers.
- `fmt -recursive`: normalizes HCL formatting in this directory and its subdirectories.
- `validate`: checks syntax and internal consistency; it is not a substitute for planning with actual input values.

Observed output (excerpt):

```text
- Installing hashicorp/local v2.9.1...
- Installed hashicorp/local v2.9.1 (signed by HashiCorp)
Terraform has been successfully initialized!
Success! The configuration is valid.
```

### 3. Preview and apply the initial deployment

```bash
terraform plan -out=day52.tfplan
terraform apply day52.tfplan
```

A plan previews actions. `-out` saves the plan so the reviewed actions can be applied without creating a new plan. Treat saved plans as sensitive artifacts. Applying a saved plan does not ask for a second interactive approval.

Observed initial plan (excerpt):

```text
+ resource "local_file" "demo" {
    + content  = "Hello from Terraform variables and outputs!"
    + filename = "day52-practice.txt"
    + id       = (known after apply)
  }
Plan: 1 to add, 0 to change, 0 to destroy.
```

Observed apply:

```text
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
created_file_path = "day52-practice.txt"
project_environment = "day52 / practice"
```

### 4. Verify the file and state

```bash
ls -l day52-practice.txt
cat day52-practice.txt
terraform output
terraform state list
terraform state show local_file.demo
umask
```

Observed: the file was 43 bytes with mode `0775`; the provider configuration reported `0777` and the shell umask was `0002`. The file content had no trailing newline, so the shell prompt appeared immediately after the text. This is not a Terraform error.

```text
Hello from Terraform variables and outputs!
local_file.demo
```

The resource ID and content SHA-1 were both `1928c3c8e4f584490732c1afe46af98f9ef3460e`. State is Terraform's record of resource bindings and attributes, not a replacement for the actual resource.

For scripting, use the following optional commands:

```bash
terraform output -raw created_file_path
terraform output -json
FILE=$(terraform output -raw created_file_path)
cat "$FILE"
```

`-raw` emits a primitive value without surrounding quotes. `-json` is useful for machine-readable integration, but both can expose sensitive outputs.

### 5. Change input values and observe replacement

```bash
cat > terraform.tfvars <<'VARS'
project_name = "billing"
environment  = "preprod"
message      = "Billing application preproduction configuration"
VARS
terraform fmt -recursive
terraform validate
terraform plan -out=updated.tfplan
terraform apply updated.tfplan
```

Observed plan (excerpt):

```text
-/+ destroy and then create replacement
~ filename = "day52-practice.txt" -> "billing-preprod.txt" # forces replacement
Plan: 1 to add, 0 to change, 1 to destroy.
```

Observed apply:

```text
Apply complete! Resources: 1 added, 0 changed, 1 destroyed.
created_file_path = "billing-preprod.txt"
project_environment = "billing / preprod"
```

Both filename and content changes forced replacement in the tested provider. This is provider-specific behavior; not every Terraform change requires replacement. A replacement can cause downtime for real infrastructure, so review plans carefully.

```bash
ls -l *.txt
cat billing-preprod.txt
terraform output
terraform state list
if [ ! -f day52-practice.txt ]; then
    echo "SUCCESS: Old file removed"
fi
terraform plan
```

Observed: the old file was removed, the new file contained the billing message, and the final plan reported:

```text
No changes. Your infrastructure matches the configuration.
```

This demonstrates idempotency under unchanged configuration and external conditions.

## Variable precedence

Terraform CLI root-module inputs are resolved in the following order, from lowest to highest priority:

| Priority | Source |
|---|---|
| 1 | Variable default |
| 2 | `TF_VAR_<name>` environment variable |
| 3 | `terraform.tfvars` |
| 4 | `terraform.tfvars.json` |
| 5 | `*.auto.tfvars` and `*.auto.tfvars.json`, lexical order |
| 6 | `-var` and `-var-file`, in command-line order |

For the same variable, the later CLI argument wins. Custom filenames such as `dev.tfvars` are not automatically loaded.

### 6. Override a single variable or multiple variables

```bash
terraform plan -var="environment=production"
terraform plan \
  -var="project_name=payment" \
  -var="environment=production" \
  -var="message=Payment application production configuration"
```

Observed proposed filenames: `billing-production.txt` and `payment-production.txt`. Both plans proposed one addition and one destruction. Neither was applied.

```bash
cat terraform.tfvars
terraform output
terraform plan
```

The actual file and stored outputs remained `billing-preprod.txt` and `billing / preprod`. A plan does not deploy changes or rewrite tfvars.

### 7. Use environment-specific tfvars

Create the custom files from the examples (or use the contents shown earlier).

```bash
cp dev.tfvars.example dev.tfvars
cp prod.tfvars.example prod.tfvars
terraform plan -var-file="dev.tfvars"
terraform plan -var-file="prod.tfvars"
terraform plan -var-file="prod.tfvars" -var="environment=qa"
```

| Command | Observed proposed filename |
|---|---|
| Development file | billing-development.txt |
| Production file | billing-production.txt |
| Production file followed by QA override | billing-qa.txt |

The last plan still used the production message because only the environment input was overridden. This illustrates independent variable resolution. These were preview-only experiments using one state. In production, use separately isolated state and appropriate credentials for each environment.

## Input validation

### 8. Test allowed and invalid values

The final `variables.tf` includes a validation block. The `contains()` function returns true only if the environment is in the allowed list. Type checking alone would accept any string, including a misspelled environment.

```bash
terraform fmt -recursive
terraform validate
terraform plan -var="environment=qa"
terraform plan -var="environment=prodution"
terraform plan
```

Observed valid plan: `billing-qa.txt` proposed. Observed negative test:

```text
Planning failed.
Error: Invalid value for variable
Environment must be development, practice, qa, preprod, or production.
```

The typo was deliberate. The normal plan afterward reported no changes. Validation protects against invalid input before resource actions are executed.

## Sensitive values and state

### 9. Temporary dummy-secret experiment

Append the following temporary blocks to the final configuration. Use dummy data only; do not expose actual passwords.

```bash
cat >> variables.tf <<'HCL'

variable "db_password" {
  type        = string
  description = "Dummy database password for learning"
  sensitive   = true
}
HCL
cat >> outputs.tf <<'HCL'

output "database_password" {
  value     = var.db_password
  sensitive = true
}
HCL
export TF_VAR_db_password="DemoOnly123"
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
```

Review the plan and approve with `yes`. In the original lab the only change was the new output, with zero managed resource actions. `>>` appends rather than overwrites. `TF_VAR_db_password` supplies the required input without putting it in a tfvars file.

Observed:

```text
Changes to Outputs:
  + database_password = (sensitive value)
Apply complete! Resources: 0 added, 0 changed, 0 destroyed.
database_password = <sensitive>
```

### 10. Verify that masking is not encryption

```bash
terraform output
terraform output -raw database_password
echo
grep -A 5 '"database_password"' terraform.tfstate
```

The raw output displayed the dummy value. The local state contained the following (dummy value only):

```json
{
  "value": "DemoOnly123",
  "type": "string",
  "sensitive": true
}
```

`sensitive = true` masks values in normal human-readable CLI output. It does not encrypt state or saved plans. State, backups, JSON output, logs and plan files must be protected. In production use appropriate secrets management, least-privilege access, encrypted state storage, and ephemeral/write-only mechanisms where supported. Do not print real secrets or put them in shell history.

### 11. Remove the temporary experiment

```bash
sed -i '/^variable "db_password" {$/,/^}$/d' variables.tf
sed -i '/^output "database_password" {$/,/^}$/d' outputs.tf
unset TF_VAR_db_password
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
terraform output
grep -n '"database_password"' terraform.tfstate
terraform plan
```

The `sed` commands delete the exact simple blocks used here, from the matching opening line to the next standalone closing brace. They are not a general-purpose HCL parser. `unset` removes the shell variable. Approve the output-removal plan with `yes`.

Observed: zero resource changes, password output removed, grep returned no matches, and the next plan had no changes. Old backups may still contain historical values; removing an output is not equivalent to securely erasing every copy of a secret.

## Data sources

### 12. Create an external file

For a chronological replay, initialize the fixture to its original three lines. The final repository already includes the fourth line added later.

```bash
cat > reference.txt <<'REF'
Application: Billing
Owner: Platform Engineering
Environment: Preproduction
REF
```

Add `data.tf` and the two reference outputs shown in the configuration section if not already present.

```bash
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
```

Review and approve. In the original lab, the managed file already existed, so adding the data source produced only output changes.

Observed:

```text
data.local_file.reference: Reading...
data.local_file.reference: Read complete after 0s [id=c9f40f92ead8ba883dd36ad70360da1cab42f96e]
Apply complete! Resources: 0 added, 0 changed, 0 destroyed.
```

### Data source arguments and attributes

| Field | Role |
|---|---|
| `filename` | Required input path to existing file |
| `content` | Retrieved UTF-8 text |
| `content_base64` | Base64 representation of bytes |
| `id` | SHA-1 checksum of file content in tested provider |
| `content_sha1`, `content_sha256`, `content_md5` | Computed checksums |

These attributes were observed in the provider's state output. See the registry documentation linked below for the full schema.

### 13. Verify data source state and checksum

```bash
terraform output
terraform state list
terraform state show data.local_file.reference
sha1sum reference.txt
terraform output -raw reference_file_id
echo
```

Observed state addresses:

```text
data.local_file.reference
local_file.demo
```

Both Linux `sha1sum` and Terraform returned `c9f40f92ead8ba883dd36ad70360da1cab42f96e` for the original fixture. SHA-1 here is an identifier/checksum, not a recommendation for cryptographic security.

| Resource | Data source |
|---|---|
| `resource "local_file" "demo"` | `data "local_file" "reference"` |
| Manages lifecycle | Reads existing information |
| Can create, replace or destroy a file | Does not create or destroy the referenced file |
| Address `local_file.demo` | Address `data.local_file.reference` |
| Managed attributes recorded in state | Retrieved attributes can also be recorded in state |

## External data refresh

### 14. Modify the reference outside Terraform

```bash
echo "Status: Ready for deployment" >> reference.txt
cat reference.txt
terraform output -raw reference_file_content
terraform plan
```

Run the append only once after resetting to the original three-line fixture. Otherwise the line will be duplicated.

The stored output initially omitted the new status line. Planning read the latest external file and detected changes to the content and checksum, without proposing changes to the managed file.

Observed checksum transition:

```text
c9f40f92ead8ba883dd36ad70360da1cab42f96e
  -> 8d8c277e31b608bf1f42120639dd3cb457bd25c8
```

### 15. Persist and verify the refreshed information

```bash
terraform apply
terraform output -raw reference_file_content
sha1sum reference.txt
terraform output -raw reference_file_id
echo
terraform plan
```

Approve the output-only plan. Observed:

```text
Apply complete! Resources: 0 added, 0 changed, 0 destroyed.
Application: Billing
Owner: Platform Engineering
Environment: Preproduction
Status: Ready for deployment
No changes. Your infrastructure matches the configuration.
```

```mermaid
flowchart TD
    A[External file changed] --> B[terraform output: previously saved state]
    A --> C[terraform plan: reads current external file]
    C --> D[Output differences detected]
    D --> E[terraform apply: persists new data]
    E --> F[terraform output: updated state]
```

Data sources normally read during planning when arguments are known; some reads are deferred to apply. Terraform does not continuously watch external files.

## Destroy and cleanup

### 16. Preview and destroy managed infrastructure

```bash
terraform plan -destroy
terraform destroy
```

Review the destruction plan and confirm only the intended resource is being removed. Enter `yes` to approve.

Observed:

```text
Plan: 0 to add, 0 to change, 1 to destroy.
Destroy complete! Resources: 1 destroyed.
```

### 17. Verify lifecycle boundaries

```bash
if [ ! -f billing-preprod.txt ]; then
    echo "SUCCESS: Managed resource deleted"
fi
if [ -f reference.txt ]; then
    echo "SUCCESS: External data source file preserved"
fi
terraform state list
terraform output
```

Both success messages were observed. State list was empty, and `terraform output` returned `Warning: No outputs found`. That warning is expected after destruction. The external fixture survived because Terraform did not manage its lifecycle.

Do not run a normal apply after cleanup unless you intend to recreate the managed file.

### 18. Protect local artifacts

Create `.gitignore` with the following rules, as used in the lab:

```gitignore
# Terraform provider binaries
.terraform/
# Terraform state files
*.tfstate
*.tfstate.*
# Saved execution plans
*.tfplan
# Sensitive variable files
*.tfvars
*.tfvars.json
# Crash logs
crash.log
crash.*.log
# Generated lab files
/day52-practice.txt
/billing-*.txt
/payment-*.txt
/winter-arc-*.txt
```

The generated-file patterns cover the names exercised in this lab, not arbitrary future project names. Extend them if you introduce new names. Keep `.terraform.lock.hcl` tracked. `.gitignore` does not untrack already committed files or remove secrets from history.

```bash
cp terraform.tfvars terraform.tfvars.example
cp dev.tfvars dev.tfvars.example
cp prod.tfvars prod.tfvars.example
rm -f day52.tfplan updated.tfplan
rm -f terraform.tfstate.backup
```

The example copies contain only nonsecret lab inputs. Removing obsolete backups was appropriate for this destroyed local demo, not a general production backup policy. The empty current state remains ignored.

## GitHub publishing

### 19. Verify the repository before staging

```bash
git status --short --ignored -- .
git ls-files -- .
git status --short --untracked-files=all -- .
```

Observed before README creation: twelve untracked publishable files, no previously tracked Day52 files, and ignored `.terraform/`, `terraform.tfstate`, `terraform.tfvars`, `dev.tfvars`, and `prod.tfvars`.

### 20. Stage and review (publishing steps, not yet verified)

Save this README as `README.md` inside Day52, then run:

```bash
git add -- .gitignore .terraform.lock.hcl versions.tf variables.tf locals.tf main.tf data.tf outputs.tf reference.txt terraform.tfvars.example dev.tfvars.example prod.tfvars.example README.md
git diff --cached --stat
git diff --cached --name-only
git diff --cached -- .
git status --short
```

Review all staged changes, including any unrelated staged files from other directories, before committing. Never force-add ignored state or plans. Confirm the example files contain no secrets.

```bash
git commit -m "Day 52: Terraform variables, outputs and data sources"
git push
```

If the branch has no upstream, inspect `git branch --show-current` and `git remote -v`, then set the appropriate upstream with `git push -u origin <branch>` (replace the placeholder). Do not force-push to resolve a normal divergence. The actual commit and push were pending at the time of writing.

## Production applications

| Concept | Platform engineering application |
|---|---|
| Input variables | Reuse infrastructure definitions for different environments |
| Locals | Standardize resource naming, tags and computed settings |
| Validation | Reject unsupported environments or invalid settings |
| Outputs | Pass infrastructure identifiers to deployment automation |
| Data sources | Discover existing VPCs, subnets or images |
| State | Track resource bindings and support lifecycle planning |
| Saved plans | Review proposed changes before approved deployment |

Illustrative AWS example (not executed; requires AWS provider, credentials and an existing VPC):

```hcl
data "aws_vpc" "existing" {
  id = var.vpc_id
}

output "existing_vpc_cidr" {
  value = data.aws_vpc.existing.cidr_block
}
```

This reads an existing VPC rather than creating one. Real environments should have isolated state, controlled credentials, reviewed CI/CD plans, encrypted state storage and locking where supported. Never use this local demo as a production security baseline without adaptation. The lab's default file permissions were deliberately left unchanged to observe provider behavior; use least-privilege permissions for actual configuration files.

## Troubleshooting

| Symptom | Likely reason | Resolution |
|---|---|---|
| Provider not initialized | Missing plugin or backend initialization | Run `terraform init` |
| Invalid value for variable | Environment not in allowed list | Correct the input and re-plan |
| Required variable missing | No default or supplied value | Provide an appropriate tfvars or environment value |
| Unexpected filename | Higher-priority variable source | Inspect tfvars and CLI flag order |
| `-/+` in plan | Provider requires replacement | Review impact before apply |
| File not found in data source | External fixture absent or incorrect path | Restore `reference.txt` and verify `path.module` |
| Output still shows old data | Output reads saved state | Plan and apply reviewed refresh changes |
| No outputs found after destroy | State has no outputs | Expected; no action needed |
| State or plans appear in staged files | Ignore rules missing or files already tracked | Stop and inspect Git index; remove sensitive files from staging safely |
| No upstream branch | Branch not associated with remote | Inspect remote and set correct upstream |

Only the invalid environment error was intentionally reproduced. Other rows are troubleshooting guidance, not claims of observed failures.

## Interview questions

**1. What is an input variable?** A configurable parameter passed to a module, allowing the same code to be reused without editing resource definitions.

**2. What is the difference between a variable and a local?** A variable is supplied externally or defaults; a local is a named internal expression derived from other values.

**3. What is an output?** A named value exposed by a module, useful for CLI inspection, automation or parent-module references.

**4. How can input values be supplied?** Defaults, TF_VAR environment variables, automatically loaded tfvars files, custom var files and CLI `-var` flags.

**5. Which wins: a tfvars value or a CLI flag?** The CLI flag. Among explicit `-var` and `-var-file` arguments, the last assignment to the same variable wins.

**6. Why use validation if a type is already specified?** Types constrain the value's shape; validation constrains acceptable values within that shape.

**7. Does sensitive=true encrypt Terraform state?** No. It masks ordinary output. Sensitive values may still exist in state, saved plans and machine-readable output.

**8. What is a data source?** A provider-backed read of existing information, rather than a managed lifecycle declaration.

**9. Does destroy remove objects referenced by data sources?** Not merely because they are referenced. It removes managed resources and clears state entries; the independently created reference file survived this lab.

**10. Why did changing the filename replace the resource?** The tested local provider treats that attribute change as requiring replacement. The plan explicitly indicated `forces replacement`.

**11. What is idempotency?** Reapplying the same desired configuration under unchanged conditions should not require additional changes. The lab verified this using a no-change plan.

**12. Why did terraform output not immediately reflect the edited reference file?** It reads saved output values from state, not the external file directly. Planning refreshed the data and apply persisted the result.

**13. Why commit the provider lock file?** To retain provider selections and checksums for reproducible initialization.

**14. Why not commit state?** State may contain secrets and operational metadata. Store it in an appropriately protected backend.

**15. Can dev.tfvars and prod.tfvars alone isolate environments?** No. They change inputs, not state isolation. Use appropriate independent state and access controls.

**16. What is the difference between validate and plan?** Validate checks configuration consistency; plan evaluates actual inputs, state and provider information to preview changes.

**17. What is the benefit of a saved plan?** It lets a reviewed plan be applied directly, subject to validity and state consistency, instead of silently generating a new plan.

**18. How would you read an existing VPC?** Use an AWS VPC data source with a known identifier or suitable filters, then reference its returned attributes. The AWS example in this README was not executed.

## Results and references

| Milestone | Verified outcome |
|---|---|
| Initial creation | 1 added |
| Variable update | 1 added, 1 destroyed |
| CLI and custom tfvars | Correct proposed filenames; no apply |
| Validation | Valid QA accepted; deliberate typo rejected |
| Sensitive output | Masked normally; dummy value visible in raw output and state |
| Sensitive cleanup | Output removed; no resource changes |
| Data source | External file read and checksum matched |
| External refresh | New content and checksum persisted; zero resource changes |
| Idempotency | No changes before destroy |
| Destroy | 1 managed resource destroyed |
| External file | Preserved |
| State list | Empty after destroy |
| Git safety | State and actual tfvars ignored |
| Git commit/push | Pending at documentation time |

### Quick command reference

```bash
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out=review.tfplan
terraform apply review.tfplan
terraform output
terraform output -raw created_file_path
terraform state list
terraform state show local_file.demo
terraform plan -var="environment=qa"
terraform plan -var-file="dev.tfvars"
terraform plan -destroy
terraform destroy
```

Run commands in the appropriate lifecycle order; the above is a reference, not a script to execute blindly.

### Official documentation

- [Input variables](https://developer.hashicorp.com/terraform/language/values/variables)
- [Local values](https://developer.hashicorp.com/terraform/language/values/locals)
- [Outputs](https://developer.hashicorp.com/terraform/language/values/outputs)
- [Data sources](https://developer.hashicorp.com/terraform/language/data-sources)
- [Sensitive data](https://developer.hashicorp.com/terraform/language/manage-sensitive-data)
- [Local file resource](https://registry.terraform.io/providers/hashicorp/local/latest/docs/resources/file)
- [Local file data source](https://registry.terraform.io/providers/hashicorp/local/latest/docs/data-sources/file)
- [Dependency lock file](https://developer.hashicorp.com/terraform/language/files/dependency-lock)

### Final learning takeaway

Variables make Terraform reusable. Locals make expressions consistent. Outputs make results consumable. Data sources make existing information accessible. State connects these concepts to Terraform's lifecycle management, and secure handling of state is essential.

The lab used only local files, with actual creation, replacement, validation, sensitive-value handling, data refresh and destruction verified from terminal logs. Outputs in this document are selected excerpts rather than full raw logs; login details and unrelated terminal metadata are omitted. The final configuration is designed for replay, while the chronological walkthrough explains the original incremental changes.
