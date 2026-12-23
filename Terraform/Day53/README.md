# Day 53/90 — Terraform Modules

> DevOps Winter Arc | Infrastructure as Code | Reusable modules | Local, zero-cloud-cost lab

## 1. Objective and foundational terminology

### Foundation: what are we learning?

| Term | Meaning and practical relevance |
|---|---|
| DevOps | Practices that connect development and operations to deliver reliable software through collaboration and automation. |
| Platform Engineering | Building reusable tools and infrastructure capabilities that help application teams deliver software consistently. |
| Infrastructure as Code (IaC) | Defining infrastructure in machine-readable files rather than manually creating it. Code can be reviewed, repeated and versioned. |
| Terraform | An IaC tool that compares declared desired infrastructure with tracked actual infrastructure and proposes actions. |
| Declarative configuration | Describes what should exist, not a manual sequence of creation steps. Terraform determines the dependency order. |
| Desired state | What the configuration says should exist. Here it is a set of text files with specific contents. |
| Actual state | What really exists on the system. Terraform reads managed objects through providers to detect differences. |
| Resource lifecycle | Creation, inspection, modification or replacement, and deletion of a managed object. |
| Automation | Executing repeatable operations using code instead of repeating manual tasks. |
| Deployment | Delivering a version of an application or configuration to an environment. This lab only creates sample reports. |
| Health check | A test of service availability or correctness. Our health report is static text, not an actual test. |

**Analogy:** A reusable module is like a standard server-build template. Instead of writing the same build instructions for every environment, supply different settings to one tested template.


Build a reusable Terraform child module, call it from a root module with different inputs, consume its outputs, verify resource lifecycle and safely clean up. This lab simulates billing deployment and health reports; it does not deploy a billing application or real production infrastructure.

## 2. Lab environment

### Environment terminology

| Term | Explanation |
|---|---|
| OS | Operating system; manages files, processes and hardware. Debian is a Linux distribution. |
| WSL2 | Windows Subsystem for Linux 2; runs a Linux environment using virtualization on Windows. |
| linux_amd64 | Terraform binary built for Linux on 64-bit x86 processors. |
| CLI | Command-line interface; a program operated by typing commands. |
| Bash | A shell that interprets commands, variables, pipes and scripts. |
| Provider | Terraform plugin that implements operations for particular resource types. The local provider manages local objects; the AWS provider communicates with AWS APIs. |
| Plugin | Separately installed software extending Terraform's capabilities. |
| API | Application programming interface; a defined way for programs to request operations from other software. |
| Provider source | Registry identifier of the provider, here namespace `hashicorp` and name `local`. |
| Backend | Determines where Terraform stores state and how supported state operations are performed. The default local backend stores state on disk. |
| State | Terraform's record of managed resource identities and attributes. It is not the configuration itself. |
| Git | Version control software that records changes to source files. |
| GitHub | A hosting and collaboration service for Git repositories. |
| Repository | A version-controlled project and its change history. |
| Cloud resource | An object provided by a cloud service, such as an EC2 instance. None were created here. |
| Core utilities | Standard Linux command-line programs for file inspection and processing. |

Provider installation requires access to its distribution source unless a suitable cache or mirror is configured. A local lab does not incur AWS infrastructure charges.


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

### Module vocabulary and mental model

| Term | Meaning | Example |
|---|---|---|
| Root module | Entry-point configuration in the directory where Terraform runs | `Day53/` |
| Child module | Configuration invoked by another module | `modules/text_file/` |
| Module source | Location of reusable code | `./modules/text_file` |
| Module instance | A particular invocation of that code | `report_file` |
| Resource | An object Terraform manages | A text file |
| Resource type | Provider-defined kind of object | `local_file` |
| Input variable | Named parameter accepted by a module | `filename` |
| Argument | Value assigned to a parameter or resource setting | `filename = "./report.txt"` |
| Output | Named result exposed by a module | `file_path` |
| Interface | Contract of inputs and outputs available to callers | Three inputs, two outputs in the final child |
| Encapsulation | Hiding implementation details behind a defined interface | Caller reads `file_path` instead of reaching into child resource internals |
| Reusability | Using the same implementation in multiple contexts | Report and health module calls |
| Maintainability | Ease of understanding and safely modifying code | Fix shared implementation in one place |
| Standardization | Applying consistent rules across deployments | Same file format for both environments |
| DRY | Don't Repeat Yourself; avoid unnecessary duplicate implementation | One resource block reused twice |
| Dependency | An object or value needed by another operation | Output depends on the resource filename |
| Dependency graph | Terraform's representation of relationships used to order operations | Resource before dependent output |

