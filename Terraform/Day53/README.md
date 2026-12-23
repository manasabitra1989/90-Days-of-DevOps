# Day 53/90 — Terraform Modules

> DevOps Winter Arc | Infrastructure as Code | Reusable modules | Local, zero-cloud-cost lab

## 1. Objective

Build a reusable Terraform child module, call it from a root module with different inputs, consume its outputs, verify resource lifecycle and safely clean up. This lab simulates billing deployment and health reports; it does not deploy a billing application or real production infrastructure.

## 2. Lab environment

| Component | Verified value |
|---|---|
| OS | Debian 13 on WSL2 |
| Terraform | v1.17.3, linux_amd64 |
| Provider | hashicorp/local v2.9.1 |
| Provider constraint | `~> 2.5` |
| Backend | Default local state |
| Cloud resources | None |

Prerequisites: Terraform, Git, Bash and Linux core utilities (`sha256sum`, `awk`). Internet access may be needed for initial provider installation.

## 3. Module fundamentals

A module is a collection of Terraform configuration files in a directory. The root module is the configuration in the working directory; a child module is called using a `module` block. A module is not itself a provider or resource. It encapsulates resource definitions behind an interface of inputs and outputs.

```mermaid
flowchart TD
    R[Root module] --> A[report_file instance]
    R --> B[health_file instance]
    A --> M[Shared text_file module source]
    B --> M
    A --> F[report.txt - preprod]
    B --> H[health.txt - production]
    F --> O[Root outputs: paths and checksums]
    H --> O
```

Both calls use the same source code but have independent resource addresses and inputs. The module source is reused; the resources are not shared.

## 4. Create the project

```bash
cd ~/90-Days-of-DevOps/Terraform
mkdir -p Day53/modules/text_file
cd Day53
pwd
terraform version
```

The final version-controlled layout is:

```text
Day53/
├── .gitignore
├── .terraform.lock.hcl
├── README.md
├── main.tf
├── outputs.tf
└── modules/
    └── text_file/
        ├── main.tf
        ├── variables.tf
        └── outputs.tf
```

## 5. Build the initial child module

### Input interface

```bash
cat > modules/text_file/variables.tf <<'HCL'
variable "filename" {
  type = string
}

variable "content" {
  type = string
}
HCL
```

Both inputs are required because they have no defaults. The calling module supplies values; `var.filename` and `var.content` refer to those values inside the child.

### Resource implementation

```bash
cat > modules/text_file/main.tf <<'HCL'
resource "local_file" "this" {
  filename = var.filename
  content  = var.content
}
HCL
```

`local_file` is the resource type; `this` is its local name, not a reserved keyword. Writing this configuration alone does not create a file.

### Output interface

```bash
cat > modules/text_file/outputs.tf <<'HCL'
output "file_path" {
  value = local_file.this.filename
}
HCL
```

Outputs expose selected values to callers without requiring the caller to reference internal resources directly.

## 6. Call the child from the root module

```bash
cat > main.tf <<'HCL'
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

module "report_file" {
  source   = "./modules/text_file"
  filename = "${path.module}/report.txt"
  content  = "Created by a reusable Terraform module."
}
HCL

cat > outputs.tf <<'HCL'
output "generated_file" {
  value = module.report_file.file_path
}
HCL
```

- `source` identifies the child directory relative to the calling module.
- `report_file` is the module instance name.
- `path.module` refers to the directory of the module containing the expression (here the root).
- `module.report_file.file_path` reads the child output.
- `~> 2.5` allows provider versions from 2.5 up to, but excluding, 3.0. The lock file records the selected provider version.

## 7. Initialize, format, validate and plan

```bash
terraform init
cat .terraform/modules/modules.json
terraform fmt -recursive
terraform validate
terraform plan -out=day53.tfplan
```

Observed results (abridged):

```text
Initializing modules...
- report_file in modules/text_file
Installed hashicorp/local v2.9.1 (signed by HashiCorp)
Terraform has been successfully initialized!
Success! The configuration is valid.
# module.report_file.local_file.this will be created
Plan: 1 to add, 0 to change, 0 to destroy.
```

`init` prepares the backend, module dependencies and providers. `fmt -recursive` formats root and child files. `validate` checks configuration consistency; it is not a guarantee that every runtime operation will succeed. `plan -out` saves the proposed actions for review and application.

The generated `.terraform/modules/modules.json` listed the root and `report_file` instance. It is internal working data, not a file to edit or commit.

## 8. Apply and inspect the resource

