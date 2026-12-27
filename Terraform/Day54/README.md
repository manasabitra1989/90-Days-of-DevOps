# Day 54/90 — Terraform State & Backend

**DevOps Winter Arc | Infrastructure as Code | Local hands-on lab**

## 1. Objective

Understand how Terraform tracks infrastructure, inspect and protect state, learn state management commands, compare local and remote backends, demonstrate state locking, and safely clean up the lab.

This exercise uses a local file rather than cloud infrastructure. No AWS resources were provisioned. S3 backend configuration and backend migration were studied conceptually only.

## 2. Lab environment

| Component | Value |
|---|---|
| Operating system | Debian 13 on WSL2 |
| Terraform | 1.17.3 (linux_amd64) |
| Provider | hashicorp/local 2.9.1 |
| Working directory | `~/90-Days-of-DevOps/Terraform/Day54` |
| Backend | Default local backend |
| Managed resource | `local_file.demo` |
| Generated file | `report.txt` |

WSL2 (Windows Subsystem for Linux 2) runs a Linux environment on Windows. A Terraform provider is a plugin that communicates with a resource system; the local provider manages local files. A backend determines where Terraform stores state and how it accesses that state.

## 3. What is Terraform state?

Terraform state is a record of the resources Terraform manages, their identities, and their last recorded attributes. By default, Terraform stores it in `terraform.tfstate` in the working directory.

Think of state as an inventory register: the configuration describes what should exist, the actual infrastructure is what exists, and state records the association between them.

```mermaid
flowchart LR
 A[Configuration: desired resources] --> B[Terraform plan]
 C[State: recorded resource mapping] --> B
 D[Actual infrastructure: refreshed attributes] --> B
 B --> E[Proposed changes]
 E --> F[Apply]
 F --> C
 F --> D
```

Terraform normally refreshes managed resource information during planning, compares it with configuration, and proposes changes. State is not a substitute for the live infrastructure or a complete backup of application data.

### Why state matters

- Maps logical resource addresses to real resource identities.
- Records resource attributes and metadata needed for future operations.
- Supports dependency tracking and change planning.
- Helps Terraform avoid unnecessary recreation of existing resources.

**Idempotency** means repeated execution against an unchanged desired configuration and unchanged infrastructure should not introduce additional changes. A normal plan showing `No changes` demonstrates this behavior in the lab.

## 4. Create the local lab

```bash
mkdir -p ~/90-Days-of-DevOps/Terraform/Day54
cd ~/90-Days-of-DevOps/Terraform/Day54
terraform version
```