A module is not a running service, virtual machine or separate Terraform process. Two module calls in this lab share one root state but have distinct resource addresses. Module reuse does not automatically isolate environments or create high availability.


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

### Linux commands and directory structure

| Syntax | Explanation |
|---|---|
| `cd` | Change the shell's current working directory. |
| `~` | Shell shorthand for the current user's home directory. |
| `/` | Separates directory components; at the start it denotes an absolute path. |
| `.` / `..` | Current directory / parent directory. |
| `mkdir -p` | Create directories and missing parents; existing directories are accepted. |
| `pwd` | Print the absolute working-directory path. |
| `terraform version` | Display installed Terraform version and platform. |
| `.tf` | Terraform configuration file extension, normally using HCL. |
| HCL | HashiCorp Configuration Language, a syntax for blocks, arguments and expressions. |
| `main.tf` | Conventional filename for primary resource or module definitions. |
| `variables.tf` | Conventional filename for input declarations. |
| `outputs.tf` | Conventional filename for output declarations. |
| `.gitignore` | Patterns telling Git which untracked files to ignore. |
| `.terraform.lock.hcl` | Dependency lock file recording selected provider versions and checksums. |

Terraform reads all top-level `.tf` files in a module together; these filenames are conventions, not execution order. Subdirectories are separate modules and are not loaded automatically.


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

### Read HCL and shell syntax line by line

- `cat > file <<'HCL'`: the shell redirects the following lines into the file. `cat` copies input to output; `>` creates or overwrites the destination. A here-document (`<<`) supplies multiline input until the delimiter `HCL` appears alone. Quoting the delimiter prevents Bash from expanding Terraform expressions such as `${path.module}`. The delimiter is arbitrary; the actual lab used `EOF`.
- `variable "filename" {`: a block of type `variable`, with label `filename`. Braces delimit the block body.
- `type = string`: an argument specifying that the input must be a text value. A string is a sequence of characters. Terraform can convert compatible values where appropriate.
- `default`: optional fallback value; absent here, so callers must supply an input.
- `resource "local_file" "this"`: resource block with type and local name. The provider implements the creation and deletion operations.
- `filename = var.filename`: left side is a provider argument, right side is an expression referencing the module input. These names need not be identical, though matching names improve readability.
- `content = var.content`: passes the desired file contents to the provider.
- `output "file_path"`: declares a named result. `value` specifies the expression returned to the caller.
- `local_file.this.filename`: attribute reference in the form `resource_type.resource_name.attribute`. An attribute is a named property of an object; some are supplied as arguments, others are computed by the provider.

**Data flow:** caller argument → child variable → resource argument → resource attribute → child output → caller. A reference also establishes an implicit dependency, allowing Terraform to determine operation order.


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

### Root module syntax explained

| Expression | Why it exists |
|---|---|
| `terraform {}` | Terraform-wide settings for this module. |
| `required_providers {}` | Declares provider dependencies and acceptable versions. |
| `local = { ... }` | Maps the local provider name to its source and constraint. |
| `version` | Limits eligible releases; not necessarily the exact installed release. |
| `module "report_file"` | Calls a child and assigns an instance name used in references and state. |
| `source = "./modules/text_file"` | Relative path to child code, resolved from the calling module. |
| `${...}` | String interpolation: evaluates an expression and inserts its value into text. |
| `path.module` | Filesystem path of the module containing the expression. |
| `module.report_file.file_path` | Reads the named output from the named child instance. |

A relative path is interpreted from a reference directory, unlike an absolute path beginning with `/`. In this lab the root module path evaluated to `.`. Passing the target path from the root avoids writing both instances to a shared child source directory. Provider version selection is separate from module version selection.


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

### Command and initialization vocabulary

