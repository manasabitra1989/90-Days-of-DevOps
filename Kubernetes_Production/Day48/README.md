# 🔐 Day 48/90 – Kubernetes Production: RBAC & Security

> Security is not about granting access to everything. It is about granting the right access to the right identity at the right scope.

## 📌 Project Overview

As part of my **90 Days of DevOps – Winter Arc** journey, Day 48 focuses on Kubernetes Role-Based Access Control (RBAC), workload identity, authorization, and the principle of least privilege.

In this hands-on lab, I implemented a namespace-scoped read-only ServiceAccount, configured RBAC policies, verified allowed and denied permissions, investigated real authorization errors, and inspected Kubernetes system workload identities.

The experiments were conducted in a dedicated local Kind cluster to avoid modifying the security configuration of my existing OpsPulse application.

---

## 🎯 Learning Objectives

- Understand Kubernetes authentication, authorization and admission control.
- Understand Role, ClusterRole, RoleBinding and ClusterRoleBinding.
- Create and configure dedicated ServiceAccounts.
- Implement namespace-scoped least-privilege access.
- Understand Kubernetes API groups, resources and verbs.
- Verify permissions using kubectl auth can-i.
- Understand ServiceAccount impersonation.
- Investigate 403 Forbidden errors.
- Understand resources and subresources.
- Inspect built-in ClusterRoles and ClusterRoleBindings.
- Identify the ServiceAccount used by CoreDNS.
- Follow safe Kubernetes security practices.

---

## 🛠️ Lab Environment

| Component | Configuration |
|---|---|
| Operating System | Debian on WSL2 |
| Container Runtime | Docker 29.9.2 |
| Kind | v0.24.0 |
| Kubernetes | v1.34.11 |
| kubectl | v1.34.11 |
| Lab Cluster | day48 |
| Kubernetes Context | kind-day48 |
| Node | day48-control-plane |
| Lab Namespace | day48-lab |
| ServiceAccount | pod-viewer |
| Role | pod-reader |
| RoleBinding | pod-reader-binding |
| Test Pod | rbac-demo |
| Container Image | busybox:1.36 |

No additional AWS or paid cloud resources were required.

---

## 📚 1. Kubernetes Security Fundamentals

Kubernetes evaluates API requests through multiple security stages.

```mermaid
flowchart TD
    A[User or Application] --> B[Kubernetes API Server]
    B --> C{Authentication}
    C -->|Identity accepted| D{Authorization}
    C -->|Authentication failed| E[401 Unauthorized]
    D -->|Permitted| F{Admission checks if applicable}
    D -->|Not permitted| G[403 Forbidden]
    F -->|Accepted| H[Process Request]
    F -->|Rejected| I[Policy Rejection]
```

### Authentication

Authentication identifies the requester.

It answers:

**Who are you?**

Examples include client certificates, bearer tokens, ServiceAccount tokens and external identity providers.

### Authorization

Authorization determines whether the authenticated identity has permission to perform a requested operation.

It answers:

**What are you allowed to do?**

RBAC is one of the authorization mechanisms supported by Kubernetes.

### Admission Control

Admission controllers validate or modify applicable API requests after authentication and authorization.

They help enforce cluster policies before resource changes are persisted.

Ordinary read requests do not pass through admission control.

### Quick Comparison

| Security Layer | Responsibility | Memory Trick |
|---|---|---|
| Authentication | Verify identity | Identity card |
| Authorization | Verify permissions | Access pass |
| Admission Control | Enforce policies | Security checkpoint |

**Identity → Permission → Policy**

---

## 🔑 2. What is Kubernetes RBAC?

RBAC stands for Role-Based Access Control.

It controls access to Kubernetes API resources based on permission rules assigned to identities.

RBAC answers four important questions:

- WHO is making the request?
- WHAT resource is being accessed?
- WHICH action is being performed?
- WHERE is the action being performed?

### RBAC Components

| Component | Purpose | Scope |
|---|---|---|
| ServiceAccount | Provides workload identity | Namespace |
| Role | Defines permission rules | Namespace |
| ClusterRole | Defines cluster-scoped or reusable rules | Cluster |
| RoleBinding | Grants permissions within a namespace | Namespace |
| ClusterRoleBinding | Grants ClusterRole permissions cluster-wide | Cluster |