`mkdir -p` creates the directory and any missing parent directories. `cd` changes the working directory. `terraform version` reports the installed Terraform version.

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
  filename        = "${path.module}/report.txt"
  content         = "Billing application state management lab."
  file_permission = "0644"
}
```

| Element | Meaning |
|---|---|
| HCL | HashiCorp Configuration Language, used to describe infrastructure declaratively |
| `terraform` | Block containing Terraform-level settings |
| `required_providers` | Declares provider sources and compatible versions |
| `hashicorp/local` | Provider published under the HashiCorp namespace |
| `~> 2.5` | Allows compatible versions from 2.5 up to, but not including, 3.0 |
| `resource` | Declares an object Terraform manages |
| `local_file` | Resource type |
| `demo` | Logical resource name |
| `local_file.demo` | Terraform resource address, not the physical filename |
| `path.module` | Filesystem path of the module containing this expression |
| `${...}` | String interpolation: inserts an expression's value into a string |
| `0644` | Owner can read/write; group and others can read |

## 5. Initialize, validate, plan and apply

```bash
terraform init
terraform fmt
terraform validate
terraform plan -out=day54.tfplan
terraform apply day54.tfplan
ls -la
cat report.txt
```

- `init` initializes the backend, downloads required providers and creates the provider dependency lock file.
- `fmt` normalizes HCL formatting; no output can mean no formatting changes were needed.
- `validate` checks configuration syntax and internal consistency.
- `plan` previews actions; `-out` saves the plan to a file for later application.
- `apply` executes the saved plan. Saved plans can contain sensitive values and must be protected.
- `ls -la` lists files, including hidden files, with permissions and sizes.
- `cat` displays file content.

Verified results:

```text
Success! The configuration is valid.
Plan: 1 to add, 0 to change, 0 to destroy.
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
```

`report.txt` contained `Billing application state management lab.` and was 41 bytes. The initial state was 1654 bytes. The local provider version selected was 2.9.1.

## 6. Inspect state safely

```bash
terraform state list
terraform state show local_file.demo
terraform show
terraform state pull
```

| Command | Purpose |
|---|---|
| `state list` | Lists tracked resource addresses |
| `state show ADDRESS` | Displays recorded attributes of one resource |
| `show` | Displays current state in human-readable form when no plan file is supplied |
| `state pull` | Retrieves state from the configured backend as JSON |

Verified resource address: `local_file.demo`.

Selected attributes from the observed state:

```text
filename        = "./report.txt"
content         = "Billing application state management lab."
file_permission = "0644"
id              = "0e616017be761d4cfcc36e6ad12bcce094eb77bb"
content_sha256  = "da3cb538c9f709c8253f987311c4df06c32d084b978709dedb07f4d3e12d4ae1"
```

A hash is a digital fingerprint calculated from data. SHA-256, SHA-512, SHA-1 and MD5 are hash algorithms. The local file resource ID in this lab matched the SHA-1 content hash; other resource types use different identity schemes. Hashing is not encryption, and Base64 is encoding, not encryption.

### State JSON structure

JSON (JavaScript Object Notation) is a structured text format. The observed state contained these fields:

| Field | Observed value or meaning |
|---|---|
| `version` | 4 — state format version |
| `terraform_version` | 1.17.3 — Terraform version that wrote the state |
| `serial` | Initially 1 — revision counter for state updates |
| `lineage` | Unique identifier associated with the state history |
| `outputs` | Empty object in this lab |
| `resources` | Array of managed resource records |
| `mode` | `managed` — a Terraform-managed resource |
| `type`, `name` | `local_file`, `demo` |
| `provider` | Provider configuration reference |
| `instances` | Individual resource instance records |
| `schema_version` | Provider resource schema version |
| `attributes` | Recorded resource properties |
| `sensitive_attributes` | Paths marked sensitive; not encryption |

Never manually edit the state JSON. Use supported Terraform state commands instead.

## 7. Secure state backup and verification

```bash
chmod 600 terraform.tfstate
mkdir -p state-backups
chmod 700 state-backups
(
  umask 077
  terraform state pull > state-backups/day54.tfstate.backup
)
ls -ld state-backups
ls -lh state-backups/
sha256sum terraform.tfstate state-backups/day54.tfstate.backup
```

`chmod 600` gives only the owner read/write access. `chmod 700` gives only the owner directory access, including traversal. `umask 077` removes group and other permissions from newly created files. Parentheses run commands in a subshell, limiting the scope of the changed umask. `>` redirects output into a file. `sha256sum` calculates a SHA-256 checksum.

The original and pulled backup had different byte-level hashes. To determine whether their structured contents matched, both were parsed as JSON:

```bash
python3 - <<'PY'
import json
with open('terraform.tfstate') as f:
    original = json.load(f)
with open('state-backups/day54.tfstate.backup') as f:
    backup = json.load(f)
