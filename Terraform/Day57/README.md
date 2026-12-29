# Day 57/90 — Terraform Functions & Expressions

> DevOps Winter Arc | Infrastructure as Code | Local-only hands-on lab

![Terraform](https://img.shields.io/badge/Terraform-1.17.3-844FBA) ![Provider](https://img.shields.io/badge/Local_provider-2.9.1-844FBA) ![Lab](https://img.shields.io/badge/Practical_lab-Completed-success)

## 1. Overview and learning objectives

Terraform is an Infrastructure as Code (IaC) tool: infrastructure is described in configuration files rather than created manually. This lab explores how expressions, functions and iteration make those configurations reusable and flexible.

| Environment | Details |
|---|---|
| Operating environment | Linux on WSL2 |
| Terraform | v1.17.3, linux_amd64 |
| Provider | hashicorp/local v2.9.1 |
| Working directory | `Terraform/Day57` |
| Cloud resources | None |
| Cloud cost | ₹0 |

**Learning objectives:** expressions, interpolation, built-in functions, conditionals, list and map transformations, `count`, `for_each`, dynamic blocks, console testing, stable resource addressing and safe cleanup.

```mermaid
flowchart TD
    A[Environment map] --> B[Expressions and functions]
    B --> C[Resource for_each]
    C --> D[dev.txt]
    C --> E[test.txt]
    C --> F[prod.txt]
    D --> G[Terraform state]
    E --> G
    F --> G
```

The practical lab uses local text files as a safe stand-in for independently managed environments. DEV means development, TEST means testing, PROD means production, and UAT means user acceptance testing. These are labels for local files, not actual deployed environments.

## 2. Terraform expressions and built-in functions

An **expression** is configuration syntax that evaluates to a value. A **literal** is a directly written value; a **reference** retrieves another value; an **operator** combines or compares values; a **function** performs a predefined operation.

| Expression type | Example | Result or purpose |
|---|---|---|
| Literal | `"billing"` | A string (text value) |
| Arithmetic | `2 + 3` | `5` |
| Reference | `var.environments` | Retrieves an input variable |
| Function | `upper("billing")` | `BILLING` |
| Comparison | `"prod" == "prod"` | `true` |
| Interpolation | `"${upper("dev")}.txt"` | `DEV.txt` |
| Conditional | `true ? "yes" : "no"` | `yes` |

**String interpolation** inserts an evaluated expression into a string using `${...}`. In this lab, `${each.key}.txt` derives a filename from the current map key. `${upper(each.key)}: ${each.value}` combines an uppercase environment name with its description.

A **collection** contains multiple values. A list is an ordered sequence; a map associates unique string keys with values. `map(string)` requires string values. A tuple is a sequence whose element types are individually defined; Terraform can often convert tuples to lists automatically.

### Built-in functions — verified console examples

| Function | Expression | Actual result | Purpose |
|---|---|---|---|
| `length` | `length(["dev", "test", "prod"])` | `3` | Count collection elements |
| `upper` | `upper("winter arc")` | `"WINTER ARC"` | Uppercase text |
| `lower` | `lower("PRODUCTION")` | `"production"` | Lowercase text |
| `join` | `join(", ", ["dev", "test", "prod"])` | `"dev, test, prod"` | Combine strings with a separator |
| `split` | `split("-", "billing-prod-01")` | `["billing", "prod", "01"]` | Separate text into a list |
| `replace` | `replace("billing-dev", "dev", "prod")` | `"billing-prod"` | Substitute matching text |
| `format` | `format("server-%02d", 1)` | `"server-01"` | Format an integer with two digits and zero padding |
| `lookup` | `lookup({dev="small", prod="large"}, "test", "medium")` | `"medium"` | Retrieve a map entry or fallback |
| `file` | `file("${path.module}/main.tf")` | Contents of main.tf | Read an existing UTF-8 file |
| `try` | `try(var.environments["uat"], "Not configured")` | `"Not configured"` | Return first expression without a dynamic evaluation error |
| `coalesce` | `coalesce(null, "", "default")` | `"default"` | Return first non-null, non-empty-string argument |
| `keys` | `keys(var.environments)` | `["dev", "prod", "test"]` | Retrieve map keys in lexicographic order |
| `values` | `values(var.environments)` | Development, Production, Testing descriptions | Retrieve values in corresponding key order |

`null` represents absence of a value. `try` does not catch every possible error: statically invalid references cannot be rescued by it. `coalesce` is not an error handler and requires compatible argument types. `file` reads a file that already exists when Terraform evaluates the configuration; it does not create dependencies on files generated during apply.

### Conditional expressions

```hcl
condition ? true_value : false_value
```

The condition evaluates to a Boolean (`true` or `false`). Terraform selects one of the two branches, which must have compatible result types.

```hcl
"prod" == "prod" ? "Production" : "Non-Production"
"dev" == "prod" ? "Production" : "Non-Production"
```

Actual results: `"Production"` and `"Non-Production"` respectively.

| Operator | Meaning |
|---|---|
| `==`, `!=` | Equal, not equal |
| `>`, `<`, `>=`, `<=` | Numeric comparisons |
| `&&`, `||`, `!` | Logical AND, OR, NOT |
| `=` | Assign a configuration argument; not an equality test |

Production use case (illustrative only): `var.environment == "prod" ? 30 : 7` selects a backup retention period in days.

### For expressions

A `for` expression transforms or filters a collection without independently creating infrastructure.

```hcl
[for name in ["dev", "test", "prod"] : upper(name)]
```

Verified result: `["DEV", "TEST", "PROD"]`.

```hcl
[for name in keys(var.environments) : upper(name)]
```

Verified result: `["DEV", "PROD", "TEST"]`. The original list order is preserved in the first example, while `keys()` returns sorted map keys in the second.

Additional reference examples (not executed in the lab):

```hcl
{for env, description in var.environments : env => upper(description)}
[for name in ["dev", "test", "prod"] : upper(name) if name != "test"]
```

The first builds an object of transformed values; the second filters out TEST before returning uppercase names. Square brackets produce a tuple and curly braces produce an object, which can be converted to list or map types as appropriate.

## 3. Resource iteration and dynamic blocks

A **meta-argument** is a Terraform language feature that controls resource behavior independently of provider-specific arguments.

### count vs for_each

`count` creates a specified number of instances and addresses them by zero-based numeric index. `for_each` creates instances from a map or set of strings and addresses them by key. A set is an unordered collection of unique values.

```hcl
# Reference example only
resource "local_file" "demo" {
  count    = 3
  filename = "${path.module}/server-${count.index}.txt"
  content  = "Server ${count.index}"
}
```

Addresses: `local_file.demo[0]`, `local_file.demo[1]`, `local_file.demo[2]`.

| Feature | count | for_each |
|---|---|---|
| Input | Non-negative integer | Map or set of strings |
| Identity | Numeric index | Stable key |
| Access | `count.index` | `each.key`, `each.value` |
| Best fit | Interchangeable instances | Individually named instances |
| Removing an item | Index shifts can affect other instances | Removing a key targets that instance, provided other configuration is unchanged |

Both require instance identities to be known before apply. Neither guarantees that a resource will never be replaced: provider requirements, drift and configuration changes still matter.

### Dynamic blocks — reference only

A dynamic block generates repeated nested blocks within a resource. An ingress rule describes allowed incoming network traffic. A CIDR block identifies an IP address range; TCP is a transport protocol. The following AWS security group example illustrates the concept only. It was not added to the active configuration or deployed.

```hcl
variable "allowed_ports" {
  type    = list(number)
  default = [80, 443, 8080]
}

resource "aws_security_group" "app" {
  name = "billing-app-sg"

  dynamic "ingress" {
    for_each = var.allowed_ports
    content {
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = ["10.0.0.0/16"]
    }
  }
}
```

`dynamic "ingress"` names the nested block, `for_each` iterates over ports, `ingress.value` is the current port, and `content` defines the generated block. This produces three ingress blocks inside one security group resource. For real AWS deployments, consider standalone security group rule resources and the provider's current recommendations; do not mix conflicting inline and standalone rule management.

| Construct | Output |
|---|---|
| `for` expression | Transformed collection |
| Resource `for_each` | Independently addressed resource instances |
| `dynamic` block | Repeated nested configuration blocks |

## 4. Hands-on lab: environment file generation

### Create the working directory

```bash
cd ~/90-Days-of-DevOps/Terraform
mkdir -p Day57
cd Day57
pwd
terraform version
```

`mkdir -p` creates the directory if necessary; `cd` changes the working directory; `pwd` prints its path. The existing repository naming convention (`Day57`) was used instead of the assignment's suggested directory name.

### Initial main.tf

```hcl
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

variable "environments" {
  type = map(string)
  default = {
    dev  = "Development environment"
    test = "Testing environment"
    prod = "Production environment"
  }
}

resource "local_file" "environment" {
  for_each = var.environments
  filename = "${path.module}/${each.key}.txt"
  content  = "${upper(each.key)}: ${each.value}"
}
```

| Configuration element | Explanation |
|---|---|
| `terraform` | Terraform-wide settings |
| `required_providers` | Declares required provider plugins |
| `source` | Provider registry address |
| `~> 2.5` | Allows versions from 2.5 up to, but not including, 3.0 |
| `variable` | Declares configurable input |
| `default` | Value used when no override is supplied |
| `local_file` | Provider resource type managing a local file |
| `environment` | Logical resource name |
| `for_each` | One instance per environment key |
| `path.module` | Path of the module containing this expression |
| `each.key` | Current environment name |
| `each.value` | Current environment description |
| `filename`, `content` | Provider arguments controlling the file path and text |

### Initialize and validate

```bash
terraform init
terraform fmt -recursive
terraform validate
```

`init` initializes the backend (state storage mechanism) and installs providers. `fmt -recursive` formats Terraform files in this directory and subdirectories. `validate` checks configuration syntax and internal consistency, not whether a real deployment will succeed.

Verified output:

```text
Installed hashicorp/local v2.9.1 (signed by HashiCorp)
Terraform has been successfully initialized!
Success! The configuration is valid.
```

The dependency lock file `.terraform.lock.hcl` records the selected provider version and checksums (integrity verification values).

### Console practice

`terraform console` is an interactive expression evaluator. It allows testing expressions without applying infrastructure changes.

```bash
terraform console
```

```text
> length(["dev", "test", "prod"])
3
> upper("winter arc")
"WINTER ARC"
> join(", ", ["dev", "test", "prod"])
"dev, test, prod"
> [for name in ["dev", "test", "prod"] : upper(name)]
["DEV", "TEST", "PROD"]
> lookup({dev="small", prod="large"}, "test", "medium")
"medium"
> var.environments
tomap({
  "dev" = "Development environment"
  "prod" = "Production environment"
  "test" = "Testing environment"
})
> length(var.environments)
3
> keys(var.environments)
tolist(["dev", "prod", "test"])
> values(var.environments)
tolist(["Development environment", "Production environment", "Testing environment"])
> var.environments["prod"]
"Production environment"
> join(", ", keys(var.environments))
"dev, prod, test"
> "prod" == "prod" ? "Production" : "Non-Production"
"Production"
> "dev" == "prod" ? "Production" : "Non-Production"
"Non-Production"
> [for name in keys(var.environments) : upper(name)]
["DEV", "PROD", "TEST"]
> try(var.environments["uat"], "Not configured")
"Not configured"
> coalesce(null, "", "default")
"default"
```

Outputs above are condensed for readability; all remaining tested functions are recorded in Section 2. Exit with `exit` (the actual session ended using Ctrl+C).

### Plan, apply and verify

```bash
terraform plan
terraform apply
```

`plan` previews proposed actions; `apply` executes an approved plan. Review the displayed actions before typing `yes`. In this lab no saved plan was used, so apply generated a fresh plan.

```text
Plan: 3 to add, 0 to change, 0 to destroy.
Apply complete! Resources: 3 added, 0 changed, 0 destroyed.
```

```bash
ls -l *.txt
cat dev.txt; echo
cat test.txt; echo
cat prod.txt; echo
terraform state list
terraform state show 'local_file.environment["prod"]'
terraform plan
```

`ls -l` shows file metadata; `cat` displays content; `echo` adds a newline because the generated files do not end with one. Terraform state records the mapping between resource addresses and managed objects. `state list` lists addresses and `state show` inspects one instance. Single quotes protect the brackets and double quotes from shell interpretation.

| File | Verified content | Size |
|---|---|---:|
| dev.txt | DEV: Development environment | 28 bytes |
| test.txt | TEST: Testing environment | 25 bytes |
| prod.txt | PROD: Production environment | 28 bytes |

```text
local_file.environment["dev"]
local_file.environment["prod"]
local_file.environment["test"]
```

Selected production state attributes:

```hcl
content  = "PROD: Production environment"
filename = "./prod.txt"
id       = "870759b6f5148206247a9a2667eee4fea17bdc23"
```

The provider exposes content hashes such as SHA-1 and SHA-256, which are fingerprints of the file content, not encryption. Here the resource ID equals the content SHA-1.

```text
No changes. Your infrastructure matches the configuration.
```

This verifies **idempotency**: re-evaluating an unchanged, converged configuration requires no further resource actions.

## 5. Change experiment: stable resource identity

Only the input map was changed; the resource block remained identical. The selected experiment intentionally demonstrates creation, replacement, removal and preservation in one run.

```hcl
default = {
  dev  = "Development environment - Version 2"
  uat  = "User Acceptance Testing environment"
  prod = "Production environment"
}
```

```bash
terraform fmt -recursive
terraform validate
terraform plan
```

Actual plan excerpts:

```text
# local_file.environment["dev"] must be replaced
-/+ resource "local_file" "environment"
# content change forces replacement

# local_file.environment["test"] will be destroyed
# (because key ["test"] is not in for_each map)

# local_file.environment["uat"] will be created

Plan: 2 to add, 0 to change, 2 to destroy.
```

| Symbol | Meaning |
|---|---|
| `+` | Create |
| `-` | Destroy |
| `~` | Attribute change; resource-level `~` indicates in-place update |
| `-/+` | Destroy then create replacement |
| `+/-` | Create replacement then destroy old instance |

DEV content is an attribute requiring replacement for this provider. A replacement counts as one addition and one destruction. PROD appeared in state refresh output but not in the proposed actions: refreshing means reading the current resource, not modifying it.

```bash
terraform apply
ls -l *.txt
cat dev.txt; echo
cat uat.txt; echo
cat prod.txt; echo
test ! -e test.txt && echo "TEST file successfully removed"
terraform state list
terraform state show 'local_file.environment["prod"]'
terraform plan
```

Actual apply result:

```text
Apply complete! Resources: 2 added, 0 changed, 2 destroyed.
TEST file successfully removed
```

| Environment | Before ID | After ID | Verified action |
|---|---|---|---|
| DEV | `0186a653...` | `f4526628...` | Replaced |
| TEST | `bf5a3e7a...` | Absent | Destroyed |
| UAT | Absent | `21f8a17b...` | Created |
| PROD | `870759b6...` | `870759b6...` | Unchanged |

```mermaid
flowchart LR
    A[DEV v1] -->|Replace| B[DEV v2]
    C[TEST] -->|Destroy| D[Removed]
    E[New UAT key] -->|Create| F[UAT]
    G[PROD] -->|Preserve| H[Same PROD]
```

Final file contents:

```text
DEV: Development environment - Version 2
UAT: User Acceptance Testing environment
PROD: Production environment
```

DEV and UAT were 40 bytes each and had modification time 14:34. PROD remained 28 bytes with its original modification time 14:30 and unchanged full resource ID `870759b6f5148206247a9a2667eee4fea17bdc23`. Apply logs contained no PROD creation or destruction. Together these observations verify preservation during the change experiment.

Final state before cleanup:

```text
local_file.environment["dev"]
local_file.environment["prod"]
local_file.environment["uat"]
```

Final plan before cleanup: `No changes. Your infrastructure matches the configuration.`

**Production lesson:** key-based identity can reduce unnecessary changes to unrelated instances. It is not a substitute for separate production access controls, state isolation or plan review.

## 6. Cleanup and repository security

The actual cleanup used `terraform destroy`, which displayed its own destruction plan before confirmation. A separate `terraform plan -destroy` is an optional preview, not a separately verified command in this run.

```bash
terraform destroy
terraform state list
terraform show
ls -la
```

Verified output:

```text
Plan: 0 to add, 0 to change, 3 to destroy.
Destroy complete! Resources: 3 destroyed.
The state file is empty. No resources are represented.
```

```bash
for file in dev.txt test.txt prod.txt uat.txt; do
  if [ ! -e "$file" ]; then
    echo "$file - Removed"
  else
    echo "$file - Still exists"
  fi
done
```

All four files were confirmed absent. The final configuration remains available for reproduction; a new apply would recreate the three final-map resources.

### Git exclusions

```gitignore
# Terraform provider binaries
.terraform/

# Terraform state and backups
*.tfstate
*.tfstate.*

# Saved execution plans
*.tfplan

# Variable files potentially containing secrets
*.tfvars
*.tfvars.json

# Generated environment files
/dev.txt
/test.txt
/prod.txt
/uat.txt
```

```bash
chmod 600 terraform.tfstate terraform.tfstate.backup
git check-ignore -v terraform.tfstate terraform.tfstate.backup .terraform/ dev.txt test.txt prod.txt uat.txt
git status --short -- .
```

`chmod 600` restricts read/write permissions to the owner. The command completed without visible errors; permissions were not re-listed afterward. `git check-ignore -v` confirmed all listed exclusions. Git ignore rules do not remove already tracked files, so inspect staged content before committing.

The final state file (182 bytes) and backup (4293 bytes) remain locally ignored. The provider lock file should be committed. The generated text files had actual mode `0775` despite configured provider defaults of `0777`; filesystem umask can restrict requested permissions. For real non-executable text files, explicitly consider `file_permission = "0644"`. Permissions were deliberately not changed during this experiment to avoid unrelated replacements.

Recommended repository contents:

```text
Day57/
├── main.tf
├── .gitignore
├── .terraform.lock.hcl
├── README.md
└── screenshots/       # optional, sanitized evidence
```

Do not publish credentials, sensitive state, saved plans or unsanitized terminal logs. Review screenshots for private paths, hostnames and secrets.

## 7. Interview questions and answers

**1. What is a Terraform expression?**  
Syntax that evaluates to a value, such as a literal, reference, function call, conditional or collection transformation.

**2. Name five built-in functions.**  
`length`, `upper`, `join`, `lookup` and `replace`. They count elements, transform case, combine strings, retrieve map values and substitute text respectively.

**3. What is a conditional expression?**  
`condition ? true_value : false_value` selects a value based on a Boolean condition. Both branches must have compatible types.

**4. What is a for expression?**  
It transforms or filters a collection into another collection. It does not itself create resource instances.

**5. What is the difference between count and for_each?**  
`count` uses numeric indices; `for_each` uses map keys or set members. Use key-based addressing for independently named resources.

**6. What is a dynamic block?**  
A construct that generates repeated nested configuration blocks from a collection, such as ingress blocks inside a security group.

**7. Dynamic block vs resource for_each?**  
A dynamic block generates nested blocks within a resource; resource-level `for_each` generates independently addressed resource instances.

**8. What is terraform console used for?**  
Interactive evaluation and testing of Terraform expressions and functions without applying changes.

**9. What happens when a for_each map key is removed?**  
Terraform normally plans destruction of the corresponding managed instance. Unchanged keys keep their addresses, subject to other configuration changes.

**10. Why did changing DEV content result in replacement?**  
The local provider marks this content change as requiring replacement. Terraform therefore destroyed and recreated DEV rather than updating it in place.

**11. What is the difference between try and coalesce?**  
`try` handles dynamic evaluation errors; `coalesce` selects the first argument that is neither null nor an empty string.

**12. What is the difference between lookup and direct map indexing?**  
`lookup(map, key, default)` provides a fallback for an absent key. Direct indexing can raise an error when the key does not exist.

**13. Why did map keys appear in a different order from the list?**  
Lists preserve element order; `keys()` returns map keys in lexicographic order. `values()` follows that key order.

**14. What is idempotency?**  
Once desired and actual resource configurations match, subsequent plans require no changes unless configuration or infrastructure changes.

**15. How did you prove PROD was unaffected?**  
Its address, ID, content and file modification time were unchanged, and apply logs showed no PROD creation or destruction during the map-change experiment.

**16. Why should Terraform state not be committed?**  
State can contain sensitive resource attributes and infrastructure metadata. Restrict access and use an appropriately secured backend for team environments.

## 8. Results and references

| Milestone | Verified result |
|---|---|
| Initialization and validation | Successful |
| Console exercises | 21 expressions evaluated without visible errors |
| Initial apply | 3 added, 0 changed, 0 destroyed |
| Map-change apply | 2 added, 0 changed, 2 destroyed |
| PROD preservation during change | Verified |
| Idempotency | Verified before and after map modification |
| Final cleanup | 3 destroyed; zero managed resources |
| Git exclusions | Verified |
| Cloud resources and charges | None |

The `count` and AWS dynamic-block examples are theoretical reference examples, not executed deployments. Screenshot capture and GitHub publication are not independently verified by the supplied terminal logs.

### Official documentation for further study

- [Terraform expressions](https://developer.hashicorp.com/terraform/language/expressions)
- [Built-in functions](https://developer.hashicorp.com/terraform/language/functions)
- [For expressions](https://developer.hashicorp.com/terraform/language/expressions/for)
- [count](https://developer.hashicorp.com/terraform/language/meta-arguments/count)
- [for_each](https://developer.hashicorp.com/terraform/language/meta-arguments/for_each)
- [Dynamic blocks](https://developer.hashicorp.com/terraform/language/expressions/dynamic-blocks)
- [Terraform console](https://developer.hashicorp.com/terraform/cli/commands/console)
- [Local file resource](https://registry.terraform.io/providers/hashicorp/local/latest/docs/resources/file)

---

**Day 57 takeaway:** Flexible Terraform configurations combine expressions for value calculation, functions for transformation, and stable keys for independent resource management. Always review the plan, verify the resulting state, and clean up safely.
