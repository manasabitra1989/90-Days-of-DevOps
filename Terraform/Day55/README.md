# Day 55/90 — Terraform Workspaces & Environments

## Objective
Manage development and testing environments using one Terraform configuration and independent state instances. This local-only lab creates text files, not cloud infrastructure.

## 1. Fundamentals
Terraform is an Infrastructure as Code (IaC) tool: infrastructure is described in configuration files rather than created manually. HCL (HashiCorp Configuration Language) is the language used in `.tf` files. A provider is a plugin that implements resource operations. The `hashicorp/local` provider manages local resources, including files.

A resource is an object managed by Terraform. State records the relationship between resource addresses in configuration and actual managed objects. A backend determines where and how state is stored. This lab uses the default local backend.

A CLI workspace is a named state instance associated with the same root configuration (the Terraform files in the working directory). The `default` workspace exists automatically. Named workspaces do not copy the configuration, automatically select variable files, or establish independent access permissions.

Analogy: a school uses the same syllabus for different classes but maintains separate attendance registers. Configuration is the syllabus; workspace state is the register.

```mermaid
graph TD
 A[Shared Terraform configuration] --> B[dev workspace]
 A --> C[test workspace]
 A --> D[default workspace: unused]
 B --> E[dev state]
 C --> F[test state]
 E --> G[dev.txt]
 F --> H[test.txt]
```

## 2. Lab environment
- Debian on WSL2 (Windows Subsystem for Linux).
- Terraform CLI (command-line interface).
- Local provider v2.9.1, selected using `~> 2.5`.
- Directory: `~/90-Days-of-DevOps/Terraform/Day55`.
- No AWS resources or AWS lab charges.

```bash
cd ~/90-Days-of-DevOps/Terraform
mkdir -p Day55
cd Day55
pwd
```
`mkdir -p` creates a directory if needed; `cd` changes directory; `pwd` prints the current directory. The repository naming convention was used instead of the assignment's suggested folder name.

## 3. Initial configuration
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

resource "local_file" "environment" {
  filename = "${path.module}/${terraform.workspace}.txt"
  content  = "This file belongs to ${terraform.workspace}."
}
```

| Expression | Meaning |
|---|---|
| `terraform` | Settings for Terraform itself |
| `required_providers` | Provider dependencies |
| `source` | Provider registry address |
| `~> 2.5` | Allows versions from 2.5 up to, but not including, 3.0 |
| `resource` | Declares a managed object |
| `local_file` | Resource type |
| `environment` | Logical resource name |
| `local_file.environment` | Resource address used in state and commands |
| `path.module` | Filesystem path of the module containing the expression |
| `terraform.workspace` | Name of the currently selected workspace |
| `${...}` | String interpolation: inserts an expression's value into text |
| `filename` | Path of the managed file |
| `content` | Desired file contents |

Create `outputs.tf`:

```hcl
output "active_workspace" {
  value = terraform.workspace
}