```bash
terraform apply day53.tfplan
ls -l report.txt
cat report.txt; echo
terraform output
terraform state list
terraform state show module.report_file.local_file.this
```

Observed:

```text
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
generated_file = "./report.txt"
Created by a reusable Terraform module.
module.report_file.local_file.this
```

The initial file contained 39 bytes. The fully qualified address identifies the module instance, resource type and local resource name. State records the mapping between configuration and managed objects, including file content and computed hashes. Treat state as sensitive.

## 9. Change a root input and observe replacement

```bash
sed -i 's/Created by a reusable Terraform module\./Billing application deployment report - Version 2./' main.tf
terraform fmt -recursive
terraform validate
terraform plan -out=updated.tfplan
terraform show updated.tfplan
terraform apply updated.tfplan
cat report.txt; echo
terraform state list
terraform plan
```

Observed plan and apply:

```text
# module.report_file.local_file.this must be replaced
Plan: 1 to add, 0 to change, 1 to destroy.
Apply complete! Resources: 1 added, 0 changed, 1 destroyed.
Billing application deployment report - Version 2.
No changes. Your infrastructure matches the configuration.
```

The local provider required replacement when content changed. The address stayed the same, but the resource ID changed. Not every Terraform input change requires replacement: the provider and changed attributes determine the action. `-/+` means destroy then create. A subsequent no-change plan demonstrates idempotency for this configuration.

## 10. Reuse the same child module

```bash
cat >> main.tf <<'HCL'

module "health_file" {
  source   = "./modules/text_file"
  filename = "${path.module}/health.txt"
  content  = "Billing application health check - All services operational."
}
HCL

cat >> outputs.tf <<'HCL'

output "health_file_path" {
  value = module.health_file.file_path
}
HCL

terraform init
terraform fmt -recursive
terraform validate
terraform plan -out=reuse.tfplan
terraform apply reuse.tfplan
cat report.txt; echo
cat health.txt; echo
terraform output
terraform state list
terraform plan
```

Observed:

```text
Plan: 1 to add, 0 to change, 0 to destroy.
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
generated_file = "./report.txt"
health_file_path = "./health.txt"
module.health_file.local_file.this
module.report_file.local_file.this
No changes. Your infrastructure matches the configuration.
```

The existing report was unchanged. The new instance created only the health report. One source directory now serves two independent module instances. Always use distinct target filenames to avoid competing ownership of the same file.

## 11. Extend the child interface with environment validation

```bash
cat >> modules/text_file/variables.tf <<'HCL'

variable "environment" {
  type        = string
  description = "Deployment environment"

  validation {
    condition = contains(
      ["development", "preprod", "production"],
      var.environment
    )
    error_message = "Invalid deployment environment."
  }
}
HCL

cat > modules/text_file/main.tf <<'HCL'
resource "local_file" "this" {
  filename = var.filename
  content  = "${var.content}\nEnvironment: ${var.environment}\n"
}
HCL
```

The `contains` function checks membership in the allowed list. The new required input must be supplied by every caller. `\n` inserts newline characters. A shared implementation change can affect every instance: this is the blast radius of a module change.

Update the root to supply both environments:

```bash
cat > main.tf <<'HCL'
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

module "report_file" {
  source      = "./modules/text_file"
  filename    = "${path.module}/report.txt"
  content     = "Billing application deployment report - Version 2."
  environment = "preprod"
}

module "health_file" {
  source      = "./modules/text_file"
  filename    = "${path.module}/health.txt"
  content     = "Billing application health check - All services operational."
  environment = "production"
}
HCL
```

## 12. Expose SHA256 checksums

```bash
cat >> modules/text_file/outputs.tf <<'HCL'

output "file_checksum" {
  value       = local_file.this.content_sha256
  description = "SHA256 checksum of the generated file"
}
HCL

cat >> outputs.tf <<'HCL'

output "report_checksum" {
  value = module.report_file.file_checksum
}

output "health_checksum" {
  value = module.health_file.file_checksum
}
HCL

terraform fmt -recursive
terraform validate
terraform plan -out=environment.tfplan
terraform show environment.tfplan
terraform apply environment.tfplan
```

Observed:

```text
Plan: 2 to add, 0 to change, 2 to destroy.
Apply complete! Resources: 2 added, 0 changed, 2 destroyed.
```

Both resources required replacement because their generated content changed. The root now exposes four outputs.

```bash
cat report.txt
cat health.txt
terraform output
sha256sum report.txt health.txt
```

Actual file contents:

```text
Billing application deployment report - Version 2.
Environment: preprod
```