print('Original serial:', original['serial'])
print('Backup serial:', backup['serial'])
print('Lineage matches:', original['lineage'] == backup['lineage'])
print('JSON data matches:', original == backup)
PY
```

Verified result: both serials were 1, lineage matched, and full parsed JSON data matched. Different serialization or whitespace can change a file checksum without changing its parsed data.

A later pre-migration backup was also created and validated with `python3 -m json.tool`. That validation established valid JSON syntax, not a second full equivalence check. No migration was performed.

## 8. State move and state removal

### `terraform state mv`

Moves an existing resource binding to a new Terraform address. It does not rename the physical file or directly recreate infrastructure. The configuration must agree with the new address. For planned refactoring, a declarative `moved` block can also be appropriate.

```bash
terraform state mv -dry-run local_file.demo local_file.billing_report
```

`-dry-run` previews the state operation without performing it.

### Actual troubleshooting exercise

During the lab, the following move was executed before the configuration was updated:

```bash
terraform state mv local_file.demo local_file.billing_report
```

The state then contained `local_file.billing_report`, while `main.tf` still declared `local_file.demo`. A subsequent plan proposed one addition and one destruction. A state removal targeting the old address failed because that address no longer existed.

The plan was not applied. Recovery was performed by moving the binding back:

```bash
terraform state mv -dry-run local_file.billing_report local_file.demo
terraform state mv local_file.billing_report local_file.demo
terraform state list
terraform state show local_file.demo
terraform plan
```

Verified result: the original resource address and ID were restored, the physical file remained intact, and the plan returned `No changes`.

### `terraform state rm`

Removes a resource binding from state without destroying the actual resource. If its configuration remains, a subsequent plan can propose creating it again, potentially causing duplicate resources, naming conflicts or extra cost.

```bash
terraform state rm -dry-run local_file.demo
```

The dry run reported the resource that would be removed. A successful destructive state removal was deliberately not performed.

| Operation | State binding changes? | Physical resource changes directly? |
|---|---|---|
| `state list`, `state show`, `state pull` | No | No |
| `state mv` | Yes | No |
| `state rm` | Yes | No |
| `destroy` | Yes | Yes |

## 9. Local and remote backends

A backend is responsible for state storage and access. Some backends also support locking or remote execution. The default local backend stores state on the local filesystem.

| Feature | Local backend | Remote backend (e.g. S3) |
|---|---|---|
| Storage | Local filesystem | Shared remote storage |
| Collaboration | Difficult across independent machines | Shared state for authorized team members |
| Locking | Local OS-level file locking | Depends on backend and configuration |
| Backup | Manual or filesystem backup | Backend features such as versioning, when enabled |
| Access | OS permissions | Service identity and access policies |
| Encryption | Filesystem or disk controls | Service encryption configuration |
| Network dependency | No remote state connection | Requires remote service connectivity |

Examples of remote state options include Amazon S3, Azure Blob Storage, Google Cloud Storage and HCP Terraform. Their locking and execution capabilities differ.

## 10. State locking and collaboration — verified practical

A state lock prevents conflicting Terraform operations from modifying the same state concurrently. A race condition occurs when the result depends on the timing of overlapping operations. Locking helps prevent lost updates and inconsistent state.

Two terminal sessions were opened in the same Day54 directory.

**Terminal 1:**

```bash
terraform apply -replace="local_file.demo"
```

`-replace` explicitly requests resource replacement. The command was left at its approval prompt to hold the state lock. Do not enter `yes` for this locking test.

**Terminal 2:**

```bash
terraform plan
```

Observed result:

```text
Error: Error acquiring the state lock
Error message: resource temporarily unavailable
Path: terraform.tfstate
Operation: OperationTypeApply
```

The lock information included a unique lock ID, state path, operation, user/host, Terraform version and creation time.

**Timeout test (Terminal 2 while Terminal 1 holds the lock):**

```bash
time terraform plan -lock-timeout=15s
```

`time` reports elapsed execution time. `-lock-timeout=15s` tells Terraform to retry acquiring the lock for up to 15 seconds rather than fail immediately.

| Scenario | Observed result |
|---|---|
| No active lock | Plan succeeded in 0.681 seconds |
| Active lock, default timeout | Lock acquisition error |
| Active lock, 15-second timeout | Lock acquisition error after 15.083 seconds |
| Apply cancelled with `no` | Lock released |
| Subsequent normal plan | No changes |

One earlier replacement attempt was approved accidentally and recreated the local file with the same content-derived ID. A later test was cancelled with Ctrl+C at the approval prompt; Terraform exited gracefully. The final successful test used `no` to cancel without applying the replacement. No cloud or production resources were involved.

```mermaid
sequenceDiagram
 participant A as Terminal 1
 participant S as Local state lock
 participant B as Terminal 2
 A->>S: Acquire lock during apply
 B->>S: Attempt plan
 S-->>B: Lock unavailable
 B->>S: Retry for 15 seconds
 S-->>B: Timeout
 A->>S: Cancel apply and release lock
 B->>S: Acquire lock and plan
 S-->>B: No changes