output "file_path" {
  value = local_file.environment.filename
}
```
An output exposes a computed value after apply. The second output references an attribute (a property) of the managed resource.

## 4. Initialize and validate
```bash
terraform init
terraform fmt -recursive
terraform validate
terraform workspace list
terraform workspace show
```
- `init` initializes the backend and installs provider plugins.
- `fmt -recursive` formats configuration in the directory and subdirectories.
- `validate` checks configuration syntax and internal consistency; it does not prove that deployment will succeed.
- `workspace list` lists workspaces; `*` marks the selected one.
- `workspace show` prints the active workspace name.

Observed: provider v2.9.1 installed; validation succeeded; only `default` was selected. `.terraform.lock.hcl` records provider selections and checksums. It is a dependency lock file, not a state lock.

## 5. Create development workspace
```bash
terraform workspace new dev
terraform workspace list
terraform workspace show
terraform plan
terraform apply
```
`new` creates and selects an empty named workspace. `plan` previews proposed actions. `apply` performs the approved actions. Review the plan and type `yes` at the confirmation prompt.

Observed:
```text
* dev
Plan: 1 to add, 0 to change, 0 to destroy.
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
active_workspace = "dev"
file_path = "./dev.txt"
```
```bash
cat dev.txt
terraform output
terraform state list
ls -la terraform.tfstate.d/dev/
```
`cat` displays file content; `ls -la` lists files including hidden entries and metadata. `state list` lists resource addresses tracked by the selected state.

Observed content: `This file belongs to dev.`

## 6. Create testing workspace
```bash
terraform workspace new test
terraform workspace show
terraform plan
terraform apply
terraform workspace list
cat dev.txt
cat test.txt
terraform output
terraform state list
```
Review and approve only the creation of `test.txt`. Observed: one resource created, both files existed, and test output showed `./test.txt`. The same resource address appeared in each workspace.

## 7. Verify state separation
```bash
terraform workspace show
terraform state show local_file.environment
terraform workspace select dev
terraform state list
terraform state show local_file.environment
terraform output
terraform plan
find terraform.tfstate.d -type f
```
`select` changes the active state context without deploying or deleting resources. `state show` displays stored attributes for one resource. `find -type f` lists regular files under the given directory.

| Property | Dev | Test |
|---|---|---|
| Resource address | local_file.environment | local_file.environment |
| File | ./dev.txt | ./test.txt |
| Initial ID (prefix) | 88856ade | 1fb63ec0 |
| Local state | terraform.tfstate.d/dev/terraform.tfstate | terraform.tfstate.d/test/terraform.tfstate |

The IDs differ because this provider derives the file ID from its content. This is not a universal rule for all Terraform providers. The default workspace normally uses `terraform.tfstate` in the root directory; named workspaces use the paths above with the default local backend settings.

Observed dev plan: `No changes. Your infrastructure matches the configuration.`

## 8. Environment-specific variables challenge
Create `variables.tf`:
```hcl
variable "environment_message" {
  description = "Environment-specific message"
  type        = string
}
```
An input variable is a configurable parameter. `description` documents its purpose; `string` requires text. Without a default, a value must be supplied when required by an operation.

Replace the resource block in `main.tf` with:
```hcl
resource "local_file" "environment" {
  filename = "${path.module}/${terraform.workspace}.txt"
  content  = "This file belongs to ${terraform.workspace}.\n${var.environment_message}\n"
}
```
Keep the original provider block. `var.environment_message` reads the input variable; `\n` inserts a newline.

Create `dev.tfvars`:
```hcl
environment_message = "Billing application - Development environment."
```
Create `test.tfvars`:
```hcl
environment_message = "Billing application - Testing environment."
```
A `.tfvars` file supplies variable values. These named files are not automatically selected by workspace name. Explicitly use `-var-file`. Terraform automatically loads certain conventional filenames, such as `terraform.tfvars` and `*.auto.tfvars`.

```bash
terraform fmt -recursive
terraform validate
terraform workspace select dev
terraform workspace show
terraform plan -var-file=dev.tfvars
terraform apply -var-file=dev.tfvars
cat dev.txt
cat test.txt
```
Observed: `1 to add, 0 to change, 1 to destroy`. The local provider required replacement when file content changed. `-/+` means destroy then create. Test remained unchanged during the dev update.

```bash
terraform workspace select test
terraform workspace show
terraform plan -var-file=test.tfvars
terraform apply -var-file=test.tfvars
cat dev.txt
cat test.txt
terraform output
```
Observed final contents:
```text
This file belongs to dev.
Billing application - Development environment.
```
```text
This file belongs to test.
Billing application - Testing environment.
```
New IDs: dev `59698aecbc56c1311e4a7ea69a26019f1fc8a6bf`; test `1c2d7927559c3218d01cb874095c1ed66fc78dbb`.

## 9. Verify idempotency
Idempotency means repeated execution with the same desired configuration and unchanged infrastructure should not require additional changes.
```bash
terraform workspace select test
terraform plan -var-file=test.tfvars
terraform workspace select dev
terraform plan -var-file=dev.tfvars
```
Both plans returned `No changes`. This verifies convergence in both environments at the time of the test.

## 10. Workspaces versus separate directories
| Aspect | CLI workspaces | Separate root configurations |
|---|---|---|
| Configuration | Shared | Independent, can reuse modules |
| State | Separate instances | Separate state when configured correctly |
| Backend settings | Shared configuration | Can be independent |
| Credentials | Not automatically isolated | Can use independent credentials |
| Suitable for | Similar environments, temporary copies | Different architectures or access requirements |

A module is a reusable collection of Terraform configuration files. Separate root configurations can call common modules without duplicating all resource definitions. Separate directories alone do not enforce security; permissions must be configured.

## 11. Production security
Workspaces are not a security boundary. State separation does not automatically prevent access to other environments. Production may require separate cloud accounts, IAM (Identity and Access Management) roles, restricted state backends, encryption, state locking and CI/CD approval gates. CI/CD means continuous integration and continuous delivery/deployment. Encryption protects data from unauthorized reading; state locking prevents conflicting state operations where supported. These production mechanisms were discussed, not deployed.

## 12. Git and state protection
Create `.gitignore`:
```gitignore
.terraform/
terraform.tfstate.d/
*.tfstate
*.tfstate.*
*.tfplan
*.tfvars
*.tfvars.json
!dev.tfvars
!test.tfvars
/dev.txt
/test.txt
```
Git is a version control system. `.gitignore` excludes matching untracked files from normal staging. `!` creates an exception. The two demonstration variable files contain no secrets and are retained for reproducibility. Do not use these exceptions for sensitive values. State and plan files can contain sensitive data. Keep `.terraform.lock.hcl` in version control.

```bash
git check-ignore -v terraform.tfstate.d/dev/terraform.tfstate terraform.tfstate.d/test/terraform.tfstate dev.txt test.txt .terraform/
git status --short --untracked-files=all
find terraform.tfstate.d -type f -name '*.tfstate*' -exec chmod 600 {} +
find terraform.tfstate.d -type f -ls
```
`git check-ignore -v` identifies ignore rules; `git status` displays repository changes. `chmod 600` grants owner read/write access only. `-exec ... {} +` runs a command on matching files. Verified all four state/backup files had `-rw-------` permissions. The generated text files had executable permissions from the provider default; for a hardened configuration explicitly set `file_permission = "0644"` or a more restrictive mode as appropriate. This change was not part of the executed lab.

## 13. Safe cleanup
Always verify the workspace and destroy plan before approval. Do not force-delete a workspace with managed resources.
```bash
terraform workspace select dev
terraform workspace show
terraform plan -destroy -var-file=dev.tfvars
terraform destroy -var-file=dev.tfvars
terraform state list
test ! -e dev.txt && echo "Dev cleanup successful"
ls -l test.txt
```
`plan -destroy` previews deletion; `destroy` removes managed resources from the selected state and updates state. `test ! -e` checks that a path does not exist; `&&` executes the next command only if the check succeeds.

Observed: one dev resource destroyed, empty state list, dev file absent, test file still present.

```bash
terraform workspace select test
terraform workspace show
terraform plan -destroy -var-file=test.tfvars
terraform destroy -var-file=test.tfvars
terraform state list
test ! -e test.txt && echo "Test cleanup successful"
```
Observed: one test resource destroyed, empty state list, test file absent.

```bash
terraform workspace select default
terraform workspace delete dev
terraform workspace delete test
terraform workspace list
terraform workspace show
ls -la
find terraform.tfstate.d -type f
git status --short --untracked-files=all
```
Observed:
```text
Deleted workspace "dev"!
Deleted workspace "test"!
* default
default
```
No workspace state files remained. The empty `terraform.tfstate.d/` directory and ignored provider cache remained. The default workspace cannot be deleted. No force deletion was used.

## 14. Troubleshooting
| Symptom | Cause / action |
|---|---|
| Workspace "test" already exists | Repeated creation; use `terraform workspace select test` |
| `terraform workspace sho` prints usage | Typo; use `terraform workspace show` |
| Required variable prompt | Supply the matching `-var-file` |
| Wrong environment in plan | Stop; verify workspace and variable file before applying |
| Replacement instead of in-place change | Provider marks content change as requiring replacement; review plan |
| Workspace deletion refused | Switch away from it and destroy its managed resources first |
| Plan not saved warning | A later apply generates a fresh plan; review its actual actions |

## 15. Interview revision
1. **What is a Terraform CLI workspace?** A separate state instance for the same root configuration.
2. **What is the default workspace?** The automatically available initial workspace.
3. **How do you create and switch?** `terraform workspace new dev` and `terraform workspace select dev`.
4. **What does terraform.workspace return?** The selected workspace name.
5. **Can two workspaces have the same resource address?** Yes; each state tracks its own instance.
6. **Does switching workspace deploy resources?** No; it selects a state context.
7. **Does dev automatically load dev.tfvars?** No; explicitly pass `-var-file=dev.tfvars`.
8. **Are workspaces security boundaries?** No; access controls and credentials require independent configuration.
9. **When are separate directories preferable?** When environments require different configurations, backends or access controls.
10. **How do you delete a workspace safely?** Destroy resources, verify empty state, switch away, then delete.
11. **Why protect state?** It can contain sensitive resource attributes and is essential for tracking infrastructure.
12. **What does No changes mean?** Terraform detected no required changes for the selected state and supplied configuration at that time.

## 16. Submission checklist
- [x] Initial and final configurations validated.
- [x] Dev and test workspaces created and inspected.
- [x] Independent state and file contents verified.
- [x] Environment-specific variables applied.
- [x] Both no-change plans verified.
- [x] Production security comparison explained.
- [x] Git ignore rules and state permissions verified.
- [x] Both resources destroyed and workspaces deleted.
- [ ] Add captured screenshots to `screenshots/` after checking for sensitive details.
- [ ] Commit and push documentation to GitHub.

## 17. GitHub submission
Save this README as `README.md` in Day55. From that directory:
```bash
git status --short --untracked-files=all
git add .gitignore .terraform.lock.hcl main.tf outputs.tf variables.tf dev.tfvars test.tfvars README.md
# If screenshots are saved and reviewed:
# git add screenshots/
git diff --cached --stat
git commit -m "Day 55: Terraform Workspaces and Environments"
git push origin main
git status
git log -1 --oneline
```
Staging selects files for the next commit; a commit records a version; push uploads commits to the remote repository. Review staged files before committing. GitHub publication is not yet verified.

## Key takeaway
**Configuration defines resources. Workspaces select state. Variable files supply environment values. IAM and backend permissions enforce access boundaries.**

Lab result: two environments successfully created, updated, verified and removed. Zero AWS resources created.
