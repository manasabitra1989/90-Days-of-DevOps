# Day 56/90 — Terraform Lifecycle and Provisioners

> DevOps Winter Arc | Hands-on local lab | AWS cost: ₹0

## 1. Objective

Understand how Terraform creates, updates, replaces and destroys resources; control resource lifecycle using meta-arguments; execute a creation-time local provisioner; and understand why provisioners should be a last resort.

This tutorial records the actual lab results, including an unexpected drift-detection result. Remote execution, failure handling and replacement ordering were studied theoretically, not tested against remote infrastructure.

## 2. Lab environment

| Component | Observed value |
|---|---|
| Operating environment | Debian Linux on WSL2 |
| Terraform | v1.17.3 (linux_amd64) |
| Provider | hashicorp/local v2.9.1 |
| Working directory | `~/90-Days-of-DevOps/Terraform/Day56` |
| Resource address | `local_file.demo` |
| Managed file | `day56.txt` |
| Cloud resources | None |

WSL2 (Windows Subsystem for Linux 2) runs a Linux environment on Windows. A provider is a Terraform plugin that communicates with a target system. The local provider manages local resources rather than cloud infrastructure.

## 3. Resource lifecycle fundamentals

Infrastructure as Code (IaC) means defining infrastructure in version-controlled configuration files. Terraform uses declarative configuration: describe the desired outcome rather than every operational step.

Terraform compares configuration, state and observed infrastructure to calculate actions. State is the record connecting Terraform resource addresses to managed objects and their attributes. Refresh means reading the current object through its provider.

| Plan symbol | Action | Meaning |
|---|---|---|
| `+` | Create | Create a new resource |
| `~` | Update | Modify an existing resource in place |
| `-/+` | Replace | Destroy old, then create new |
| `+/-` | Replace | Create new, then destroy old |
| `-` | Destroy | Remove a resource |

An immutable attribute is an attribute that the provider cannot change in place. Changing it may require replacement. Which attributes require replacement depends on the resource and provider.

```mermaid
flowchart TD
    A[Desired configuration] --> D[Terraform plan]
    B[Terraform state] --> D
    C[Observed resource] --> D
    D --> E[Create / update / replace / destroy]
    E --> F[Updated infrastructure and state]
```

## 4. Lifecycle meta-arguments

A meta-argument controls Terraform behavior rather than describing an ordinary resource property. The `lifecycle` block groups lifecycle rules.

| Rule | Purpose | Limitation |
|---|---|---|
| `create_before_destroy` | Reverse replacement order | Old and new resources must coexist |
| `prevent_destroy` | Reject plans that destroy a protected resource | Not a backup or external deletion protection |
| `ignore_changes` | Ignore selected attribute differences when planning updates | Does not prevent creation of missing resources |

## 5. Prepare the lab

```bash
cd ~/90-Days-of-DevOps/Terraform
mkdir -p Day56
cd Day56
pwd
terraform version
```

- `cd`: change the working directory.
- `mkdir -p`: create the directory, including missing parent directories, without failing if it already exists.
- `pwd`: print the current directory.
- `terraform version`: display the installed Terraform version.

The directory name `Day56` follows the existing repository structure instead of the assignment's suggested standalone folder name.

Create `main.tf`:

```hcl
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "demo" {
  filename = "${path.module}/day56.txt"
  content  = "Terraform lifecycle practice"

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [content]
  }
}
```

### Configuration explained

| Element | Meaning |
|---|---|
| `terraform` | Terraform-level settings |
| `required_providers` | Declares the plugins needed by this configuration |
| `source` | Provider registry address |
| `~> 2.5` | Allows versions from 2.5 up to, but not including, 3.0 |
| `resource` | Declares a managed infrastructure object |
| `local_file` | Resource type supplied by the local provider |
| `demo` | Logical resource name |
| `local_file.demo` | Complete resource address |
| `path.module` | Directory containing the current module |
| `${...}` | String interpolation: insert an expression's value |
| `filename` | Destination file path |
| `content` | Desired file contents |
| `true` | Boolean value enabling a rule |
| `[content]` | List of attribute references to ignore during updates |