```

### Locking safety

- Do not bypass locking with `-lock=false` as a routine workaround.
- Investigate the owner and operation before attempting recovery.
- `terraform force-unlock LOCK_ID` is for an abandoned lock on a backend that supports it, after verifying no active operation owns it. Local state cannot be force-unlocked by another process in this way.
- `.terraform.lock.hcl` is the **provider dependency lock file**, not the state concurrency lock. Retain it in Git for consistent provider selection and checksum verification.

## 11. S3 backend — theory only

```hcl
terraform {
  backend "s3" {
    bucket       = "EXISTING-BUCKET-NAME"
    key          = "day54/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
```

This is an illustrative configuration, not part of the executed `main.tf`. The bucket must already exist. No AWS bucket or lock object was created.

| Setting | Meaning |
|---|---|
| `bucket` | S3 bucket name |
| `key` | Object key identifying the state within the bucket |
| `region` | AWS region hosting the bucket |
| `encrypt` | Requests server-side encryption for stored state |
| `use_lockfile` | Enables S3-native state locking using a `.tflock` object |

S3 is AWS object storage. IAM (Identity and Access Management) controls which identities can access resources. Use least-privilege IAM permissions, block public access, enable versioning for recovery, and configure encryption. The older DynamoDB-based S3 locking mechanism is deprecated; native S3 locking is the newer approach. Azure Blob uses blob leases, while GCS also supports state locking.

Separate environments using distinct state keys and appropriate access controls. Distinct keys alone do not establish security isolation.

## 12. Backend migration and recovery — theory only

Backend migration transfers state to another storage configuration without intentionally recreating managed resources.

| Command | Purpose |
|---|---|
| `terraform init -migrate-state` | Reinitialize and migrate existing state |
| `terraform init -reconfigure` | Reinitialize backend configuration without migrating existing state |
| `terraform state pull` | Retrieve state for backup or inspection |
| `terraform plan` | Check for unexpected changes after migration |

A safe migration workflow includes coordinating with other operators, taking and validating a backup, configuring the destination, migrating state, checking resource addresses and reviewing a normal plan. Do not apply an unexpected recreation plan.

If state is lost, real infrastructure generally still exists, but Terraform loses its recorded mappings. Restore a trusted compatible backup or use supported import procedures for existing resources. Import associates an existing resource with a Terraform address where the provider supports it. Manually modifying state can break mappings, metadata or dependencies. Never assume that restoring an old backup automatically reconciles subsequent infrastructure changes.

The lab created a pre-migration backup but skipped actual migration because it was not required by the assignment.

## 13. State security and Git protection

State and plan files can contain plaintext secrets even when values are marked sensitive in Terraform output. Sensitive marking primarily controls display; it does not guarantee encryption at rest.

The lab used this `.gitignore`:

```gitignore
.terraform/
*.tfstate
*.tfstate.*
*.tfplan
*.tfvars
*.tfvars.json
state-backups/
/report.txt
```

`.gitignore` tells Git which untracked paths to exclude. It does not remove files already tracked or erase historical commits. `git check-ignore -v` identifies the matching ignore rule.

```bash
git check-ignore -v terraform.tfstate \
  state-backups/day54.tfstate.backup day54.tfplan report.txt .terraform/
```

All listed paths were verified as ignored. State, backup and saved plan permissions were restricted to owner-only access during the lab. Terraform later generated a new backup with broader permissions during destruction, illustrating why new backups must also be protected or removed when no longer needed.

Never embed AWS credentials in backend configuration, commit raw state, or publish unredacted state screenshots. Use encryption, least privilege, controlled backups and appropriate retention policies in production.

## 14. Cleanup — verified

```bash
terraform plan -destroy
terraform destroy
```

`plan -destroy` previews removal of managed resources. `destroy` creates and executes a destruction plan after approval. The lab confirmed only `local_file.demo` was targeted.

```text
Plan: 0 to add, 0 to change, 1 to destroy.
Destroy complete! Resources: 1 destroyed.
```

```bash
terraform state list
terraform show
ls -la
test ! -e report.txt && echo "Resource cleanup successful"
```

`test ! -e` checks that the path does not exist. `&&` executes the next command only if the check succeeds.

Observed results: no tracked resources, empty state, and `Resource cleanup successful`.

Only after verifying destruction and retaining sanitized evidence, the disposable lab state and plans were removed:

```bash
rm -f -- terraform.tfstate terraform.tfstate.* day54.tfplan
rm -f -- state-backups/day54.tfstate.backup
rm -f -- state-backups/pre-migration.tfstate.backup
rmdir state-backups backend-state
ls -la
git status --short
```

`rm -f` removes files without prompting; `--` ends option parsing. `rmdir` removes empty directories only. Never delete active production state as a cleanup technique.

Final verified local directory contents:

```text
Day54/
├── .gitignore
├── .terraform.lock.hcl
├── .terraform/          # Local provider cache; ignored by Git
└── main.tf
```

The final Git status showed `?? ./`, meaning the directory was untracked at that time. Git commit and push were not yet verified.

## 15. Assignment evidence

Screenshots were captured by the learner. Their filenames and contents have not been independently inspected. Add sanitized screenshots to a `screenshots/` directory and link their actual filenames here.

| Evidence | Expected content |
|---|---|
| Initialization and apply | Provider installation and one resource created |
| State list | `local_file.demo` |
| State show | Resource attributes |
| State pull | JSON metadata with sensitive values hidden |
| Backup | Restricted permissions and JSON comparison |
| State move | Address mismatch and successful recovery |
| State removal | Dry-run output |
| Locking | Concurrent lock error and timeout |
| Cleanup | Destroy success, empty state, removed file |

Example Markdown image syntax (replace the filename with your actual screenshot): `![State list](screenshots/state-list.png)`.

## 16. Interview questions and answers

**1. What is Terraform state and why is it required?**  
It records mappings between resource addresses and actual resource identities, along with attributes and metadata used for planning and lifecycle management.

**2. What is a backend?**  
A backend determines where Terraform stores and accesses state. Some backends support locking or remote execution.

**3. What is the difference between local and remote state?**  
Local state resides on a filesystem. Remote state uses shared storage or a managed service, allowing authorized collaboration with backend-specific controls.

**4. What is state locking?**  
A concurrency mechanism that prevents conflicting operations from writing the same state simultaneously. Our lab verified an active lock blocked another plan.

**5. How do you protect state?**  
Restrict access, encrypt storage, use controlled backups and versioning, exclude state and plans from Git, and avoid publishing secrets.

**6. What does `terraform state mv` do?**  
Moves a state binding between addresses without directly changing the physical resource. Configuration must align with the new address.

**7. What does `terraform state rm` do?**  
Removes a binding without deleting the physical resource. Leaving configuration unchanged can cause Terraform to propose creating a replacement or duplicate.

**8. What does `terraform state pull` do?**  
Retrieves state from the configured backend as JSON for inspection or backup. Protect its output because it can contain secrets.

**9. What happens if state is lost?**  
Existing resources may remain, but Terraform loses their mappings. Recover using a trusted backup or supported import procedures before applying changes.

**10. What is the difference between state locking and `.terraform.lock.hcl`?**  
State locking coordinates concurrent operations. The dependency lock file records provider selections and checksums.

**11. How would you migrate local state to S3?**  
Coordinate a maintenance window, back up state, configure an existing secured S3 bucket, run `terraform init -migrate-state`, and verify the resulting state and plan.

**12. What would you do if a state move unexpectedly produces a destroy/create plan?**  
Do not apply. Compare state addresses with configuration, correct the mapping or configuration using a supported refactoring method, and re-plan. This exact mismatch was recovered in the lab.

**13. What is the difference between `state rm` and `destroy`?**  
`state rm` forgets the binding; `destroy` removes the managed resource and updates state.

**14. Why can two state files have different checksums but equal JSON contents?**  
Checksums depend on exact bytes, while JSON parsing can ignore whitespace and object-key ordering differences.

## 17. Quick revision cheat sheet

| Goal | Command |
|---|---|
| Initialize | `terraform init` |
| Preview | `terraform plan` |
| List state addresses | `terraform state list` |
| Inspect one resource | `terraform state show local_file.demo` |
| Inspect state | `terraform show` |
| Export state | `terraform state pull` |
| Preview move | `terraform state mv -dry-run local_file.demo local_file.billing_report` |
| Preview removal | `terraform state rm -dry-run local_file.demo` |
| Wait for lock | `terraform plan -lock-timeout=15s` |
| Migrate state (theory) | `terraform init -migrate-state` |
| Preview cleanup | `terraform plan -destroy` |
| Destroy resources | `terraform destroy` |

## 18. Final outcome

- Local resource lifecycle, state inspection, backup verification, state move recovery, state removal dry-run, locking and cleanup completed.
- Lock timeout verified at 15.083 seconds.
- S3 configuration, backend migration and recovery studied conceptually; no actual S3 deployment or migration.
- No AWS resources created and no AWS infrastructure charges incurred by this lab.
- All managed resources destroyed and disposable state/plan artifacts removed.
- Screenshots captured by learner; documentation prepared; Git submission pending verification.

## References for further study

- [Terraform state](https://developer.hashicorp.com/terraform/language/state)
- [State commands](https://developer.hashicorp.com/terraform/cli/commands/state)
- [State locking](https://developer.hashicorp.com/terraform/language/state/locking)
- [S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3)
- [Terraform init](https://developer.hashicorp.com/terraform/cli/commands/init)

These are official documentation entry points for further reading; they were not independently fetched during README preparation.