```text
Billing application health check - All services operational.
Environment: production
```

Actual SHA256 values:

```text
3a6dd63404c36198ad499e6216ae08926dedb5896ba0b6c11d44e02fd66f7122  report.txt
4f9c7ab610f903c94d265357026ce67f4354c2a7c4581166b17333b42b00ef9e  health.txt
```

Independent verification:

```bash
if [ "$(terraform output -raw report_checksum)" = "$(sha256sum report.txt | awk '{print $1}')" ]; then
    echo "PASS: Report checksum matches"
else
    echo "FAIL: Report checksum mismatch"
fi

if [ "$(terraform output -raw health_checksum)" = "$(sha256sum health.txt | awk '{print $1}')" ]; then
    echo "PASS: Health checksum matches"
else
    echo "FAIL: Health checksum mismatch"
fi
```

Actual result:

```text
PASS: Report checksum matches
PASS: Health checksum matches
```

`terraform output -raw` removes display quotes; `sha256sum` hashes the actual bytes; `awk` selects the first field. Matching hashes verify consistency with the recorded content, not authenticity against a malicious source. In release engineering, compare artifacts against a trusted checksum or signed manifest.

```bash
terraform state list
terraform plan
```

Both resource addresses were present and the final normal plan reported no changes.

## 13. Terraform Registry and versioning