HCL (HashiCorp Configuration Language) is the configuration syntax used here. A module is a collection of Terraform configuration files in a directory; this lab uses only the root module.

## 6. Initialize, validate and create

```bash
terraform init
terraform fmt
terraform validate
terraform plan
terraform apply
```

| Command | Why it is needed |
|---|---|
| `init` | Initialize the backend and download providers |
| `fmt` | Normalize configuration formatting |
| `validate` | Check configuration syntax and internal consistency |
| `plan` | Preview intended changes |
| `apply` | Execute the proposed actions after approval |

A backend determines where and how Terraform state is stored. This lab uses the default local backend. `.terraform/` contains working data and installed providers. `.terraform.lock.hcl` records selected provider versions and checksums; retain it in Git for reproducible initialization.

Observed initialization: local provider v2.9.1 installed and configuration validation succeeded.

Observed initial plan:

```text
Plan: 1 to add, 0 to change, 0 to destroy.
```

Review the plan before typing `yes` at the apply prompt.

Observed apply:

```text
local_file.demo: Creating...
local_file.demo: Creation complete after 0s
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
```

## 7. Verify resource and idempotency

```bash
ls -l day56.txt
cat day56.txt
echo
terraform state list
terraform state show local_file.demo
terraform plan
```

`ls -l` displays file metadata and permissions. `cat` prints file contents. `echo` without arguments prints a newline; the original file has no trailing newline. `state list` lists tracked resource addresses. `state show` displays stored attributes for one resource.

Observed file content:

```text
Terraform lifecycle practice
```

Observed state address: `local_file.demo`.

The provider reported the SHA-1-based resource ID `6de394eb6b75f15b2877e098710021fc76d4b902`. A hash is a deterministic fingerprint of data, not encryption. The local file provider uses content-based identity in this experiment; other providers may use different identifiers.

Observed final plan:

```text
No changes. Your infrastructure matches the configuration.
```

Idempotency means repeating an operation against an already-correct desired state should not introduce unnecessary changes. The no-changes plan demonstrates convergence in this lab.

The file was 28 bytes with observed permissions `0775`; the provider requested `0777`, subject to the local environment's permission mask. For ordinary non-executable files, explicitly requesting `0644` is generally preferable. This was not changed in the assignment.

## 8. Experiment A — ignore_changes and manual drift

Drift is a difference between the desired configuration and the real managed infrastructure.

```bash
echo "Manually modified content" > day56.txt
cat day56.txt
cat main.tf
terraform state show local_file.demo
terraform plan
```

The shell operator `>` overwrites the destination file. This operation deliberately changes only the disposable lab file, not Terraform configuration.

| Source | Observed content |
|---|---|
| Configuration | Terraform lifecycle practice |
| Stored state before refresh is persisted | Terraform lifecycle practice |
| Actual file | Manually modified content |

### Actual result

```text
# local_file.demo will be created
Plan: 1 to add, 0 to change, 0 to destroy.
```

This is an important provider-specific observation. Although `ignore_changes = [content]` was enabled, the local provider detected that the file no longer matched its recorded content-based identity and treated the previously managed object as absent. Terraform therefore planned creation rather than an attribute update.

`ignore_changes` applies to selected attributes when planning updates; it does not disable refresh or prevent Terraform from creating an object considered missing. Do not generalize this result to every provider or resource type.

Restore the desired file:

```bash
terraform apply
cat day56.txt
echo
terraform plan
```

After reviewing the one-resource creation plan and approving it, the original content was restored and the subsequent plan reported no changes.

## 9. Experiment B — prevent_destroy

Add the following rule inside the existing lifecycle block:

```hcl
lifecycle {
  create_before_destroy = true
  ignore_changes        = [content]
  prevent_destroy       = true
}
```

```bash
terraform fmt
terraform validate
terraform plan
terraform destroy
```

Observed result:

```text
Plan: 0 to add, 0 to change, 1 to destroy.
Error: Instance cannot be destroyed
```

Terraform rejected the destruction plan because the resource had `lifecycle.prevent_destroy` enabled. The displayed plan did not mean destruction had occurred.