| Command or term | Meaning |
|---|---|
| `terraform init` | Initializes the working directory: backend, child module sources and provider plugins. Does not create the declared files. |
| Dependency resolution | Finding compatible versions that satisfy all applicable constraints. |
| Provider installation | Obtaining the executable plugin that implements resource operations. |
| Signed provider | Provider package verified using its distribution signing mechanism; the observed installation reported HashiCorp signing. |
| Lock file | Records selected provider versions and package hashes for repeatable installations. |
| `.terraform/` | Local working directory containing installed dependencies and internal metadata. |
| JSON | JavaScript Object Notation, a structured data format using objects, arrays and values. |
| `modules.json` | Terraform-generated module installation metadata. `Key` identifies a module, `Source` its origin and `Dir` its local location. |
| `fmt` | Rewrites HCL into canonical formatting; does not change infrastructure. |
| `-recursive` | Also processes configuration files in subdirectories. |
| `validate` | Checks syntax and internal consistency after initialization. It does not prove credentials, external availability or every runtime value. |
| `plan` | Compares configuration, prior state and refreshed managed objects to propose actions. |
| `-out=...` | Writes an executable saved plan to a file. |
| `.tfplan` | Conventional extension for an opaque saved plan; it may contain sensitive values. |
| `show` | Displays human-readable information from a saved plan or state. |
| `known after apply` | A computed value that Terraform cannot determine at planning time. |

Plan symbols: `+` create, `~` update in place, `-` destroy, `-/+` destroy then create, `+/-` create then destroy. A plan is a proposed change, not proof that execution has succeeded.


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

### Apply, file inspection and state terminology

| Term or command | Meaning |
|---|---|
| `terraform apply day53.tfplan` | Executes the saved plan without another interactive approval. Review before running. |
| `ls -l` | Lists file metadata including mode, owner, group, size and modification time. |
| `cat` | Prints file contents. |
| `echo` | Prints text or a newline; useful when a file lacks a trailing newline. |
| `;` | Separates sequential shell commands. |
| Byte | Unit of digital data; these ASCII sample characters occupy one byte each. |
| `terraform output` | Reads root output values from state. |
| `terraform state list` | Lists addresses of managed resources in state. |
| `terraform state show ADDRESS` | Displays attributes for one tracked resource. |
| Resource address | Unique Terraform configuration identity, here `module.report_file.local_file.this`. |
| Resource ID | Provider-defined identifier for the managed object; this local provider uses a content-derived SHA1 value. Not the same as its Terraform address. |
| Computed attribute | Value determined by the provider, such as content hashes. |
| File mode | Permission bits for owner, group and others. `r`, `w`, `x` mean read, write and execute. |
| Umask | Process mask that removes permission bits during file creation. |

The observed mode `-rwxrwxr-x` is octal 0775. The provider requested 0777; the observed mode is consistent with a 0002 umask, but the umask was not measured in the supplied log. Text reports generally do not need execute permissions.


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

### Change management and idempotency

`sed` is a stream editor. `-i` edits the file in place; `s/old/new/` substitutes the first match per line. The escaped `\.` matches a literal period rather than the regular-expression wildcard. A regular expression is a pattern for matching text. Review the edited file before planning.

- **Refresh:** Terraform reads managed objects through providers to update its understanding of their current attributes during planning.
- **Drift:** Actual managed infrastructure differs from desired configuration, often after an out-of-band manual change. This step changes configuration intentionally; it is not a manual drift test.
- **In-place update:** Modify an existing object without recreating it.
- **Replacement:** Delete and recreate an object when an attribute cannot be updated in place. Here `content` forces replacement.
- **Idempotency:** Reapplying unchanged desired configuration against matching actual infrastructure should not require further changes. The observed no-change plan is evidence for this lab, not a guarantee for every provider or external system.
- **Downtime:** Time a service is unavailable. Destroy-before-create may introduce downtime for real infrastructure; these local files are harmless examples.

A platform engineer should review replacements before approving a production plan, especially databases, disks and network resources.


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

### Reuse and independent instances

`>>` appends instead of overwriting. We append a second module call and output while preserving the first. Run `init` when adding a module call so Terraform registers its source. The two module-qualified addresses prevent state identity collisions; distinct filenames prevent both resources from managing the same physical file.

**Analogy:** One standard server template can create a development server and a production server with different names and sizes. The template is shared, not the servers. Real environments should also have appropriate separate state, credentials and access controls.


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

### Environment and validation terminology