The [Terraform Registry](https://registry.terraform.io/) hosts providers and reusable modules. One example is the [AWS VPC module](https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws/latest), which manages networking components such as VPCs, subnets and routing.

Illustrative configuration only — do not add this to the local lab:

```hcl
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.0.0"

  name = "billing-vpc"
  cidr = "10.0.0.0/16"
  azs             = ["ap-south-1a", "ap-south-1b"]
  private_subnets = ["10.0.1.0/24", "10.0.2.0/24"]
  public_subnets  = ["10.0.3.0/24", "10.0.4.0/24"]
  enable_nat_gateway = false
}
```

The version is illustrative, not a verified latest release. No AWS module was initialized or applied.

| Constraint | Meaning |
|---|---|
| `5.0.0` | Exact version |
| `~> 5.0.0` | 5.0.x patch releases |
| `~> 5.0` | 5.x releases |
| `>= 5.0.0` | 5.0.0 or newer |

Registry modules support `version`; local directory modules do not. Git sources can be pinned using `?ref=` with a tag or commit. `.terraform.lock.hcl` locks provider selections, not remote module versions. Review upgrades in development, test in preproduction and approve the production plan before applying.

To reuse this child in another project, copy or reference the module directory using an appropriate relative path, or publish it in a dedicated version-controlled module repository. Supply all three required inputs and consume the two outputs. A standalone reusable child should explicitly declare its provider source and compatible version constraints; this lab relied on the inferred `hashicorp/local` source and root constraint.

## 14. Safe destruction and verification

```bash
terraform state list
ls -l report.txt health.txt
terraform plan -destroy -out=destroy.tfplan
terraform show destroy.tfplan
terraform apply destroy.tfplan
ls -l report.txt health.txt
terraform state list
terraform output
terraform plan -destroy
```

Actual results:

```text
Plan: 0 to add, 0 to change, 2 to destroy.
Apply complete! Resources: 0 added, 0 changed, 2 destroyed.
ls: cannot access 'report.txt': No such file or directory
ls: cannot access 'health.txt': No such file or directory
Warning: No outputs found
No changes. No objects need to be destroyed.
```

The state list was empty. The configuration remained intact. Applying a saved plan executes it without another interactive approval prompt, so review it first. A normal plan after destruction would propose recreating the two files; a destroy plan correctly reports nothing left to delete.

## 15. Git security and cleanup

```bash
cat > .gitignore <<'IGNORE'
.terraform/
*.tfstate
*.tfstate.*
*.tfplan
*.tfvars
*.tfvars.json
crash.log
crash.*.log
override.tf
override.tf.json
*_override.tf
*_override.tf.json
/report.txt
/health.txt
IGNORE

rm -f day53.tfplan updated.tfplan reuse.tfplan environment.tfplan destroy.tfplan

git check-ignore -v terraform.tfstate terraform.tfstate.backup destroy.tfplan .terraform/ report.txt health.txt
git check-ignore .terraform.lock.hcl
terraform fmt -check -recursive
terraform validate
```

The actual ignore rules included equivalent explanatory comments. All six unwanted paths matched the ignore rules. The provider lock file was not ignored. Formatting and validation passed. The local state and backup were retained but excluded from Git. A backup can contain historical values even after resources are destroyed. Never commit credentials, raw state, saved plans or sensitive terminal screenshots.

## 16. Lifecycle evidence summary

| Stage | Add | Change | Destroy |
|---|---:|---:|---:|
| Initial module | 1 | 0 | 0 |
| Modify report content | 1 | 0 | 1 |
| Reuse module | 1 | 0 | 0 |
| Extend shared module | 2 | 0 | 2 |
| Final no-change plan | 0 | 0 | 0 |
| Cleanup | 0 | 0 | 2 |

Final active resources: **0**. Both independent checksum comparisons passed. No cloud resources were created.

## 17. Reproduce from the final repository

The committed configuration represents the final two-instance version, not the initial one-instance stage. To reproduce the final lab directly:

```bash
git clone https://github.com/manasabitra1989/90-Days-of-DevOps.git
cd 90-Days-of-DevOps/Terraform/Day53
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -out=final.tfplan
terraform apply final.tfplan
terraform output
sha256sum report.txt health.txt
terraform plan
terraform plan -destroy -out=destroy.tfplan
terraform show destroy.tfplan
terraform apply destroy.tfplan
terraform state list
terraform plan -destroy
rm -f final.tfplan destroy.tfplan
```

The initial plan should add two resources. Review all plans before applying. The GitHub path becomes usable once Day 53 is pushed.

## 18. Troubleshooting guide

| Symptom | Likely cause | Resolution |
|---|---|---|
| Module not installed | New or changed module source | Run `terraform init` |
| Unsupported argument | Child variable missing or misspelled | Check `variables.tf` and caller arguments |
| Missing required argument | Caller omitted required input | Supply the input in every instance |
| Invalid deployment environment | Value outside allowed list | Use development, preprod or production |
| Unsupported attribute | Child output not declared or wrong name | Check child `outputs.tf` |
| Unexpected replacement | Provider requires recreation | Inspect plan and assess impact before apply |
| Checksum mismatch | File bytes changed or wrong file compared | Inspect file and run a fresh plan |
| No outputs after destroy | State has no current outputs | Expected after cleanup |
| State appears in Git staging | Ignore rules do not affect already tracked files | Inspect staged files and remove sensitive files from tracking safely |

## 19. Interview revision

1. **What is a Terraform module?** A directory of Terraform configuration used as a unit of infrastructure code.
2. **Root versus child?** Root is the working configuration; a child is invoked by a module block.
3. **How do you pass inputs?** Declare child variables and supply matching arguments in the caller.
4. **How do you access child outputs?** `module.<instance>.<output>`.
5. **Why use modules?** Reuse, standardization, encapsulation and maintainability.
6. **Can one module create multiple resources?** Yes; each instance can contain multiple resources and nested modules.
7. **What is module source?** The location of the module code, such as a local directory, Registry or Git repository.
8. **What is a good module interface?** Typed, documented inputs, useful outputs, validation and minimal assumptions.
9. **Does a module change affect all callers?** Potentially; review each instance and its plan.
10. **Does every input change replace a resource?** No; provider behavior determines whether changes are in-place or require replacement.
11. **How do you control module upgrades?** Pin tested versions or immutable Git refs and review plans.
12. **Does the dependency lock file lock modules?** No; it records provider dependencies.
13. **What is idempotency?** Repeated execution against unchanged desired and actual state requires no additional changes.
14. **Why avoid state in Git?** It may contain sensitive values and internal resource information.
15. **What happens after destroy?** Managed objects are removed; configuration remains and can recreate them.

## 20. Production improvements and limitations

- Explicitly declare child provider requirements for portable module reuse.
- Set least-privilege file permissions, such as `file_permission = "0644"`, or stricter where appropriate. This lab used provider defaults and the observed files were mode 0775.
- Add automated negative tests for invalid environment inputs. Positive validation passed, but the negative case was not executed in this lab.
- Use separate state and appropriate access controls for real environments. The two environment labels here shared a single local state.
- Use remote encrypted state, locking where supported, reviewed CI/CD plans and versioned modules for team infrastructure.
- The health report is static sample text, not a live health probe.

## 21. References

- [Terraform modules](https://developer.hashicorp.com/terraform/language/modules)
- [Module syntax](https://developer.hashicorp.com/terraform/language/modules/syntax)
- [Dependency lock file](https://developer.hashicorp.com/terraform/language/files/dependency-lock)
- [Local file resource](https://registry.terraform.io/providers/hashicorp/local/latest/docs/resources/file)

**Lab status:** Practical implementation and cleanup verified. Repository publication is a separate step.
