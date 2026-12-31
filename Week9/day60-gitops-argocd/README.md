# Day 60/90 — GitOps with ArgoCD, Helm & Kustomize

**DevOps Winter Arc | Hands-on local Kubernetes lab | Completed: 31 December 2026**

This lab demonstrates how Git becomes the source of truth for Kubernetes configuration. I rendered environment-specific manifests, deployed a development application through ArgoCD, deliberately introduced configuration drift, verified automatic recovery, and rendered a Helm chart without installing it. All infrastructure was local; no AWS resources were created.

## 1. GitOps fundamentals and architecture

GitOps is an operating model in which the desired state of infrastructure and applications is declared in version-controlled files and continuously reconciled by software.

| Principle | Meaning |
|---|---|
| Declarative | Describe the desired result rather than a sequence of manual actions. |
| Versioned and immutable | Git records revisions, enabling review, auditing and recovery. |
| Pulled automatically | An agent retrieves approved configuration from Git. |
| Continuously reconciled | A controller compares desired and live state and corrects differences according to policy. |

```mermaid
flowchart LR
 A[Developer] --> B[Git application repository]
 B --> C[CI build and test]
 C --> D[Container registry]
 C --> E[GitOps configuration repository]
 E --> F[ArgoCD]
 F --> G[Kubernetes cluster]
 D --> G
 G --> F
```

The diagram represents a production architecture, not an image-building pipeline executed in this lab. CI means continuous integration: automated build and testing. A registry stores container images. CD delivers approved changes. In push-based deployment, a pipeline calls the cluster API directly. In pull-based GitOps, ArgoCD reads Git and reconciles the cluster; CI does not need direct production deployment credentials. ArgoCD still needs appropriately scoped permissions.

**Analogy:** Git is an apartment's approved security rulebook. If the rulebook requires one guard but someone assigns four, the supervisor restores the approved staffing. ArgoCD acts as that supervisor.

An application repository contains source code, tests and build instructions. A GitOps repository contains deployment configuration and approved image references. Separate repositories can improve access control and review boundaries; this lab deliberately uses the existing learning monorepo instead.

## 2. Lab environment and prerequisites

| Component | Observed version |
|---|---|
| WSL Debian | 13.8 (trixie) |
| Git | 2.47.3 |
| Docker CLI | 29.9.2 |
| kubectl client | 1.36.1 |
| Kustomize (embedded) | 5.8.1 |
| kind | 0.33.0 |
| Kubernetes server | 1.34.11 |
| Helm | 4.3.3 |
| ArgoCD | 3.6.7 |

Docker runs containers; kind runs Kubernetes nodes as containers. kubectl is the Kubernetes API command-line client. A context selects a cluster and authentication configuration. Helm packages and renders Kubernetes resources. Kustomize modifies plain YAML without a template language.

```bash
git --version
docker --version
kubectl version --client
kind version
helm version
kind get clusters
kubectl config get-contexts
```

Initially Docker and kubectl were not found. Docker Desktop WSL integration subsequently exposed the executables through symlinks under `/mnt/wsl/docker-desktop/cli-tools/`. No reinstall was necessary. Docker server version was not captured because the check was interrupted. The kubectl client and server were two minor versions apart; use a supported version skew in production.

Existing `day49` and `opspulse` clusters were stopped, not deleted, to free memory. Available memory rose from 1.5 GiB to 2.7 GiB. Both stopped containers reported exit 137 with `OOMKilled=false`; this does not establish an out-of-memory event.

```bash
cd ~/90-Days-of-DevOps
mkdir -p Week9/day60-gitops-argocd/{base,overlays/dev,overlays/prod,argocd}
cd Week9/day60-gitops-argocd
```

## 3. Kustomize base and environment overlays