Verify the resource survived:

```bash
ls -l day56.txt
cat day56.txt
echo
terraform state list
terraform plan
```

The file remained present with its original content, the state still tracked `local_file.demo`, and the plan reported no changes.

Production use: protect critical databases or other expensive-to-recreate resources from accidental Terraform destruction. This rule does not prevent deletion outside Terraform, and removing the resource configuration also removes the protection. Use backups, access controls and service-level deletion protection as additional safeguards.

Remove `prevent_destroy` before the provisioner recreation experiment and final cleanup.

## 10. Experiment C — create_before_destroy (theory)

Default replacement ordering:

```text
Old resource --> Destroy --> Create new resource
```

With `create_before_destroy = true`:

```text
Old resource remains --> Create new resource --> Destroy old resource
```

This can reduce downtime when both resources can coexist. It does not guarantee zero downtime: readiness, health checks, traffic switching and dependency behavior still matter.

Potential constraints include unique names, fixed IP addresses, resource quotas, temporary additional cost and shared file paths. In this lab both versions would use `day56.txt`, so creating before destroying could overwrite the file and then remove the newly written path. Replacement ordering was studied, not experimentally forced.

## 11. Provisioners — fundamentals

A provisioner executes external commands or performs other setup actions during a resource lifecycle. Provisioners are not a substitute for declarative infrastructure management.

- `local-exec`: executes a command on the machine running Terraform, such as WSL or a CI/CD runner.
- `remote-exec`: executes commands on a reachable remote machine through a configured connection.

A CI/CD runner is the machine or execution environment that runs automated pipeline jobs. SSH (Secure Shell) and WinRM (Windows Remote Management) are remote-access mechanisms.

## 12. Experiment D — local-exec (practical)

Replace `main.tf` with the final configuration:

```hcl
terraform {
  required_providers {
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

resource "local_file" "demo" {
  filename = "${path.module}/day56.txt"
  content  = "Terraform lifecycle practice"

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [content]
  }

  provisioner "local-exec" {
    command = "echo Terraform created the file"
  }
}
```

`command` specifies the shell command to execute. The default execution timing is resource creation.

```bash
terraform fmt
terraform validate
terraform plan
```

Observed result: no changes. Adding a creation-time provisioner to an existing resource did not trigger execution.

To demonstrate the provisioner, the existing disposable resource was explicitly destroyed and recreated. This avoids overlapping replacements using the same filename. Do not use this approach on production resources without an approved change and impact assessment.

```bash
terraform destroy
terraform apply
```

Review each plan and approve only the expected single-resource action.

Observed execution:

```text
local_file.demo: Creating...
local_file.demo: Provisioning with 'local-exec'...
local_file.demo (local-exec): Executing: ["/bin/sh" "-c" "echo Terraform created the file"]
local_file.demo (local-exec): Terraform created the file
local_file.demo: Creation complete after 0s
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
```

`/bin/sh` is the shell interpreter used here. Its `-c` option executes the supplied command string.

```mermaid
flowchart TD
    A[Terraform apply] --> B[Create local file]
    B --> C[Run local-exec]
    C --> D[Print confirmation message]
    D --> E[Complete resource creation]
```

Verification:

```bash
ls -l day56.txt
cat day56.txt
echo
terraform state list
terraform plan
```

The file was recreated with its original content, the resource was tracked again, and the final plan reported no changes. The provisioner did not run during that plan.

## 13. Remote-exec, timing and failure handling (theory)

The following examples are illustrative only. Do not add them to this local lab.

```hcl
provisioner "remote-exec" {
  inline = ["hostname", "uptime"]
}
```

`inline` is a list of commands. `hostname` displays the machine name; `uptime` reports how long the system has been running. Remote execution requires network reachability, authentication and connection settings. Never hardcode credentials in configuration.

| Feature | local-exec | remote-exec |
|---|---|---|
| Location | Terraform execution machine | Remote target machine |
| Connection block | Not required | Required for connection details |
| Example | Local notification script | Remote setup script |
| Lab status | Practically verified | Theory only |