### RBAC Architecture

```mermaid
flowchart LR
    A[ServiceAccount] --> C[RoleBinding]
    B[Role] --> C
    C --> D[Namespace Permissions]
    E[ClusterRole] --> F[ClusterRoleBinding]
    G[User or ServiceAccount] --> F
    F --> H[Cluster-wide Permissions]
```

A Role defines permissions, while a Binding grants those permissions to an identity.

Creating a Role or ServiceAccount alone does not establish that permission grant.

---

## 👤 3. ServiceAccount

A ServiceAccount provides an identity for applications and workloads that interact with the Kubernetes API.

Examples:

- Monitoring applications
- CoreDNS
- Kubernetes controllers
- CI/CD automation
- Storage provisioners

Every namespace normally has a default ServiceAccount.

If a Pod does not specify a ServiceAccount, Kubernetes normally assigns the namespace's default account.

A dedicated ServiceAccount helps avoid sharing unnecessary privileges between applications.

### ServiceAccount Identity Format

```text
system:serviceaccount:<namespace>:<serviceaccount-name>
```

My lab identity:

```text
system:serviceaccount:day48-lab:pod-viewer
```

---

## 📋 4. Role vs ClusterRole

| Feature | Role | ClusterRole |
|---|---|---|
| Object scope | Namespace | Cluster |
| Requires namespace | Yes | No |
| Defines namespaced permissions | Yes | Yes |
| Defines cluster-scoped permissions | No | Yes |
| Reusable in multiple namespaces | No | Yes |
| Automatically grants permissions | No | No |

### RoleBinding vs ClusterRoleBinding

| Permission Definition | Binding | Effective Scope |
|---|---|---|
| Role | RoleBinding | One namespace |
| ClusterRole | RoleBinding | Applicable permissions in one namespace |
| ClusterRole | ClusterRoleBinding | Cluster-wide |
| Role | ClusterRoleBinding | Invalid combination |

A ClusterRole does not automatically grant cluster-wide permissions. Its effective grant depends on the binding.

---

## ⚙️ 5. API Groups, Resources and Verbs

RBAC rules specify the API group, resource and permitted actions.

Example:

```yaml
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list", "watch"]
```

### API Groups

| API Group | Example Resources |
|---|---|
| Core group ("") | Pods, Services, Secrets, ConfigMaps |
| apps | Deployments, StatefulSets, ReplicaSets |
| batch | Jobs, CronJobs |
| networking.k8s.io | Ingress, NetworkPolicies |
| rbac.authorization.k8s.io | Roles, ClusterRoles and Bindings |
| storage.k8s.io | StorageClasses, CSI resources |

### Common RBAC Verbs

| Verb | Purpose |
|---|---|
| get | Read an individual object |
| list | Read a collection of objects |
| watch | Observe resource changes |
| create | Create a resource |
| update | Update a resource |
| patch | Partially modify a resource |
| delete | Delete a resource |
| deletecollection | Delete a collection of resources |

For this lab, only get, list and watch permissions were granted on Pod objects.

---

## 🏗️ 6. Practical Lab Architecture

```mermaid
flowchart TD
    subgraph LAB["Namespace: day48-lab"]
        SA["ServiceAccount: pod-viewer"]
        RB["RoleBinding: pod-reader-binding"]
        R["Role: pod-reader"]
        P["Resource: pods"]
        SA --> RB
        RB --> R
        R --> P
        P --> A["Allowed: get, list, watch"]
        P --> B["No grant: create, delete"]
    end
    SA -.-> C["Secrets: Not granted"]
    SA -.-> D["Default namespace: Not granted"]
    SA -.-> E["Cluster-scoped Nodes: Not granted"]

    style A fill:#dcfce7,stroke:#16a34a,color:#14532d
    style B fill:#fee2e2,stroke:#dc2626,color:#991b1b
    style C fill:#fee2e2,stroke:#dc2626,color:#991b1b
    style D fill:#fee2e2,stroke:#dc2626,color:#991b1b
    style E fill:#fee2e2,stroke:#dc2626,color:#991b1b
```