| Term | Explanation |
|---|---|
| Environment | Logical context for application development, testing or operation. |
| Development | Environment used to build and test early changes. |
| Preprod | Preproduction environment used to validate changes before live deployment. |
| Production | Live environment serving real users or workloads. Here it is only a sample label. |
| Parameterization | Making behavior configurable through inputs rather than hardcoding one value. |
| `description` | Human-readable documentation for an input or output. |
| `validation` | Custom rule that rejects unacceptable variable values. |
| `condition` | Boolean expression, evaluating to true or false. |
| `contains(collection, value)` | Function that checks whether a value is present in a collection. |
| List / tuple literal | Bracketed sequence of values, here three permitted strings. |
| `error_message` | Message displayed when the validation condition fails. |
| `\n` | Escape sequence representing a newline within an HCL string. |
| Blast radius | Scope of resources or systems potentially affected by a change. |
| Breaking change | Change that makes existing consumers incompatible, such as adding a required input without a default. |

The environment validation is configured and valid inputs worked. An invalid-input test was not executed. To test it optionally in a disposable copy, change one environment to `invalid`, run `terraform plan`, confirm the validation error, then restore the valid value. Do not apply an invalid configuration.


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

### Hashes, checksums and shell verification

A **hash function** transforms bytes into a fixed-length digest. **SHA256** (Secure Hash Algorithm, 256-bit) produces 32 bytes, commonly represented by 64 hexadecimal characters. Hexadecimal uses digits 0–9 and letters a–f. A **checksum** is a value used to check data consistency. A **cryptographic hash** is designed to make finding matching or reversing inputs computationally difficult. It is not encryption, which is designed to be reversible with a key.

| Term | Explanation |
|---|---|
| `content_sha256` | Provider-computed hexadecimal SHA256 digest of file contents. |
| SHA1 / SHA512 / MD5 | Other hash algorithms visible in state. SHA1 and MD5 are unsuitable for modern adversarial collision-resistance requirements. |
| Base64 | Encoding binary data as printable text; not encryption. |
| File integrity | Assurance that bytes match an expected reference. |
| Authenticity | Assurance of origin; matching an untrusted hash alone does not establish it. |
| Artifact | Build or release output, such as a package or archive. |
| Manifest | File listing artifacts and associated metadata or hashes. |
| Digital signature | Cryptographic evidence that can verify origin and integrity against a trusted key. |
| `sha256sum` | Linux command calculating the SHA256 digest of actual file bytes. |
| `terraform output -raw` | Prints a primitive output directly without normal display quoting. |
| `$(...)` | Bash command substitution; inserts a command's output into an expression. |
| Pipe (`|`) | Sends standard output of one command into standard input of another. |
| `awk '{print $1}'` | Selects the first whitespace-separated field, here the digest. |
| `[ ... ]` | Shell test command; spaces around brackets and operands matter. |
| `=` | String equality operator inside this test. |
| `if`, `then`, `else`, `fi` | Shell conditional: execute one branch if the test succeeds, otherwise the other. |
| Exit status | Numeric command result; zero conventionally indicates success. |

The comparison independently calculates the file hash and compares it with the recorded Terraform output. Even one changed newline changes the bytes and generally changes the digest. In release operations, obtain the expected digest from a trusted source before verifying a downloaded package.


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

### Registry, networking and release vocabulary

| Term | Explanation |
|---|---|
| Registry | Catalog and distribution service for reusable Terraform providers and modules. |
| Namespace | Publisher or organization portion of a Registry address. |
| Semantic versioning | MAJOR.MINOR.PATCH convention: incompatible changes, compatible features, compatible fixes respectively. Actual publishers may vary. |
| Version pinning | Selecting an exact tested release rather than accepting arbitrary upgrades. |
| Version constraint | Rule describing acceptable releases. `~>` is the pessimistic constraint operator. |
| Git tag | Named reference typically used to label a release; tags can be moved unless protected. |
| Commit | Recorded snapshot of changes, identified by a hash. A full commit ID is stronger for immutable source selection than a movable tag. |
| `?ref=` | Git module source query parameter selecting a branch, tag or commit. |
| AWS | Amazon Web Services, a cloud platform. |
| VPC | Virtual Private Cloud, a logically isolated virtual network. |
| CIDR | Classless Inter-Domain Routing notation, specifying an IP address range with prefix length. `10.0.0.0/16` contains 65,536 IPv4 addresses. |
| Subnet | Smaller network range within a VPC; a `/24` contains 256 IPv4 addresses before AWS reservations. |
| Availability Zone (AZ) | Isolated location within an AWS region. `ap-south-1` is the Mumbai region. |
| Route table | Rules determining where network traffic is forwarded. |
| Public subnet | Subnet with a route to an internet gateway; internet connectivity also requires suitable addressing and security rules. |
| Private subnet | Subnet without a direct internet-gateway route. |
| NAT gateway | Network Address Translation service allowing suitable outbound connections from private subnets; may incur charges. |
| EC2 / EKS / RDS | AWS virtual compute, managed Kubernetes, and managed relational database services respectively. |