### Execution timing

```hcl
provisioner "local-exec" {
  when    = create
  command = "echo Resource created"
}
```

`when = create` runs after creation and is the default.

```hcl
provisioner "local-exec" {
  when    = destroy
  command = "echo Removing resource"
}
```

`when = destroy` runs before destruction when applicable. Destroy-time provisioners do not run when `create_before_destroy` is enabled. They also have other restrictions, including requiring the provisioner configuration to remain available and not running for tainted resources.

### Failure handling

```hcl
provisioner "local-exec" {
  command    = "bash setup.sh"
  on_failure = fail
}
```

| Setting | Meaning |
|---|---|
| `on_failure = fail` | Default: fail the operation when the provisioner fails |
| `on_failure = continue` | Ignore the provisioner failure and continue |

A failed creation-time provisioner normally causes Terraform to mark the resource as tainted. Tainted means marked for replacement because the resource may be incompletely configured. Ignoring failures may leave an apparently created server without a working application. No failure-injection test was performed in this lab.

## 14. Safer alternatives to provisioners

| Tool or mechanism | Responsibility |
|---|---|
| Terraform | Provision infrastructure |
| Cloud-init / User Data | Bootstrap a machine at initial boot |
| Ansible | Manage packages, files, users and services |
| Packer | Build reusable machine images |
| CI/CD | Build, test and deploy applications |
| Monitoring and health checks | Verify readiness and operational health |

Bootstrap means initial setup. Configuration management means maintaining software and system settings in a desired state. A machine image is a reusable template containing an operating system and optionally preinstalled software. CI/CD means continuous integration and continuous delivery or deployment.

Example cloud-init configuration (theory only):

```yaml
#cloud-config
package_update: true
packages:
  - nginx
runcmd:
  - systemctl enable --now nginx
```

`package_update` refreshes package metadata; `packages` lists software to install; `runcmd` specifies setup commands. `systemctl enable --now nginx` enables the Nginx service at boot and starts it immediately on a systemd-based machine. Initial setup success must still be verified separately.

Provisioners are a last resort because Terraform cannot reliably model every side effect of external scripts. They can introduce connectivity failures, credential exposure, incomplete setup and non-idempotent operations.

## 15. Final resource cleanup (verified)

```bash
terraform state list
terraform plan -destroy
terraform destroy
```

Observed preview:

```text
Plan: 0 to add, 0 to change, 1 to destroy.
```

After approval:

```text
Destroy complete! Resources: 1 destroyed.
```

```bash
terraform state list
terraform show
test ! -e day56.txt && echo "Resource cleanup successful"
ls -la
```

`terraform show` displays the current state in human-readable form. `test ! -e` checks that a path does not exist. `&&` runs the next command only if the previous command succeeds.

Observed result:

```text
The state file is empty. No resources are represented.
Resource cleanup successful
```

The creation-time provisioner did not execute during destruction. The state file remained locally at 181 bytes and the backup at 1681 bytes. An empty state file is not the same as an absent state file.

## 16. Git hygiene and security

The following `.gitignore` was created and verified:

```gitignore
.terraform/
*.tfstate
*.tfstate.*
*.tfplan
*.tfvars
*.tfvars.json
/day56.txt
```

A `.gitignore` specifies untracked paths Git should ignore. It does not automatically remove files that are already tracked. State files and saved plans can contain sensitive values. A backup can retain old resource attributes even after destruction.

```bash
git check-ignore -v terraform.tfstate terraform.tfstate.backup .terraform/ day56.txt
git status --short --untracked-files=all
```

`git check-ignore -v` identifies the matching ignore rule. `git status --short` displays concise working-tree status. The observed untracked files were `.gitignore`, `.terraform.lock.hcl` and `main.tf` only.

Recommended additional permission hardening (not yet verified):

```bash
chmod 600 terraform.tfstate terraform.tfstate.backup
```

`600` grants read and write permissions only to the owner. The observed state and backup permissions before this recommendation were `0664`.

Retain the configuration, provider lockfile, README and sanitized evidence. Never commit raw terminal login details, passwords, private keys, internal addresses or sensitive state. Review screenshots before publishing.