The diagram represents the permission grants and test results observed in the isolated lab.

---

## 🚀 7. Create an Isolated Kubernetes Cluster

My existing OpsPulse cluster contained a running application and PostgreSQL persistent storage.

Because the WSL2 environment had limited available memory, I temporarily stopped the existing Kind node and created a separate disposable cluster.

### Verify Tools

```bash
docker --version
kind version
kubectl version --client
free -h
docker stats --no-stream
```

### Create the Lab Cluster

```bash
kind create cluster \
  --name day48 \
  --image kindest/node:v1.34.11 \
  --wait 120s
```

### Verify Cluster

```bash
kubectl config current-context

kubectl --context kind-day48 get nodes

kubectl --context kind-day48 get pods -A
```

Observed:

```text
Current context: kind-day48

NAME                  STATUS   ROLES
day48-control-plane   Ready    control-plane
```

All nine system Pods were Running during the initial verification.

### Verify Administrative Permissions

```bash
kubectl --context kind-day48 auth can-i create roles \
  -n default

kubectl --context kind-day48 auth can-i create rolebindings \
  -n default

kubectl --context kind-day48 auth can-i impersonate serviceaccounts \
  -n default
```

Output:

```text
yes
yes
yes
```

---

## 📝 8. Lab A – Create a Least-Privilege Identity

Manifest file: [day48-rbac.yaml](./day48-rbac.yaml)

### Complete YAML Manifest

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: day48-lab

---

apiVersion: v1
kind: ServiceAccount
metadata:
  name: pod-viewer
  namespace: day48-lab

---

apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-reader
  namespace: day48-lab
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list", "watch"]

---

apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: pod-reader-binding
  namespace: day48-lab
subjects:
  - kind: ServiceAccount
    name: pod-viewer
    namespace: day48-lab
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: pod-reader
```

### Validate Manifest

```bash
kubectl --context kind-day48 apply \
  --dry-run=client -f day48-rbac.yaml
```

### Apply Manifest

```bash
kubectl --context kind-day48 apply -f day48-rbac.yaml
```

Observed output:

```text
namespace/day48-lab created
serviceaccount/pod-viewer created
role.rbac.authorization.k8s.io/pod-reader created
rolebinding.rbac.authorization.k8s.io/pod-reader-binding created
```

### Verify Resources

```bash
kubectl --context kind-day48 get namespace day48-lab

kubectl --context kind-day48 get serviceaccount -n day48-lab

kubectl --context kind-day48 get role,rolebinding -n day48-lab
```

ServiceAccount output:

```text
NAME         SECRETS
default      0
pod-viewer   0
```

### Inspect Role

```bash
kubectl --context kind-day48 describe role pod-reader \
  -n day48-lab
```

Observed:

```text
Resources  Non-Resource URLs  Resource Names  Verbs
---------  -----------------  --------------  -----
pods       []                 []              [get list watch]
```

### Inspect RoleBinding

```bash
kubectl --context kind-day48 describe rolebinding \
  pod-reader-binding -n day48-lab
```

Observed:

```text
Role:
  Kind: Role
  Name: pod-reader

Subjects:
  Kind            Name        Namespace
  ServiceAccount  pod-viewer  day48-lab
```

### Important Observation

The ServiceAccount displayed zero Secrets and no associated legacy token Secrets.

This is normal in modern Kubernetes. Workloads can receive short-lived projected ServiceAccount tokens without automatically generated long-lived token Secrets.

No ServiceAccount token was required for the impersonation-based tests.

---

## 🧪 9. Lab B – Verify RBAC Permissions

Kubernetes provides the kubectl auth can-i command to verify whether an identity is authorized to perform an operation.

The --as flag allows an authorized caller to impersonate another identity.

Define the identity:

```bash
SA="system:serviceaccount:day48-lab:pod-viewer"
```

### Test 1 – List Pods

```bash
kubectl --context kind-day48 auth can-i list pods \
  -n day48-lab --as="$SA"
