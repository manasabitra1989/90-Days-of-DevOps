# Day 58/90 — Terraform Validation & Testing

> DevOps Winter Arc | Configuration quality, automated testing and safe infrastructure changes

![Terraform](https://img.shields.io/badge/Terraform-1.17.3-844FBA?logo=terraform&logoColor=white) ![Lab](https://img.shields.io/badge/Lab-Local%20only-green) ![Cleanup](https://img.shields.io/badge/Cleanup-Verified-green)

This lab demonstrates how Terraform rejects invalid inputs before deployment, verifies valid configuration, and safely removes managed resources. It also introduces resource assertions, native testing and static security analysis.

**Scope:** All practical operations used the local provider. No AWS resources were created. Preconditions, postconditions, check blocks, native test files and security scanners are reference-only learning topics, not executed experiments.

## 1. Objectives and environment

| Component | Lab value |
|---|---|
| Platform | Debian on WSL2, Linux amd64 |
| Terraform | 1.17.3 |
| Provider | hashicorp/local 2.9.1 |
| Provider constraint | `~> 2.5` |
| Working directory | `Terraform/Day58` |
| Managed resource | `local_file.report` |
| Valid environments | dev, test, prod |
| Negative test | stage |
| Cloud resources | None |

The directory follows the existing repository naming convention rather than the assignment's suggested `day58-terraform-validation` name.

### Learning workflow

```mermaid
flowchart TD
 A[Write configuration] --> B[Format and initialize]
 B --> C[Validate configuration]
 C --> D[Plan with valid input]
 D --> E[Plan with invalid input]
 E --> F[Verify expected rejection]
 F --> G[Restore valid input]
 G --> H[Apply and inspect state]
 H --> I[Verify no changes]
 I --> J[Review destroy plan and destroy]
 J --> K[Protect state and prepare Git commit]
```

## 2. Configuration and validation fundamentals

Terraform is an Infrastructure as Code (IaC) tool: infrastructure is described in version-controlled configuration rather than configured manually. HCL (HashiCorp Configuration Language) is its configuration language. A provider is a plugin that implements resource operations. The local provider manages resources on the machine running Terraform.

### `main.tf` — actual lab configuration

```hcl
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "environment" {
  type = string

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "Use dev, test, or prod."
  }
}

resource "local_file" "report" {
  filename = "${path.module}/${var.environment}.txt"
  content  = "Validation passed for ${var.environment}."
}
```

### `terraform.tfvars` — actual final input

```hcl
environment = "dev"
```

| Expression | Explanation |
|---|---|
| `required_providers` | Declares provider dependencies. |
| `source` | Registry address of the provider. |
| `~> 2.5` | Allows versions from 2.5 up to, but excluding, 3.0. |
| `variable` | Declares an input parameter; no default means a value must be supplied. |
| `type = string` | Requires a text value. |
| `validation` | Defines a custom input rule. |
| `contains()` | Returns true if the collection contains the supplied value; string matching is case-sensitive. |
| `var.environment` | References the input variable. |
| `error_message` | Explains why the rule failed. |
| `local_file.report` | Resource address: resource type plus logical name. |
| `path.module` | Path of the module containing the expression. |
| `${...}` | String interpolation: inserts an expression's value into text. |
| `terraform.tfvars` | Automatically loaded input variable file. |

### Command responsibilities

| Command | Purpose | Limitation |
|---|---|---|
| `terraform fmt -check` | Checks canonical formatting; nonzero exit if formatting differs. | Does not validate security or input semantics. |
| `terraform fmt -recursive` | Formats configuration in the current directory and subdirectories. | Changes formatting, not intended infrastructure behavior. |
| `terraform init` | Initializes backend and installs dependencies. | Does not deploy resources. |
| `terraform validate` | Checks syntax and internal configuration consistency using installed provider schemas. | Does not validate a particular deployment's input values or guarantee apply success. |
| `terraform plan` | Evaluates inputs, refreshes state where applicable, and previews changes. | Cannot guarantee permissions, quotas or runtime success. |
| `terraform apply` | Executes approved changes. | Can fail or partially complete. |
| `terraform show` | Displays current state or a saved plan. | May reveal sensitive information. |

### Error categories

| Category | Example | Typical detection |
|---|---|---|
| Syntax | Missing closing brace | fmt / validate |
| Configuration | Unsupported `contents` argument instead of `content` | validate |
| Plan-time | Input `stage` violates custom validation | plan |
| Apply-time | Filesystem permission denied, API failure or quota exhaustion | apply |

A syntactically correct configuration can still be insecure or operationally impossible. Validation is one quality gate, not a guarantee.

## 3. Hands-on lab and verified results

The following commands and selected outputs are taken from the completed terminal session. Login banners, internal addresses and unrelated terminal metadata are omitted.

### Prepare and initialize

```bash
cd ~/90-Days-of-DevOps/Terraform
mkdir -p Day58
cd Day58
terraform version
# Create main.tf and terraform.tfvars using the configuration above.
terraform fmt -check
echo $?
terraform fmt -recursive
terraform init
terraform validate
terraform plan
```

Observed output excerpts:

```text
Terraform v1.17.3
on linux_amd64
0
- Installed hashicorp/local v2.9.1 (signed by HashiCorp)
Terraform has been successfully initialized!
Success! The configuration is valid.
Plan: 1 to add, 0 to change, 0 to destroy.
```

Exit code 0 means the formatting check succeeded. Initialization created `.terraform/` (local dependency cache) and `.terraform.lock.hcl` (dependency selections and checksums). Repeated initialization reused provider version 2.9.1. The initial plan proposed `./dev.txt`; no file had yet been created.

### Negative input test

```bash
cat > terraform.tfvars <<'INPUT'
environment = "stage"
INPUT
terraform fmt -check
echo $?
terraform validate
terraform plan
echo $?
```

The quoted heredoc delimiter (`'INPUT'`) prevents shell expansion inside the supplied text. This safely replaces the input file with the literal content shown.

Observed results:

```text
0
Success! The configuration is valid.
Planning failed. Terraform encountered an error while generating this plan.
Error: Invalid value for variable
  on terraform.tfvars line 1:
   1: environment = "stage"
    var.environment is "stage"
Use dev, test, or prod.
This was checked by the validation rule at main.tf:13,3-13.
1
```

The formatting and configuration checks passed, but planning rejected the actual input. Exit code 1 indicates an error. This is a successful **negative test**: an invalid input was deliberately supplied and correctly rejected. No apply was performed with `stage`.

### Restore the valid input and deploy

```bash
cat > terraform.tfvars <<'INPUT'
environment = "dev"
INPUT
terraform fmt -check
terraform validate
terraform plan
terraform apply
# Review the plan and enter yes when prompted.
ls -l dev.txt
cat dev.txt
echo
terraform state list
terraform show
terraform plan
```

Observed output excerpts:

```text
Plan: 1 to add, 0 to change, 0 to destroy.
local_file.report: Creation complete after 0s [id=0edd82cfa393da469a6274d5441699d3c5daec29]
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
Validation passed for dev.
local_file.report
No changes. Your infrastructure matches the configuration.
```

| Verification | Observed result |
|---|---|
| File | `dev.txt`, 26 bytes |
| Actual permissions | `0775` |
| Resource address | `local_file.report` |
| Provider-reported SHA-256 | `aeb36e2ed90d00d27beedc805a73cd953cf6e99dc8891d590a76d120cb0f43c3` |
| Repeat plan | No changes |

Terraform state records the mapping between configuration addresses and managed resources. A checksum is a fingerprint of content, not encryption. The repeated no-change plan demonstrates idempotency for this unchanged configuration: no further resource changes were required.

The provider reported default file permissions `0777`, while the actual filesystem showed `0775`. For ordinary report files, explicitly setting `file_permission = "0644"` is generally more appropriate; the assignment configuration was retained unchanged.

The plan was not saved using `-out`, so apply generated its own plan. In controlled deployments, review and apply an approved saved plan while protecting that file as sensitive data.

## 4. Resource assertions and check blocks

The examples below are independent reference snippets, not changes applied to the lab. An assertion is an expression that must satisfy an expected condition.

### Preconditions and postconditions

```hcl
resource "local_file" "report" {
  filename = "${path.module}/${var.environment}.txt"
  content  = "Validation passed for ${var.environment}."

  lifecycle {
    precondition {
      condition     = var.environment != "prod"
      error_message = "Production deployment is not allowed in this example."
    }
    postcondition {
      condition     = self.content_sha256 == sha256("Validation passed for ${var.environment}.")
      error_message = "Report checksum does not match."
    }
  }
}
```

- `lifecycle` configures resource behavior and assertions.
- A precondition verifies an assumption before the relevant resource operation. Here, `!=` means not equal; `prod` is a valid input but prohibited by this illustrative resource-specific policy.
- A postcondition verifies an expected result. `self` refers to the current resource, `sha256()` computes the expected hash, and `==` compares values. This compares provider-reported content metadata, not an independent application health check.
- Terraform evaluates assertions as early as values are known; unknown results may defer evaluation until apply. Failed postconditions block dependent operations but do not automatically roll back completed changes.

### Check blocks

```hcl
check "report_validation" {
  assert {
    condition = local_file.report.content_sha256 == sha256(
      "Validation passed for ${var.environment}."
    )
    error_message = "Report checksum does not match."
  }
}
```

A check block (introduced in Terraform 1.5) performs non-blocking verification during normal plan/apply operations. `assert` declares the expectation. A failed assertion normally produces a warning rather than stopping the operation. During `terraform test`, failed checks can instead cause test failures unless expected. Check blocks are not continuous monitoring or a substitute for mandatory security gates.

| Mechanism | Purpose | Normal failure behavior |
|---|---|---|
| Variable validation | Validate input | Error |
| Precondition | Verify assumptions | Block relevant operation |
| Postcondition | Verify resource result | Block dependent operations |
| Check block | Non-blocking verification | Warning |

Production analogy: validate a release request, check prerequisites, verify required deployment results, and warn about optional monitoring issues. Mandatory encryption or access requirements should not rely solely on warning-only checks.

## 5. Native Terraform testing

Terraform's native testing framework is available from version 1.6; mock providers are available from 1.7. Regression testing verifies that changes do not break previously working behavior. Positive tests verify valid behavior; negative tests verify that invalid behavior is rejected.

A `.tftest.hcl` file contains test cases. Terraform discovers tests in the configuration directory and the default `tests/` directory. The following file is illustrative and was not created or executed.

```hcl
# tests/validation.tftest.hcl (reference only)
run "valid_environment" {
  command = plan
  variables {
    environment = "dev"
  }
  assert {
    condition     = local_file.report.filename == "${path.module}/dev.txt"
    error_message = "Unexpected report filename."
  }
}

run "invalid_environment" {
  command = plan
  variables {
    environment = "stage"
  }
  expect_failures = [var.environment]
}
```

| Keyword | Meaning |
|---|---|
| `run` | Named test case. |
| `command = plan` | Tests planning without applying managed resource changes. |
| `variables` | Inputs specific to the test. |
| `assert` | Verifies an expected result. |
| `expect_failures` | Lists checkable objects expected to fail custom validation. |

**Syntax correction:** The assignment calls this `expected_failures`; the actual Terraform keyword is `expect_failures`.

A negative test passes when the specified validation failure occurs as expected. Unexpected failures are not automatically accepted.

```bash
# Reference command only; not executed in this lab.
terraform test
```

`run` defaults to `apply` if no command is specified. Apply-based tests can create real resources and incur charges. Tests use separate state and attempt cleanup, which can fail. Plan tests may still read external data or require provider credentials. Mock providers simulate provider behavior, avoiding real provider operations where configured.

### Official reference example

HashiCorp's [Terraform tests language reference](https://developer.hashicorp.com/terraform/language/tests) describes run blocks, plan/apply modes, assertions and expected failures. Its S3 bucket naming test pattern illustrates verifying a generated bucket name against an expected value. The following is a simplified adaptation, not a verbatim official example or an executed AWS lab:

```hcl
run "check_bucket_name" {
  command = plan
  variables {
    bucket_prefix = "test"
  }
  assert {
    condition     = aws_s3_bucket.bucket.bucket == "test-bucket"
    error_message = "Incorrect bucket name."
  }
}
```

This assumes a module with `aws_s3_bucket.bucket` whose `bucket` argument is `${var.bucket_prefix}-bucket`. It verifies naming logic rather than creating a bucket. No AWS provider was installed for Day 58.

## 6. Static analysis, security and CI/CD

Static analysis examines source configuration without deploying managed infrastructure. Linting identifies code quality issues. Policy scanning identifies violations of defined security or organizational rules. A vulnerability is a weakness; a misconfiguration is an insecure or unintended setting.

| Tool | Main focus | Example finding | Reference command |
|---|---|---|---|
| TFLint | Terraform linting and provider-specific rules | Unused variable, unsupported instance type with appropriate plugin | `tflint --init`, `tflint` |
| Checkov | IaC security and policy checks | Unrestricted SSH ingress, unencrypted storage | `checkov -d .` |
| Trivy | IaC misconfigurations plus broader software security | Unencrypted EBS, vulnerable image dependency | `trivy config .` |

### TFLint example

```hcl
variable "unused_region" {
  type    = string
  default = "ap-south-1"
}
```

If unused, this declaration can be flagged by the `terraform_unused_declarations` rule when enabled. Terraform validate may still pass. TFLint acts like a code proofreader.

### Checkov example

```hcl
# Illustrative insecure ingress rule; do not deploy.
ingress {
  from_port   = 22
  to_port     = 22
  protocol    = "tcp"
  cidr_blocks = ["0.0.0.0/0"]
}
```

CIDR describes an IP address range. `0.0.0.0/0` represents every IPv4 address. TCP port 22 is commonly used for SSH. Unrestricted ingress can expose administrative access if network routing permits it. Restrict access to approved management networks or use an appropriate managed access mechanism. Checkov acts like a safety inspector.

### Trivy example

```hcl
# Illustrative EBS setting; do not deploy.
encrypted = false
```

EBS is AWS block storage. Encryption protects stored data. An explicitly unencrypted volume can violate security policies. Trivy can flag this setting; use `encrypted = true` where required. Trivy also scans container images (`trivy image nginx:latest`) and filesystems (`trivy fs .`) with applicable scanners. It acts like a broader security audit team.

All scanner examples are illustrative. No scanners were installed or run, and no scanner findings were observed in this lab.

### Why human review matters

A false positive is a finding that is not an actual problem in context. A false negative is a real problem that the scanner misses. Remediation means fixing a finding; risk acceptance means authorized, documented acceptance of a remaining risk. Review architecture, exposure, business requirements and compensating controls before deciding. Public HTTPS may be intentional, whereas public database access generally requires strong justification and controls.

### Illustrative CI/CD quality gates

```mermaid
flowchart TD
 A[Git commit] --> B[Initialize dependencies]
 B --> C[Format check and validate]
 C --> D[TFLint]
 D --> E[Plan-only or isolated tests]
 E --> F[Checkov or Trivy]
 F --> G[Plan and human approval]
 G --> H[Apply approved changes]
```

CI/CD means continuous integration and continuous delivery/deployment. DevSecOps integrates security checks into development and operations. Configure pipeline failure policies explicitly; not every warning automatically blocks deployment. Real apply tests should use isolated environments and controlled cleanup.

## 7. Cleanup, Git security and publishing

### Verified cleanup

```bash
terraform state list
cat terraform.tfvars
ls -l dev.txt
terraform plan -destroy
terraform destroy
# Review the destruction plan and enter yes.
terraform state list
terraform show
if [ ! -f dev.txt ]; then
    echo "SUCCESS: dev.txt has been removed."
fi
```

Observed output:

```text
Plan: 0 to add, 0 to change, 1 to destroy.
Destroy complete! Resources: 1 destroyed.
The state file is empty. No resources are represented.
SUCCESS: dev.txt has been removed.
```

Destroy removes managed resources, not configuration files. Empty state means no resources are represented; the state file itself can still exist.

### Actual `.gitignore`

```gitignore
# Terraform provider cache
.terraform/

# Terraform state and backups
*.tfstate
*.tfstate.*

# Saved execution plans
*.tfplan

# Variable files that may contain secrets
*.tfvars
*.tfvars.json

# Allow this non-sensitive assignment input
!terraform.tfvars

# Generated local files
/dev.txt
/test.txt
/prod.txt

# Crash logs
crash.log
crash.*.log
```

The `!` rule explicitly allows this lab's harmless `terraform.tfvars`. Never add credentials to it. Git ignore rules do not untrack previously committed files or erase Git history. State, backups and saved plans may contain plaintext secrets even when outputs are marked sensitive. Use access restrictions and encryption for real infrastructure state.

```bash
chmod 600 terraform.tfstate
if [ -f terraform.tfstate.backup ]; then
    chmod 600 terraform.tfstate.backup
fi
ls -l terraform.tfstate*
git check-ignore -v .terraform/ terraform.tfstate terraform.tfstate.backup demo.tfplan dev.txt
git status --short --untracked-files=all
```

Verified state permissions:

| File | Bytes | Mode |
|---|---:|---|
| terraform.tfstate | 311 | 600 |
| terraform.tfstate.backup | 1861 | 600 |

Mode `600` permits only the owner to read and write. Git check-ignore confirmed all five tested paths matched ignore rules. The final status showed only `.gitignore`, `.terraform.lock.hcl`, `main.tf` and `terraform.tfvars` as untracked in Day58.

### Repository structure to publish

```text
Terraform/Day58/
├── .gitignore
├── .terraform.lock.hcl
├── main.tf
├── terraform.tfvars
└── README.md
```

Keep the dependency lock file to reproduce provider selections. Do not commit `.terraform/`, state, backups, plans or generated reports. Screenshots are optional evidence; redact login details, internal IP addresses, secrets and unrelated system metadata before publishing. Raw terminal logs are not required by these Git commands.

### Git push commands

Save this downloaded file as `README.md` in the Day58 directory first. Then run:

```bash
cd ~/90-Days-of-DevOps/Terraform/Day58
ls -l README.md main.tf terraform.tfvars .gitignore .terraform.lock.hcl
git status --short
git add -- README.md main.tf terraform.tfvars .gitignore .terraform.lock.hcl
git diff --cached --stat
git diff --cached --name-only
# Review staged content and ensure no unrelated or sensitive files are staged.
git diff --cached
git commit -m "Day 58: Terraform Validation and Testing"
git push origin main
git status -sb
git log -1 --oneline
```

If unrelated files are already staged, stop and review before committing. If the current branch is not `main`, verify the intended branch before pushing. These commands assume the existing repository and remote are configured. Commit and push were not verified at documentation creation time.

Expected repository location after a successful push: [Day58](https://github.com/manasabitra1989/90-Days-of-DevOps/tree/main/Terraform/Day58).

## 8. Interview revision and completion summary

### Interview questions and answers

**1. What is the difference between fmt and validate?** Formatting standardizes HCL layout; validation checks syntax and internal configuration consistency.

**2. Does validate guarantee apply success?** No. Input values, provider credentials, quotas, runtime permissions and external failures may still cause errors.

**3. What is variable validation?** A custom condition that rejects unacceptable input values and provides a useful error message.

**4. Why did validate pass with stage?** The configuration itself was valid. Planning evaluated the actual input and rejected it through the custom validation rule.

**5. What is a precondition?** A resource or data-source assertion that verifies an assumption before the relevant operation.

**6. What is a postcondition?** An assertion that verifies expected resource or data-source results and blocks dependent operations if it fails.

**7. Does a failed postcondition roll back changes?** No. Previously completed changes are not automatically reverted.

**8. What is a check block?** A non-blocking infrastructure assertion in normal plan/apply operations. A failed check produces a warning.

**9. What is terraform test?** Terraform's native framework for automated configuration and resource behavior tests.

**10. What is a run block?** A named test operation with optional inputs, assertions and execution mode.

**11. What is expect_failures?** A list of checkable objects expected to fail custom validation during a negative test.

**12. Can terraform test create resources?** Yes. Apply is the default run command. Use plan-only tests or appropriate mocks when creation is unnecessary.

**13. What does TFLint do?** Detects Terraform linting issues and provider-specific problems through configured rules and plugins.

**14. What do Checkov and Trivy do?** Both detect IaC misconfigurations; Trivy additionally supports broad software vulnerability and secret scanning.

**15. Why do security findings need human review?** Scanners can miss problems or flag legitimate configurations; architecture and business context matter.

**16. What is idempotency?** Reapplying unchanged desired configuration should require no additional changes when actual infrastructure matches it.

**17. Why protect state and plan files?** They can contain sensitive values and infrastructure metadata; access restrictions and Git exclusions reduce exposure.

**18. Why commit the provider lock file?** It records dependency selections and checksums for consistent initialization.

### Troubleshooting quick reference

| Symptom | Action |
|---|---|
| fmt returns nonzero | Run fmt, review changes, repeat check. |
| Provider schema unavailable | Run init, inspect provider dependency errors. |
| Invalid environment | Restore an allowed value; rerun plan. |
| Apply fails after valid plan | Inspect error, permissions, provider access and state before retrying. |
| Unexpected destroy plan | Stop and review working directory, state and resource addresses. |
| Sensitive file appears in Git status | Review ignore rules and tracked status; do not commit it. |

### Completion evidence

| Objective | Status |
|---|---|
| Formatting, initialization, validation | Executed and verified |
| Positive and negative input plans | Executed and verified |
| Custom error and exit code | Verified |
| Apply, file inspection, state and no-change plan | Verified |
| Preconditions, postconditions and check blocks | Reference learning only |
| Native Terraform testing | Reference learning only |
| TFLint, Checkov, Trivy | Conceptual comparison only |
| Destroy and empty state | Verified |
| Git ignore and state permissions | Verified |
| GitHub publication | Pending verification |

**Key takeaway:** Valid syntax is not enough. Combine input validation, resource assertions, automated tests, static security analysis, human approval and verified cleanup to reduce infrastructure deployment risk.

### Further reading

- [Terraform validate](https://developer.hashicorp.com/terraform/cli/commands/validate)
- [Custom conditions](https://developer.hashicorp.com/terraform/language/expressions/custom-conditions)
- [Terraform tests](https://developer.hashicorp.com/terraform/language/tests)
- [Terraform test command](https://developer.hashicorp.com/terraform/cli/commands/test)
- [TFLint](https://github.com/terraform-linters/tflint)
- [Checkov](https://www.checkov.io/)
- [Trivy](https://trivy.dev/)

---

**Day 58 practical lab complete — local resources destroyed, no cloud infrastructure provisioned.**