## 17. Assignment evidence and results

| Objective | Result |
|---|---|
| Initial creation and validation | Verified |
| No-changes plan | Verified |
| Manual drift and ignore_changes behavior | Verified: creation planned |
| prevent_destroy protection | Verified: destruction rejected |
| create_before_destroy ordering | Theory only |
| local-exec output | Verified |
| remote-exec comparison | Theory only |
| when and on_failure | Theory only |
| Safer alternatives | Theory only |
| Final resource cleanup | Verified |
| Git ignore rules | Verified |
| GitHub submission | Pending at time of writing |

Suggested screenshot captions (actual screenshot filenames not supplied):

1. Initialization and validation.
2. Initial plan and apply.
3. State inspection and no-changes plan.
4. Manual file modification.
5. Drift detection despite ignore_changes.
6. prevent_destroy rejection.
7. Protected file and state verification.
8. Successful local-exec execution.
9. Final destruction and empty state.
10. Git ignore verification.

## 18. Interview revision questions

**1. What is a resource lifecycle?** The sequence of creation, updates, replacement and destruction of a managed resource.

**2. What is a lifecycle meta-argument?** A Terraform behavior control that changes how resource operations are planned or executed.

**3. What is an immutable attribute?** An attribute that cannot be changed in place for a particular resource, potentially requiring replacement.

**4. What does create_before_destroy do?** It changes replacement ordering so Terraform creates the replacement before destroying the old object.

**5. Does create_before_destroy guarantee zero downtime?** No. Coexistence, quotas, readiness and traffic routing must also be addressed.

**6. What does prevent_destroy do?** It rejects plans that would destroy the protected resource while the rule remains in its configuration.

**7. Is prevent_destroy a backup?** No. It is a Terraform planning guardrail, not data recovery or universal deletion protection.

**8. What does ignore_changes do?** It ignores specified attribute differences when planning updates, while still considering configuration during creation.

**9. Why did ignore_changes not prevent creation in this lab?** The local provider treated the manually modified file as absent based on its recorded content identity. Terraform planned creation, not an attribute update.

**10. What is a provisioner?** A mechanism for running external setup or lifecycle actions that Terraform cannot express directly as ordinary resource operations.

**11. Where does local-exec run?** On the machine executing Terraform, not necessarily the managed server.

**12. Where does remote-exec run?** On the remote target through a configured connection such as SSH or WinRM.

**13. Does adding a provisioner trigger execution on an existing resource?** No. A creation-time provisioner runs during creation, not simply because its configuration was added.

**14. What is the default value of when?** `create`.

**15. What is the default value of on_failure?** `fail`.

**16. What happens when a creation-time provisioner fails?** By default the apply fails and the resource is normally marked tainted for replacement.

**17. Why are provisioners a last resort?** External scripts introduce side effects Terraform cannot fully track, and can cause connectivity, security and idempotency problems.

**18. What alternatives are preferred?** Cloud-init or User Data, configuration management tools such as Ansible, prebuilt images and deployment pipelines.

## 19. GitHub submission

Save this README as `Terraform/Day56/README.md` in the repository. From the Day56 directory, stage only the intended files:

```bash
git add README.md main.tf .gitignore .terraform.lock.hcl
# Add reviewed screenshots separately if available.
git diff --cached --stat
git diff --cached --check
git commit -m "Day 56: Terraform Lifecycle and Provisioners"
git push origin main
git status
git log -1 --oneline
```

`git add` stages files; `git diff --cached` reviews staged changes; `git commit` records a local revision; `git push` sends it to the remote repository. Confirm the intended branch and review the staged files before committing. These submission commands have not yet been verified as executed.

## 20. Final takeaway

Terraform lifecycle rules control resource operations. Provisioners execute external actions, but their side effects are not fully represented in Terraform state. Use lifecycle safeguards deliberately, verify provider-specific behavior, prefer dedicated configuration tools, and always confirm cleanup.

**Outcome:** All required local practical experiments and cleanup were verified. No AWS resources or remote servers were used.