```

Result: yes

Reason: The Role explicitly grants list permission on Pods.

### Test 2 – Get Pods

```bash
kubectl --context kind-day48 auth can-i get pods \
  -n day48-lab --as="$SA"
```

Result: yes

Reason: The get verb is included in the Role.

### Test 3 – Delete Pods

```bash
kubectl --context kind-day48 auth can-i delete pods \
  -n day48-lab --as="$SA"
```

Result: no

Reason: The delete verb was not granted.

### Test 4 – List Secrets

```bash
kubectl --context kind-day48 auth can-i list secrets \
  -n day48-lab --as="$SA"
```

Result: no

Reason: The Role grants Pod access, not Secret access.

### Test 5 – Cross-Namespace Access

```bash
kubectl --context kind-day48 auth can-i list pods \
  -n default --as="$SA"
```

Result: no

Reason: The RoleBinding grants permissions within day48-lab only.

### Mandatory Test Results

| Test | Expected | Actual | Status |
|---|---|---|---|
| List Pods in day48-lab | yes | yes | ✅ Pass |
| Get Pods in day48-lab | yes | yes | ✅ Pass |
| Delete Pods | no | no | ✅ Pass |
| List Secrets | no | no | ✅ Pass |
| List Pods in default | no | no | ✅ Pass |

**Result: 5/5 mandatory authorization tests passed.**

---

## 🔬 10. Bonus Experiment – Actual API Authorization

Authorization checks alone were followed by actual read-only API requests.

### Create a Test Pod

Created as administrator:

```bash
kubectl --context kind-day48 run rbac-demo \
  --image=busybox:1.36 \
  --restart=Never \
  -n day48-lab \
  --command -- sleep 3600
```

Wait for readiness:

```bash
kubectl --context kind-day48 wait \
  --for=condition=Ready pod/rbac-demo \
  -n day48-lab --timeout=120s
```

### List Pods Using the Restricted Identity

```bash
kubectl --context kind-day48 get pods \
  -n day48-lab --as="$SA"
```

Observed:

```text
NAME        READY   STATUS    RESTARTS
rbac-demo   1/1     Running   0
```

### Read an Individual Pod

```bash
kubectl --context kind-day48 get pod rbac-demo \
  -n day48-lab --as="$SA"
```

Result: Successfully retrieved Pod information.

### Attempt Cross-Namespace Access

```bash
kubectl --context kind-day48 get pods \
  -n default --as="$SA"
```

Observed error excerpt:

```text
Error from server (Forbidden): pods is forbidden
```

The API server rejected the request because the impersonated ServiceAccount lacked the necessary permission in the default namespace.

```mermaid
flowchart TD
    A["ServiceAccount: pod-viewer"] --> B[Request to Kubernetes API]
    B --> C{Authorization}
    C --> D["day48-lab: list pods"]
    C --> E["default: list pods"]
    D --> F[Access Granted]
    E --> G[403 Forbidden]

    style F fill:#dcfce7,stroke:#16a34a,color:#14532d
    style G fill:#fee2e2,stroke:#dc2626,color:#991b1b
```

### Important Distinction

The BusyBox Pod was the target resource being inspected. It was not explicitly configured to run as pod-viewer.

The access tests used administrator-authorized impersonation to evaluate the restricted ServiceAccount identity.

---

## 🛡️ 11. Additional Security and Subresource Testing

### Test Watch Permission

```bash
kubectl --context kind-day48 auth can-i watch pods \
  -n day48-lab --as="$SA"
```

Result: yes

### Test Pod Creation

```bash
kubectl --context kind-day48 auth can-i create pods \
  -n day48-lab --as="$SA"
```

Result: no

### Test Pod Logs

```bash
kubectl --context kind-day48 auth can-i get pods \
  --subresource=log -n day48-lab --as="$SA"
```

Result: no

### Test Pod Exec Permission

```bash
kubectl --context kind-day48 auth can-i create pods \
  --subresource=exec -n day48-lab --as="$SA"
```

Result: no

### Test Cluster-Scoped Node Access

```bash
kubectl --context kind-day48 auth can-i list nodes \
  --as="$SA"