A base contains shared configuration; an overlay adds environment-specific modifications. This follows DRY (Don't Repeat Yourself).

```text
base/
  deployment.yaml
  service.yaml
  kustomization.yaml
overlays/
  dev/
    kustomization.yaml
    replica-patch.yaml
  prod/
    kustomization.yaml
    replica-patch.yaml
argocd/
  application-dev.yaml
```

### Base Deployment

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-app
spec:
  replicas: 1
  selector:
    matchLabels:
      app: web-app
  template:
    metadata:
      labels:
        app: web-app
    spec:
      containers:
        - name: web
          image: nginx:1.27-alpine
          ports:
            - containerPort: 80
```

`apiVersion` selects the API group/version; `kind` identifies the resource type; `metadata` identifies the object; `spec` declares desired state. A Deployment manages ReplicaSets, which maintain Pods. A Pod is the smallest deployable Kubernetes unit. Labels identify objects; selectors match those labels. `containerPort` documents the listening port, but does not expose it externally.

### Base Service

```yaml
apiVersion: v1
kind: Service
metadata:
  name: web-app
spec:
  selector:
    app: web-app
  ports:
    - port: 80
      targetPort: 80
```

A Service provides a stable network endpoint for matching Pods. The default type is ClusterIP, reachable inside the cluster. `port` is the Service port and `targetPort` is the destination Pod port.

### Base kustomization

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - deployment.yaml
  - service.yaml
```

### Development overlay

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namePrefix: dev-
resources:
  - ../../base
patches:
  - path: replica-patch.yaml
```

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-app
spec:
  replicas: 1
```

The production overlay uses the same structure with `namePrefix: prod-` and `replicas: 3`. The patch targets the original base resource name. A prefix changes names but does not automatically isolate the shared Pod labels.

```bash
kubectl kustomize base
kubectl kustomize overlays/dev
kubectl kustomize overlays/prod
diff -u <(kubectl kustomize overlays/dev) <(kubectl kustomize overlays/prod)
```

Rendering generates YAML without deploying resources. Bash process substitution supplies rendered output to `diff`. The observed differences were Service name, Deployment name and replica count only.

| Render | Resource name | Replicas |
|---|---|---:|
| Base | web-app | 1 |
| Dev | dev-web-app | 1 |
| Prod | prod-web-app | 3 |

The base remained unchanged. Production was rendered only. Use separate namespaces or distinct selectors if deploying both overlays; otherwise Services can select unintended Pods. Three replicas alone do not guarantee high availability.

## 4. ArgoCD installation and troubleshooting

ArgoCD is a Kubernetes GitOps controller. Its Application custom resource describes the source, destination and synchronization policy. A CRD (Custom Resource Definition) extends the Kubernetes API with a new resource type.

```bash
kind create cluster --name day60 --image kindest/node:v1.34.11 --wait 180s
kubectl --context kind-day60 get nodes -o wide
kubectl --context kind-day60 get pods -A
kubectl --context kind-day60 create namespace argocd
kubectl --context kind-day60 apply -n argocd \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
```

The dedicated node became Ready after 17 seconds. The installation used the moving `stable` reference for the lab; pin reviewed release manifests in production. A namespace is a logical resource boundary. The explicit context prevents accidental changes to other clusters.

### Incident: ApplicationSet CRD installation failure

Observed error:

```text
The CustomResourceDefinition "applicationsets.argoproj.io" is invalid:
metadata.annotations: Too long: may not be more than 262144 bytes
```

Client-side apply stores a last-applied configuration annotation. Large CRDs can exceed the annotation size limit. The missing CRD caused ApplicationSet controller cache synchronization failures and two restarts.

```bash
kubectl --context kind-day60 apply --server-side -n argocd \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl --context kind-day60 get crd | grep argoproj.io
kubectl --context kind-day60 logs -n argocd deployment/argocd-applicationset-controller --previous --tail=30
kubectl --context kind-day60 logs -n argocd deployment/argocd-applicationset-controller --tail=30
kubectl --context kind-day60 wait --for=condition=Established \
  crd/applications.argoproj.io crd/applicationsets.argoproj.io \
  crd/appprojects.argoproj.io --timeout=60s
```

Server-side apply tracks field ownership at the API server rather than relying on the large client-side annotation. The missing CRD was created and all three CRDs became Established. Three field ownership conflicts remained: one ApplicationSet controller environment field and two NetworkPolicy ingress fields. I did not force ownership changes. The controller recovered and started ten workers; all seven ArgoCD Pods were Ready. This was functional recovery, not a completely conflict-free installation.

## 5. Automatic synchronization and self-healing

### Application configuration

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: web-app-dev
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/manasabitra1989/90-Days-of-DevOps.git
    targetRevision: main
    path: Week9/day60-gitops-argocd/overlays/dev
  destination:
    server: https://kubernetes.default.svc
    namespace: dev
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

`source` selects the Git repository, revision and directory. The path is relative to the repository root. `destination` selects the in-cluster API and target namespace. `automated` enables automatic synchronization; `prune` removes managed resources removed from desired configuration during sync; `selfHeal` corrects live drift; `CreateNamespace=true` creates the destination namespace if needed. Pruning was configured but not independently tested by removing a manifest from Git.

```bash
cd ~/90-Days-of-DevOps
git add Week9/day60-gitops-argocd/
git diff --cached --check
git commit -m "Day 60: GitOps configuration with Kustomize and ArgoCD"
git push origin main
cd Week9/day60-gitops-argocd
kubectl --context kind-day60 apply -f argocd/application-dev.yaml
kubectl --context kind-day60 get applications -n argocd -w
kubectl --context kind-day60 get all -n dev
```

The eight configuration files were pushed in commit `1e32b40`. ArgoCD synchronized revision `1e32b40b62ff69df1dc668cd1de57a34f6856be0`. Observed progression: OutOfSync/Missing, Synced/Progressing, Synced/Healthy. Synced means desired and live configuration match; Healthy describes resource health, not proof of every business function.

### Dashboard

```bash
kubectl --context kind-day60 port-forward svc/argocd-server -n argocd 8080:443
```

The local dashboard was accessed at `https://localhost:8080`. Initial admin credentials were retrieved locally from the Kubernetes Secret; the password is omitted from public evidence. Base64 is encoding, not encryption. The browser's local TLS warning is not acceptable as a production security practice.

### Drift experiment

```bash
# Terminal 1
kubectl --context kind-day60 get deployment dev-web-app -n dev -w
# Terminal 2
kubectl --context kind-day60 scale deployment dev-web-app -n dev --replicas=4
kubectl --context kind-day60 get deployment dev-web-app -n dev
kubectl --context kind-day60 get applications -n argocd
```

| Observed READY | UP-TO-DATE | AVAILABLE | Meaning |
|---|---:|---:|---|
| 1/1 | 1 | 1 | Initial desired state |
| 1/4 | 1 | 1 | Manual drift introduced |
| 1/4 | 4 | 1 | New replicas being created |
| 1/1 | 4 | 1 | Desired replica count restored |
| 1/1 | 1 | 1 | Reconciliation complete |

No manual sync or manual scale-down was needed. Four replicas were requested, not four fully Ready Pods. ArgoCD restored one replica and the application returned to Synced/Healthy.

## 6. Helm chart creation and templating

Helm is a Kubernetes package manager. A chart is a reusable package of templates and configuration. A release is an installed chart instance; rendering with a release name alone does not install one.

```bash
helm create demo-chart
find demo-chart -type f | sort
cat demo-chart/Chart.yaml
cat demo-chart/values.yaml
cat demo-chart/templates/deployment.yaml
helm lint demo-chart
helm template demo-release ./demo-chart --set replicaCount=2
helm template demo-release ./demo-chart --set replicaCount=2 | grep -A 2 'replicas:'
```

| Chart component | Purpose |
|---|---|
| Chart.yaml | Chart metadata and version |
| values.yaml | Default configurable values |
| templates/ | Go-template Kubernetes manifests |
| _helpers.tpl | Reusable named template fragments |
| .helmignore | Files excluded from chart packaging |
| templates/tests/ | Tests for installed releases |

`.Values.replicaCount` reads a configurable value. `include` reuses a named template, `toYaml` serializes values and `nindent` inserts a newline and indentation. Conditional `if` blocks control rendering. With autoscaling enabled, the sample Deployment omits the replica field so the Horizontal Pod Autoscaler can manage it.

Actual lint output: `1 chart(s) linted, 0 chart(s) failed`. The rendered Deployment contained `replicas: 2`. Chart version was 0.1.0 and the generated default image was nginx:1.16.0, an old version used only for offline rendering. No Helm release was installed and no chart tests were executed.

| Feature | Helm | Kustomize |
|---|---|---|
| Approach | Templates and values | Base YAML and patches |
| Package management | Yes | No |
| Release history | Installed Helm releases | Git history, not built-in release tracking |
| Offline rendering | helm template | kubectl kustomize |
| ArgoCD integration | Supported | Supported |

Helm is like a tailor using a reusable pattern and measurements; Kustomize modifies an existing garment. ArgoCD can render either source type and manage the resulting manifests. In ArgoCD's Helm integration, Helm is primarily a rendering engine, not the release lifecycle manager.

## 7. Deployment strategies and production practices

| Strategy | Mechanism | Trade-off |
|---|---|---|
| Rolling | Gradually replace old Pods | Mixed versions during rollout |
| Blue-green | Switch traffic between complete environments | Extra capacity |
| Canary | Initially route limited traffic to new version | Routing and monitoring complexity |

These strategies were studied, not deployed. Argo Rollouts can support progressive delivery. A production promotion pipeline builds and tests an image, publishes it to a registry, updates an approved immutable image reference through a pull request, and lets ArgoCD reconcile. Promote the same tested image across environments. Use scoped RBAC (role-based access control), protected branches, reviews, trusted TLS, secret management and reviewed versions. Never commit passwords, tokens or plaintext Kubernetes Secrets. Avoid automatic pruning without reviewing its impact. A Git revert can restore a previous desired configuration, but database changes may require separate recovery planning.

## 8. Cleanup, results and interview revision

```bash
# Stop local port forwarding and watches with Ctrl+C first.
kubectl --context kind-day60 delete -f argocd/application-dev.yaml
kubectl --context kind-day60 get applications -n argocd
kubectl --context kind-day60 get all -n dev
kubectl --context kind-day60 delete namespace dev
kind delete cluster --name day60
rm -r ./demo-chart
kind get clusters
kubectl config get-contexts
docker ps -a --filter label=io.x-k8s.kind.cluster
free -h
find . -type f | sort
git status -sb
```

Application deletion left the Deployment, ReplicaSet, Pod and Service running because the Application had no cascading resource deletion finalizer. Deleting the dedicated dev namespace removed those workloads. The Day60 cluster and temporary chart were removed. Day49 and OpsPulse containers remained stopped and preserved. Available memory after cleanup was 2.6 GiB. All eight YAML files remained and the Git working tree was clean before documentation.

| Verification | Result |
|---|---|
| Dev and prod rendering | Passed |
| ArgoCD CRDs | 3 Established |
| ArgoCD sync and dashboard | Passed |
| Self-healing | 1 → 4 requested → 1 |
| Helm lint and render | Passed |
| Cleanup | Passed |
| Cloud resources | None created |

### Interview questions

1. **What are the four GitOps principles?** Declarative state, versioned and immutable configuration, automatic pull and continuous reconciliation.
2. **Push vs pull?** Push pipelines deploy directly; pull controllers retrieve approved state and reconcile it.
3. **What is drift?** A difference between desired and live state, such as manual replica changes.
4. **Prune vs self-heal?** Prune removes managed objects absent from desired state; self-heal corrects live deviations.
5. **Helm vs Kustomize?** Helm renders reusable templates with values; Kustomize patches existing YAML.
6. **Why separate repositories?** Independent permissions, review boundaries and release histories.
7. **How do you promote safely?** Review Git changes and promote the same tested immutable image reference.
8. **Rolling vs blue-green vs canary?** Gradual replacement, complete traffic switch, and limited initial exposure respectively.
9. **Why can a CRD fail client-side apply?** Its last-applied annotation can exceed the Kubernetes annotation limit.
10. **What is a server-side apply conflict?** Another field manager owns a field whose value the new manager wants to change.
11. **Does deleting an Application always delete workloads?** No; cascading deletion depends on finalizers and deletion method.
12. **Does helm template deploy?** No; it renders manifests locally.

**Evidence:** [Day60 configuration](https://github.com/manasabitra1989/90-Days-of-DevOps/tree/main/Week9/day60-gitops-argocd). See `Day60_assignment_log.txt` for sanitized execution evidence. Review screenshots and logs for credentials before publishing.