Registry module examples are conceptual only. `enable_nat_gateway = false` does not guarantee a free AWS deployment. Never execute the example as part of this local exercise.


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

### Safe destruction terminology

`plan -destroy` proposes removing all managed objects in the current state; `show` allows inspection before execution. A saved destroy plan is applied with ordinary `apply PLANFILE`. `terraform destroy` is a convenience command for destroy-mode apply. A destructive operation removes managed objects, not the HCL source. An empty resource list means no managed resource addresses remain; it does not mean the state file has zero bytes. The no-outputs warning is expected because outputs were removed from state. Do not run refresh just to suppress it.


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

### Git and security terminology

| Term or pattern | Explanation |
|---|---|
| `.terraform/` | Ignore generated working directories and provider cache. |
| `*.tfstate` | Match state filenames; `*` is a wildcard. |
| `*.tfstate.*` | Match backups and related state files. |
| `*.tfplan` | Match saved plans, which may expose sensitive data. |
| `*.tfvars` / `*.tfvars.json` | Variable value files; may contain credentials. Safe example files can be tracked separately. |
| `crash.log` / `crash.*.log` | Diagnostic logs that can contain internal details. |
| Override files | Special Terraform files that can modify other configuration definitions. |
| `/report.txt` | Leading slash anchors the ignore pattern to this `.gitignore` directory. |
| `rm -f` | Removes named files without prompting and tolerates missing files. Use only reviewed explicit paths. |
| `git check-ignore -v` | Shows the matching ignore rule and source line for an untracked path. |
| `fmt -check` | Checks formatting without rewriting files; nonzero status indicates formatting issues. |
| Plaintext | Data readable without decryption. State and plans may contain plaintext secrets. |
| Credentials | Authentication information such as passwords, access keys or tokens. |
| Least privilege | Grant only permissions needed for the task. |
| Redaction | Removing sensitive information from screenshots or logs before sharing. |
| Tracked file | File already recorded by Git; ignore rules do not automatically untrack it. |

The state backup remained locally after cleanup. Ignoring a file is not encryption or deletion. Restrict local access and follow organizational retention policies.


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

### Git publication and command vocabulary

`git clone` creates a local copy of a remote repository. A remote is a named repository connection; `origin` is the usual default. A branch is a named line of development, such as `main`. Staging selects changes for the next commit. `git add` stages files, `git diff --cached --name-only` lists staged paths, `git commit` records a snapshot, and `git push` publishes commits to a remote. `git status` reports working-tree and staging status; `git log -1 --oneline` shows the latest commit in compact form.

After adding README and reviewed screenshots, run from Day53:

```bash
git status --short -- .
git add -- .gitignore .terraform.lock.hcl main.tf outputs.tf modules/ README.md
# Add screenshots separately only if present and reviewed.
git diff --cached --name-only
git diff --cached --stat
# After confirming no unrelated or sensitive staged files:
git commit -m "Day 53: Terraform reusable modules"
git push origin main
git log -1 --oneline
git status
```

Publication was not verified in the supplied terminal output. Review staged content before committing; the command assumes the intended branch is `main`.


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

### Advanced production concepts introduced here

| Term | Explanation |
|---|---|
| Portability | Ability to reuse code in another compatible project or environment with minimal changes. |
| Remote state | State stored in a shared remote backend instead of only on a workstation. |
| Encryption at rest | Protecting stored data using cryptography. |
| State locking | Preventing conflicting concurrent state operations when the backend supports it. |
| Access control | Restricting who can read or modify resources and state. |
| CI/CD | Continuous integration and continuous delivery/deployment; automated checks and controlled delivery of changes. |
| Negative test | Intentionally invalid input to confirm a system rejects it. |
| Positive test | Valid input to confirm expected behavior. |
| Regression test | Checks that changes do not break previously working behavior. |
| Health probe | Actual automated check of service readiness or availability. |
| High availability | Designing services to remain available despite component failures. Module reuse alone does not provide it. |

These are recommended production practices, not features implemented or verified in this local exercise.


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