```

Observed:

```text
Warning: resource 'nodes' is not namespace scoped
no
```

Nodes are cluster-scoped resources. A namespace Role cannot grant access to them.

### Complete Authorization Test Matrix

| Operation | Resource | Scope | Actual Result |
|---|---|---|---|
| get | pods | day48-lab | ✅ Allowed |
| list | pods | day48-lab | ✅ Allowed |
| watch | pods | day48-lab | ✅ Allowed |
| create | pods | day48-lab | ❌ Denied |
| delete | pods | day48-lab | ❌ Denied |
| list | secrets | day48-lab | ❌ Denied |
| get | pods/log | day48-lab | ❌ Denied |
| create | pods/exec | day48-lab | ❌ Denied |
| list | pods | default | ❌ Denied |
| list | nodes | Cluster | ❌ Denied |

### Final Test Summary

| Test Category | Result |
|---|---|
| Mandatory authorization tests | 5/5 passed |
| Additional authorization tests | 5/5 passed |
| Actual API access tests | 3/3 passed |
| Total authorization checks | 10/10 passed |
| Allowed authorization checks | 3 |
| Denied authorization checks | 7 |

All tested authorization decisions matched the intended permission model.

---

## 🧩 12. Resources vs Subresources

Kubernetes uses subresources to provide separate authorization boundaries for specific operations.

```mermaid
flowchart TD
    A[Pod Resource] --> B["pods: Read Pod Objects"]
    A --> C["pods/log: Read Logs"]
    A --> D["pods/exec: Execute Commands"]
    A --> E["pods/status: Status Subresource"]

    style B fill:#dcfce7,stroke:#16a34a,color:#14532d
    style C fill:#fee2e2,stroke:#dc2626,color:#991b1b
    style D fill:#fee2e2,stroke:#dc2626,color:#991b1b
```

| kubectl Command | RBAC Resource | Typical Verb |
|---|---|---|
| kubectl get pods | pods | list |
| kubectl get pod nginx | pods | get |
| kubectl logs nginx | pods/log | get |
| kubectl exec nginx -- sh | pods/exec | create |
| kubectl delete pod nginx | pods | delete |

Some exec clients may use GET-based connections, so both get and create permissions should be considered when reviewing exec access.

**Key lesson:** Permission to read Pod objects does not automatically grant permission to read logs or execute commands inside containers.

---

## 🔍 13. Lab C – Inspect Kubernetes Cluster Security

### Inspect Namespaced RBAC Resources

```bash
kubectl --context kind-day48 get roles,rolebindings -A
```

### Inspect Cluster-Level RBAC Resources

```bash
kubectl --context kind-day48 get clusterroles,clusterrolebindings
```

### Inspect ServiceAccounts

```bash
kubectl --context kind-day48 get serviceaccounts -A
```

These commands revealed Kubernetes system RBAC resources associated with controllers, networking, DNS and storage provisioning.

No system RBAC permissions were modified.

---

## 🏢 14. Built-in Kubernetes ClusterRoles

```bash
kubectl --context kind-day48 get clusterrole \
  cluster-admin admin edit view
```

| ClusterRole | Purpose |
|---|---|
| cluster-admin | Full administrative access when granted cluster-wide |
| admin | Broad administrative permissions within the granted scope |
| edit | Read and write access to many application resources |
| view | Read access to many non-sensitive resources |

### Inspect Built-in View Role

```bash
kubectl --context kind-day48 describe clusterrole view
```

The observed view ClusterRole included read permissions for:

- Pods
- Pod logs
- Services
- Deployments
- ConfigMaps
- PVCs
- EndpointSlices
- Several other Kubernetes resources

### Custom Role vs Built-in View

| Permission | Custom pod-reader | Built-in view Rules |
|---|---|---|
| Read Pods | ✅ | ✅ |
| Read Pod logs | ❌ | ✅ |
| Read Services | ❌ | ✅ |
| Read Deployments | ❌ | ✅ |
| Read ConfigMaps | ❌ | ✅ |
| Read PVCs | ❌ | ✅ |
| Read Secrets | ❌ | ❌ |
| Delete Pods | ❌ | ❌ |

The comparison represents the observed Role rules, not additional grants from other bindings.

**Read-only access does not necessarily mean least-privilege access.**

A custom Role is preferable when an application requires only a narrow set of permissions.

---

## 🌐 15. Real-World Workload Identity – CoreDNS

CoreDNS is a Kubernetes DNS workload that requires API access to discover relevant cluster resources.

### Identify Deployment ServiceAccount

```bash
kubectl --context kind-day48 get deployment coredns \
  -n kube-system \
  -o jsonpath='{.spec.template.spec.serviceAccountName}{"\n"}'
```

Output:

```text
coredns
```

### Identify Running Pod ServiceAccount

```bash
POD_NAME=$(kubectl --context kind-day48 get pods \
  -n kube-system -l k8s-app=kube-dns \
  -o jsonpath='{.items[0].metadata.name}')

echo "$POD_NAME"

kubectl --context kind-day48 get pod "$POD_NAME" \
  -n kube-system \
  -o jsonpath='{.spec.serviceAccountName}{"\n"}'
```

Observed:

```text
coredns-66bc5c9577-rv6pq
coredns
```

### Workload Identity Summary

| Property | Observed Value |
|---|---|
| Workload | CoreDNS |
| Namespace | kube-system |
| ServiceAccount | coredns |
| Deployment identity | coredns |
| Pod identity | coredns |

The cluster also contained a ClusterRole and ClusterRoleBinding named system:coredns.

The ServiceAccount inspection demonstrated how Kubernetes system workloads use dedicated identities. No tokens or credential values were displayed.

---

## ⚠️ 16. Troubleshooting and Lessons Learned

### Issue 1 – Cross-Namespace Forbidden Error

**Symptom:** The pod-viewer identity could not list Pods in the default namespace.

**Root Cause:** The custom RoleBinding grants permissions within day48-lab.

**Result:** Expected security behavior. No corrective permission grant was needed.

### Issue 2 – Nodes Are Not Namespace Scoped

**Symptom:**

```text
Warning: resource 'nodes' is not namespace scoped
```

**Root Cause:** Nodes are cluster-scoped objects.

**Result:** The namespace-scoped Role did not grant Node access.

### Issue 3 – ServiceAccount Shows Zero Secrets

**Symptom:**

```text
SECRETS: 0
```

**Explanation:** Modern Kubernetes does not automatically create a long-lived token Secret for every ServiceAccount.

**Result:** Normal behavior; the impersonation-based tests succeeded.

### Issue 4 – Temporary Forbidden Error During OpsPulse Restart

After restarting the existing OpsPulse Kind container, an initial node-readiness command returned a Forbidden error for kubernetes-admin.

A subsequent kubectl get nodes command succeeded and showed the node as Ready.

The initial authorization error was transient in the observed sequence. Its exact cause was not established, so it should not be treated as proof of an RBAC misconfiguration.

### General Troubleshooting Workflow

```mermaid
flowchart TD
    A[Authorization Error] --> B[Verify Identity]
    B --> C[Verify Namespace]
    C --> D[Check API Group and Resource]
    D --> E[Check Required Verb]
    E --> F[Inspect Role]
    F --> G[Inspect RoleBinding]
    G --> H[Inspect Additional Grants]
    H --> I[Retest with kubectl auth can-i]
```

| Problem | Investigation |
|---|---|
| 401 Unauthorized | Check authentication configuration |
| 403 Forbidden | Inspect identity, resource, verb and scope |
| Unexpected can-i no | Verify roleRef and binding subjects |
| Unexpected can-i yes | Review other applicable bindings |
| Pod logs denied | Check pods/log permission |
| Pod exec denied | Check pods/exec permission |
| Incorrect workload identity | Check spec.serviceAccountName |

---

## 🔒 17. Principle of Least Privilege

Least privilege means granting only the permissions necessary for a workload to perform its responsibilities.

### Three Primary Recommendations

1. Use dedicated ServiceAccounts instead of sharing powerful identities between workloads.
2. Prefer namespace-scoped Roles and RoleBindings whenever cluster-wide access is unnecessary.
3. Grant only the required API groups, resources and verbs.

### Additional Production Security Practices

- Avoid wildcard permissions.
- Avoid granting cluster-admin to application workloads.
- Review and remove unused RBAC bindings.
- Test both allowed and denied operations.
- Use short-lived workload credentials.
- Disable unnecessary ServiceAccount token mounting.
- Never commit tokens, Secrets or kubeconfig credentials to GitHub.
- Combine RBAC with network, container and admission security controls.

### Important RBAC Behavior

Kubernetes RBAC permissions are additive.

```text
Role A grants: get, list

Role B grants: delete

Combined permissions when both are bound:
get, list, delete
```

RBAC does not support explicit deny rules that override another Role's grants.

Therefore, a restrictive Role cannot cancel additional permissions granted through another binding.

---

## 🧹 18. Cleanup and Existing Cluster Restoration

### Delete the Lab Namespace

```bash
kubectl --context kind-day48 delete namespace day48-lab
```

Observed:

```text
namespace "day48-lab" deleted
```

### Restore Existing OpsPulse Container

```bash
docker start opspulse-control-plane

kubectl config use-context kind-opspulse
```

The OpsPulse container was restarted, and a subsequent node inspection confirmed:

```text
NAME                     STATUS
opspulse-control-plane   Ready
```

### Final Restoration Verification Commands

```bash
kubectl --context kind-opspulse get pods -n opspulse

kubectl --context kind-opspulse get pvc -n opspulse

kubectl --context kind-opspulse get pv

kubectl --context kind-opspulse exec \
  -n opspulse postgres-0 -- pg_isready
```

### Remove the Disposable Cluster

Once all evidence is collected and the disposable cluster is no longer needed:

```bash
kind delete cluster --name day48
```

Verify:

```bash
kind get clusters
docker ps
kubectl config current-context
```

Only the disposable Day 48 cluster should be deleted. The existing OpsPulse cluster and PostgreSQL storage must remain intact.

---

## 📸 19. Practical Evidence

Recommended screenshot files:

| Screenshot | Description |
|---|---|
| 01-rbac-resources.png | ServiceAccount, Role and RoleBinding |
| 02-allowed-permissions.png | Successful read authorization |
| 03-denied-permissions.png | Restricted operations and Forbidden error |
| 04-clusterrole-inspection.png | Built-in ClusterRoles and bindings |
| 05-workload-serviceaccount.png | CoreDNS ServiceAccount verification |

Screenshots can be added to the screenshots directory after checking that no credentials or sensitive information are visible.

---

## 🎤 20. Interview Questions and Answers

### Q1. What is Kubernetes RBAC?

RBAC is an authorization mechanism that controls access to Kubernetes API resources through permission rules assigned to identities.

### Q2. What is the difference between Role and ClusterRole?

A Role defines namespaced permissions. A ClusterRole can define cluster-scoped or reusable namespaced permissions.

### Q3. What is the difference between RoleBinding and ClusterRoleBinding?

A RoleBinding grants permissions within a namespace. A ClusterRoleBinding grants ClusterRole permissions at cluster scope.

### Q4. What is a ServiceAccount?

A ServiceAccount is a Kubernetes identity used by workloads to interact with the Kubernetes API.

### Q5. What is least privilege?

Granting only the minimum permissions required to perform a specific responsibility.

### Q6. What are common RBAC verbs?

get, list, watch, create, update, patch, delete and deletecollection.

### Q7. Does Kubernetes RBAC support explicit deny rules?

No. RBAC permissions are additive.

### Q8. Can a RoleBinding reference a ClusterRole?

Yes. It grants the applicable namespaced permissions within the RoleBinding's namespace.

### Q9. What is the difference between 401 and 403?

401 generally indicates an authentication failure. 403 indicates that a request is forbidden, commonly because authorization or an applicable policy does not permit it.

### Q10. What does kubectl auth can-i do?

It checks whether an identity is authorized to perform a specified operation without performing that operation.

### Q11. What does the --as flag do?

It allows an authorized caller to impersonate another Kubernetes identity.

### Q12. Does permission to read Pods allow reading Pod logs?

No. Pod logs are a separate RBAC subresource called pods/log.

### Q13. Why does a ServiceAccount show zero Secrets?

Modern Kubernetes normally uses projected, time-limited tokens rather than automatically generating long-lived token Secrets.

### Q14. Does read-only access always mean least privilege?

No. Read-only access can still expose resources that an application does not need.

### Q15. Does RBAC replace NetworkPolicy?

No. RBAC controls Kubernetes API authorization. NetworkPolicy controls applicable network traffic between workloads and other endpoints.

---

## 🧠 21. Quick Revision Cheat Sheet

| Concept | Memory Trick |
|---|---|
| Authentication | WHO are you? |
| Authorization | WHAT can you do? |
| Admission Control | Are you following policy? |
| ServiceAccount | Workload identity |
| Role | Namespace permission rules |
| ClusterRole | Cluster-scoped or reusable rules |
| RoleBinding | Grant permissions in one namespace |
| ClusterRoleBinding | Grant permissions cluster-wide |
| API Group | Resource family |
| Resource | Object |
| Verb | Action |
| Subresource | Specific resource operation |
| Least Privilege | Minimum necessary access |
| Impersonation | Evaluate as another identity |
| Forbidden | Request not permitted |
| Additive RBAC | Permissions accumulate |

### Master Formula

```text
Identity + Permission Rules + Binding + Scope = RBAC Access
```

---



## 📂 22. Repository Structure

```text
Day48/
├── README.md
├── ServiceAccount.yaml
├── day48-rbac.yaml
├── notes/
└── screenshots/
```

| File / Directory | Description |
|---|---|
| README.md | Complete Day 48 documentation, architecture, practical implementation, troubleshooting and interview questions. |
| ServiceAccount.yaml | Standalone ServiceAccount manifest created during RBAC practice. |
| day48-rbac.yaml | Complete Kubernetes manifest containing Namespace, ServiceAccount, Role and RoleBinding. |
| notes/ | Directory reserved for additional learning notes. |
| screenshots/ | Directory reserved for practical implementation evidence. |


















---

## 📚 23. References

- [Kubernetes RBAC Documentation](https://kubernetes.io/docs/reference/access-authn-authz/rbac/)
- [Kubernetes Authentication](https://kubernetes.io/docs/reference/access-authn-authz/authentication/)
- [Kubernetes Authorization](https://kubernetes.io/docs/reference/access-authn-authz/authorization/)
- [Kubernetes ServiceAccounts](https://kubernetes.io/docs/concepts/security/service-accounts/)
- [Kubernetes Admission Controllers](https://kubernetes.io/docs/reference/access-authn-authz/admission-controllers/)
- [Kubernetes RBAC Good Practices](https://kubernetes.io/docs/concepts/security/rbac-good-practices/)
- [Kind Documentation](https://kind.sigs.k8s.io/)

---

## 🏆 24. Achievement Summary

- ✅ Created an isolated Kubernetes security lab.
- ✅ Implemented a dedicated ServiceAccount.
- ✅ Configured namespace-scoped RBAC permissions.
- ✅ Successfully completed all five mandatory permission tests.
- ✅ Successfully completed five additional authorization checks.
- ✅ Verified three actual API access operations.
- ✅ Investigated a real Forbidden authorization error.
- ✅ Verified resource and subresource permission boundaries.
- ✅ Inspected built-in Kubernetes security roles.
- ✅ Identified the CoreDNS workload identity.
- ✅ Applied the principle of least privilege.
- ✅ Deleted the lab namespace.

## 📈 DevOps Journey Progress

**Day 48/90 — 53.3% of the journey covered.**

## 🎯 Conclusion

Day 48 provided practical experience in Kubernetes API security, workload identity management, RBAC permission configuration and authorization troubleshooting.

The hands-on experiments demonstrated that an application can receive exactly the permissions needed to read Pod resources while being prevented from performing unnecessary or unauthorized operations.

The most important production lesson is that security must be verified through both successful authorized operations and correctly rejected unauthorized operations.

**Grant less. Verify more. Secure by design.**

---

**Learn → Implement → Test → Troubleshoot → Verify → Document → Repeat.**

#90DaysOfDevOps #Kubernetes #RBAC #DevOps #CloudNative #KubernetesSecurity #LeastPrivilege #SRE
