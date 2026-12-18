# Day 50/90 — Kubernetes Production: Break & Fix Lab

**DevOps Winter Arc | 18 December 2026**

A hands-on, evidence-driven Kubernetes incident-response lab: deliberately introduce failures, isolate their root causes, correct workload configuration where appropriate, verify recovery, and clean up safely.

> **Outcome:** Four mandatory incidents investigated, three application incidents resolved, one storage investigation completed. HTTP 200 OK verified after service recovery. No new PersistentVolumes provisioned, no cloud resources created, and the existing OpsPulse workload and PostgreSQL storage binding were preserved.

## Table of contents

- [Environment and safety](#environment-and-safety)
- [Lab architecture](#lab-architecture)
- [Incident 1 — ImagePullBackOff](#incident-1--imagepullbackoff)
- [Incident 2 — CrashLoopBackOff](#incident-2--crashloopbackoff)
- [Incident 3 — Service selector mismatch](#incident-3--service-selector-mismatch)
- [Incident 4 — PVC Pending](#incident-4--pvc-pending)
- [Final verification and cleanup](#final-verification-and-cleanup)
- [RCA summary](#rca-summary)
- [Troubleshooting runbook](#troubleshooting-runbook)
- [Interview preparation](#interview-preparation)
- [Repository structure](#repository-structure)

## Environment and safety

| Component | Value |
|---|---|
| OS | Debian 13 on Windows WSL2 |
| Docker | 29.9.2 |
| Kubernetes server | v1.34.11 |
| kubectl client used | v1.35 series (`kubectl-1.35`) |
| Lab cluster | `kind-day49` |
| Lab namespace | `day50-lab` |
| Node | `day49-control-plane` |
| Default StorageClass | `standard` |
| Provisioner | `rancher.io/local-path` |
| Existing project cluster | `kind-opspulse` (protected) |

The existing Day 49 Kind cluster was reused to limit resource usage. Explicit contexts and namespaces were used throughout, because the default context was the OpsPulse cluster.

```bash
cd ~/90-Days-of-DevOps/Kubernetes_Production/Day50
mkdir -p notes screenshots
kind get clusters
kubectl-1.35 --context kind-day49 get nodes
kubectl-1.35 --context kind-day49 get pods -A
kubectl-1.35 --context kind-day49 create namespace day50-lab
```

The namespace was recreated for a clean second attempt. The first ImagePullBackOff diagnostic file was retained as valid evidence from the first attempt; the final recovery file refers to the second attempt.

For readability, use the following shell function for lab-only commands:

```bash
k() { kubectl-1.35 --context kind-day49 -n day50-lab "$@"; }
```

Cluster-scoped and OpsPulse checks explicitly specify their respective contexts. These are reproducible lab commands, not a script to execute blindly against production.

## Lab architecture

```mermaid
flowchart TB
    subgraph Lab["Kind: kind-day49 / day50-lab"]
      C["BusyBox client<br/>crash-demo"]
      S["ClusterIP web-service<br/>10.96.155.247:80"]
      N["NGINX bad-image<br/>10.244.0.12:80"]
      E["EndpointSlice<br/>backend address + port"]
      P["pending-pvc<br/>100Mi / RWO"]
      X["day50-missing-storage<br/>NotFound"]
      C -->|"HTTP via Service"| S
      C -->|"Direct Pod IP test"| N
      S -->|"Service forwarding"| N
      S -. "backend discovery" .-> E
      E -. "records backend" .-> N
      P --> X
    end
    subgraph Protected["Separate cluster: kind-opspulse"]
      A["OpsPulse app"]
      DB["PostgreSQL"]
      V["Existing Bound 1Gi PVC/PV"]
      A --> DB
      DB --> V
    end
```

The EndpointSlice records backend information; it is not a packet-forwarding hop. The PVC was intentionally unbound and was not attached to either application.

## Incident 1 — ImagePullBackOff

**Symptom:** Deployment 0/1 Ready; container alternated between `ErrImagePull` and `ImagePullBackOff`.

### Reproduce and collect evidence

```bash
k create deployment bad-image --image=nginx:tag-does-not-exist
k get deployments,rs,pods
k get pods -w # Ctrl+C after observing the error
POD=$(k get pods -l app=bad-image -o jsonpath='{.items[0].metadata.name}')
k describe pod "$POD"
k get events --sort-by=.metadata.creationTimestamp
k describe pod "$POD" > notes/01-imagepullbackoff-before.txt
```

Observed:

- Pod scheduled to the node, but phase Pending and container Waiting.
- `PodScheduled=True`, `Ready=False`, restart count 0.
- No container ID or image ID.
- Kubelet event: registry returned `NotFound` for `nginx:tag-does-not-exist`.

**Root cause:** The specified image tag does not exist. This was not an application crash: the container had never started.

### Fix and verify

```bash
k set image deployment/bad-image nginx=nginx:1.27
k rollout status deployment/bad-image --timeout=120s
k get deployments,rs,pods -o wide
k get deployment bad-image -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
k exec deployment/bad-image -- nginx -t
k logs deployment/bad-image --tail=20
k get deployments,rs,pods -o wide > notes/01-imagepullbackoff-after.txt
```

| Check | Before | After |
|---|---|---|
| Image | nginx:tag-does-not-exist | nginx:1.27 (runtime reported 1.27.5) |
| Deployment | 0/1 | 1/1 |
| ReplicaSet | 54d7b7f997 | 9bccf8989 |
| Pod (second attempt) | bad-image-54d7b7f997-sbh4h | bad-image-9bccf8989-2ng76 |
| Pod IP (second attempt) | 10.244.0.11 | 10.244.0.12 |
| Status | ImagePullBackOff | Running |
| Restarts | 0 | 0 |

Rollout succeeded; NGINX configuration syntax and startup logs were successful. HTTP connectivity was independently verified in Incident 3.

**Prevention:** Validate image references in CI, use approved immutable image digests where appropriate, verify registry access, and monitor rollout failures. The NGINX tag is used for reproducing this lab, not a recommendation for a current production release.

Evidence: [before](notes/01-imagepullbackoff-before.txt) · [after](notes/01-imagepullbackoff-after.txt)

## Incident 2 — CrashLoopBackOff

**Symptom:** The image was pulled successfully, but the container repeatedly exited and was restarted.

### Reproduce and diagnose

```bash
k create deployment crash-demo --image=busybox:1.36 -- /bin/sh -c 'echo "Simulated startup failure"; exit 1'
k get deployments,rs,pods
k get pods -w # Ctrl+C after observing CrashLoopBackOff
CRASH_POD=$(k get pods -l app=crash-demo -o jsonpath='{.items[0].metadata.name}')
k describe pod "$CRASH_POD"
k logs "$CRASH_POD"
k logs "$CRASH_POD" --previous
k get pod "$CRASH_POD" -o jsonpath='{.status.containerStatuses[0].lastState.terminated.exitCode}'; echo
k describe pod "$CRASH_POD" > notes/02-crashloopbackoff-before.txt
k logs "$CRASH_POD" --previous > notes/02-crashloopbackoff-previous-logs.txt
```

Actual evidence: Pod phase Running; container state Waiting; reason CrashLoopBackOff; last state Terminated; reason Error; exit code 1; restart count 3 at diagnosis. Both current and previous logs contained `Simulated startup failure`.

**Root cause:** The configured startup command intentionally exited with a nonzero code. The kubelet restarted the failed container inside the same Pod, with backoff between attempts.

### Fix and verify

```bash
k get deployment crash-demo -o jsonpath='{.spec.template.spec.containers[0].command}'; echo
k patch deployment crash-demo --type=strategic -p '{"spec":{"template":{"spec":{"containers":[{"name":"busybox","command":["/bin/sh","-c","echo Application_started_successfully; sleep 36000"]}]}}}}'
k rollout status deployment/crash-demo --timeout=120s
k get deployments,rs,pods -o wide
k logs deployment/crash-demo
k exec deployment/crash-demo -- ps
k get pods -o wide
k get deployments,rs,pods -o wide > notes/02-crashloopbackoff-after.txt
k logs deployment/crash-demo > notes/02-crashloopbackoff-recovery-logs.txt
```

| Check | Before | After |
|---|---|---|
| Image | busybox:1.36 | busybox:1.36 |
| ReplicaSet | 7cc56dc6d | 66b79ccf94 |
| Pod IP | 10.244.0.13 | 10.244.0.14 |
| Ready | 0/1 | 1/1 |
| Restarts | 3 at diagnosis | 0 in replacement Pod |
| Log | Simulated startup failure | Application_started_successfully |

The corrected sleep command simulates a long-running process, rather than repairing a real application. The same BusyBox deployment served as the HTTP test client in Incident 3.

**Prevention:** Test startup commands, configuration, dependencies and probes before deployment. Inspect resource limits and previous logs when investigating real crashes.

Evidence: [before](notes/02-crashloopbackoff-before.txt) · [previous logs](notes/02-crashloopbackoff-previous-logs.txt) · [after](notes/02-crashloopbackoff-after.txt) · [recovery logs](notes/02-crashloopbackoff-recovery-logs.txt)

## Incident 3 — Service selector mismatch

**Symptom:** Both Pods were healthy, but the application was unreachable through its Service.

### Establish baseline and reproduce

```bash
k get pods -o wide --show-labels
WEB_IP=$(k get pods -l app=bad-image -o jsonpath='{.items[0].status.podIP}')
k exec deployment/crash-demo -- wget -T 5 -S -O /dev/null "http://$WEB_IP"
k expose deployment bad-image --name=web-service --type=ClusterIP --port=80 --target-port=80 --selector=app=wrong-label
k get svc -o wide
k describe svc web-service
k get endpointslices -l kubernetes.io/service-name=web-service
k get pods -l app=wrong-label
k get pods -l app=bad-image
k exec deployment/crash-demo -- nslookup web-service
k exec deployment/crash-demo -- wget -T 5 -S -O /dev/null http://web-service
k describe svc web-service > notes/03-service-mismatch-before.txt
k get endpointslices -l kubernetes.io/service-name=web-service -o yaml > notes/03-endpointslices-before.yaml
```

Observed:

- Direct Pod HTTP access: **200 OK**.
- Service name resolved to ClusterIP `10.96.155.247`.
- Short-name BusyBox nslookup also returned NXDOMAIN for other search-domain names and exited nonzero; the correct address was nevertheless returned, and wget resolved it.
- Service selector: `app=wrong-label`; Pod label: `app=bad-image`.
- EndpointSlice `web-service-h8658`: no endpoint addresses or ports.
- HTTP via Service: **Connection refused**.

**Root cause:** No Pod matched the Service selector. Kubernetes had a valid virtual IP and DNS record but no eligible backend.

### Fix and verify

```bash
k patch svc web-service -p '{"spec":{"selector":{"app":"bad-image"}}}'
k describe svc web-service
k get endpointslices -l kubernetes.io/service-name=web-service
k get endpointslices -l kubernetes.io/service-name=web-service -o yaml
k exec deployment/crash-demo -- wget -T 5 -S -O /dev/null http://web-service
k exec deployment/crash-demo -- wget -qO- http://web-service
k get deployments,pods,svc -o wide
k describe svc web-service > notes/03-service-mismatch-after.txt
k get endpointslices -l kubernetes.io/service-name=web-service -o yaml > notes/03-endpointslices-after.yaml
k exec deployment/crash-demo -- wget -T 5 -S -O /dev/null http://web-service > notes/03-http-verification.txt 2>&1
```

| Check | Before | After |
|---|---|---|
| ClusterIP | 10.96.155.247 | 10.96.155.247 |
| Selector | app=wrong-label | app=bad-image |
| Backend | None | 10.244.0.12:80 |
| Endpoint conditions | No endpoint | ready=true, serving=true, terminating=false |
| HTTP | Connection refused | 200 OK |
| Pods and restarts | Both Running, 0 | Same Pods, 0 |

The NGINX welcome page was retrieved successfully. No Pod restart or Service recreation was needed.

**Prevention:** Validate Service selectors against workload labels in deployment pipelines; monitor ready endpoints and synthetic HTTP checks.

Evidence: [before](notes/03-service-mismatch-before.txt) · [after](notes/03-service-mismatch-after.txt) · [empty EndpointSlice](notes/03-endpointslices-before.yaml) · [populated EndpointSlice](notes/03-endpointslices-after.yaml) · [HTTP verification](notes/03-http-verification.txt)

## Incident 4 — PVC Pending

**Scope:** Investigation only; no actual storage provisioning or change to existing StorageClasses.

```bash
kubectl-1.35 --context kind-day49 get storageclass
kubectl-1.35 --context kind-day49 describe storageclass standard
kubectl-1.35 --context kind-day49 get pv
kubectl-1.35 --context kind-day49 get pvc -A
kubectl-1.35 --context kind-day49 get pods -n local-path-storage
kubectl-1.35 --context kind-day49 get storageclass day50-missing-storage
```

Available StorageClass: `standard` (default), local-path provisioner, Delete reclaim policy, WaitForFirstConsumer binding mode, no volume expansion. The provisioner was Running 1/1 with historical restarts. The missing class lookup returned NotFound.

Manifest: [pvc-pending.yaml](pvc-pending.yaml).

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pending-pvc
  namespace: day50-lab
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: day50-missing-storage
  resources:
    requests:
      storage: 100Mi
```

```bash
k apply -f pvc-pending.yaml
k get pvc
k describe pvc pending-pvc
k get events --sort-by=.metadata.creationTimestamp
kubectl-1.35 --context kind-day49 get pv
k describe pvc pending-pvc > notes/04-pvc-pending.txt
kubectl-1.35 --context kind-day49 get storageclass -o wide > notes/04-storageclasses.txt
k get events --sort-by=.metadata.creationTimestamp > notes/04-pvc-events.txt
```

Observed: Pending, no assigned PV, no consuming Pod, and `ProvisioningFailed` from the persistentvolume-controller: requested StorageClass not found. No PV existed before or after this exercise.

**Root cause:** Explicitly requested StorageClass did not exist, and no existing suitable PV was available. Kubernetes does not silently substitute the default class.

**Recommended remediation (not executed):** Validate the correct class; safely recreate this new unbound claim using the appropriate class; supply a consuming Pod if WaitForFirstConsumer applies; verify Bound and the mounted volume. Never delete a production data-bearing claim as a generic troubleshooting step.

**Prevention:** Validate StorageClass names, access modes, capacity and topology before rollout; distinguish normal delayed binding from provisioning failures.

Evidence: [PVC description](notes/04-pvc-pending.txt) · [available classes](notes/04-storageclasses.txt) · [events](notes/04-pvc-events.txt)

## Final verification and cleanup

```bash
k get deployments,rs,pods,svc,pvc -o wide
k exec deployment/crash-demo -- wget -T 5 -S -O /dev/null http://web-service
k get deployments,rs,pods,svc,pvc -o wide > notes/05-final-verification.txt
```

Final pre-cleanup state: both Deployments 1/1 Ready, both replacement Pods Running with zero restarts, corrected Service selector, HTTP 200 OK, intentional PVC Pending.

The existing OpsPulse project was inspected before and after namespace cleanup:

```bash
kubectl-1.35 --context kind-opspulse get pods -n opspulse
kubectl-1.35 --context kind-opspulse get pvc -n opspulse
kubectl-1.35 --context kind-opspulse get pv

kubectl-1.35 --context kind-day49 delete namespace day50-lab --wait=true --timeout=120s
kubectl-1.35 --context kind-day49 get namespaces
kubectl-1.35 --context kind-day49 get nodes
kubectl-1.35 --context kind-day49 get pv
kind get clusters

kubectl-1.35 --context kind-opspulse get pods -n opspulse
kubectl-1.35 --context kind-opspulse get pvc -n opspulse
kubectl-1.35 --context kind-opspulse get pv
```

| Verification | Observed |
|---|---|
| Day50 namespace | Deleted; absent from namespace list |
| Day49 node | Ready, v1.34.11 |
| Day49 PVs | No resources found |
| Kind clusters | day49 and opspulse both preserved |
| OpsPulse app | Same Pod, 1/1 Running, restart count unchanged (99) |
| PostgreSQL | Same Pod, 1/1 Running, restart count unchanged (22) |
| PostgreSQL PVC | Bound, 1Gi, RWO, standard |
| PostgreSQL PV | Same volume ID, Bound before and after |

OpsPulse has historical restarts, but no restart-count change was observed across cleanup. Storage binding and Pod readiness were checked; database contents and application HTTP health were not tested in this final safety check.

Evidence: [final workload state](notes/05-final-verification.txt) · [RCA summary](notes/05-rca-summary.txt)

## RCA summary

| Incident | Root cause | Action | Result |
|---|---|---|---|
| ImagePullBackOff | Invalid image tag | Correct image | Resolved |
| CrashLoopBackOff | Exit code 1 from startup command | Correct Pod template | Resolved |
| Service mismatch | Selector does not match Pod labels | Correct selector | HTTP 200 OK |
| PVC Pending | Missing StorageClass | Investigate; recommend safe remediation | Investigation complete |

Four mandatory exercises completed. Day 49 NetworkPolicy work was not repeated as an optional Day 50 incident.

## Troubleshooting runbook

```mermaid
flowchart TD
    A["Identify symptom"] --> B{"Failure layer?"}
    B -->|"Image pull"| C["describe pod: image reference, registry events"]
    B -->|"Crash"| D["logs --previous; exit code; startup config"]
    B -->|"Connectivity"| E["Pod IP, Service DNS, selector, EndpointSlice, ports"]
    B -->|"Storage"| F["describe pvc; StorageClass; PV; provisioner"]
    C --> G["Confirm root cause before changes"]
    D --> G
    E --> G
    F --> G
    G --> H["Correct configuration or document investigation"]
    H --> I["Verify recovery; capture evidence; clean up"]
```

- **ImagePullBackOff:** Cannot obtain image. Check events first.
- **CrashLoopBackOff:** Container repeatedly exits. Check previous logs and last termination reason.
- **Service unreachable:** Check direct Pod access, DNS, selectors, ready endpoints and ports.
- **PVC Pending:** Check class, provisioning events, access mode, capacity and binding mode.

Memory trick: **SLEC** (Status, Logs, Events, Configuration) and **SPACE** (StorageClass, Provisioner, Access modes, Capacity, Events).

Production principles: preserve evidence, avoid random restarts, minimize changes, verify both resource state and customer-facing behaviour, and protect unrelated workloads.

## Interview preparation

1. **How does ImagePullBackOff differ from CrashLoopBackOff?** The former means Kubernetes cannot obtain the image; the latter means a container repeatedly terminates and restart attempts are delayed.
2. **Why inspect events first for a Pending Pod?** Events can identify scheduling, volume, or image acquisition failures before application logs exist.
3. **Why is logs --previous useful?** It retrieves logs from the previous terminated container instance when available.
4. **Can Running mean unhealthy?** Yes. Pod phase can be Running while a container waits in CrashLoopBackOff or readiness is false.
5. **Does the ReplicaSet replace the Pod on every container crash?** No. The kubelet normally restarts that container within the existing Pod.
6. **Why can DNS succeed while Service HTTP fails?** A normal ClusterIP Service can resolve even without eligible endpoints.
7. **Why might the EndpointSlice be empty?** No Pods match the selector; inspect labels, readiness and endpoint conditions to distinguish empty addresses from unready endpoints.
8. **Can a selector be fixed without restarting Pods?** Yes. Patch the Service and verify endpoint reconciliation and HTTP connectivity.
9. **Is PVC Pending always a failure?** No. WaitForFirstConsumer may delay binding until a consuming Pod is scheduled.
10. **What made this PVC Pending?** The named class did not exist, confirmed by ProvisioningFailed events.
11. **What does a successful rollout prove?** The Deployment reached its rollout criteria. Functional tests are still needed to establish application behaviour.
12. **What is your break/fix method?** Observe, collect evidence, isolate the root cause, correct the relevant configuration, verify, document and clean up.

## Repository structure

Actual files recorded in the terminal inventory, plus this README:

```text
Day50/
├── README.md
├── pvc-pending.yaml
└── notes/
    ├── 01-imagepullbackoff-after.txt
    ├── 01-imagepullbackoff-before.txt
    ├── 02-crashloopbackoff-after.txt
    ├── 02-crashloopbackoff-before.txt
    ├── 02-crashloopbackoff-previous-logs.txt
    ├── 02-crashloopbackoff-recovery-logs.txt
    ├── 03-endpointslices-after.yaml
    ├── 03-endpointslices-before.yaml
    ├── 03-http-verification.txt
    ├── 03-service-mismatch-after.txt
    ├── 03-service-mismatch-before.txt
    ├── 04-pvc-events.txt
    ├── 04-pvc-pending.txt
    ├── 04-storageclasses.txt
    ├── 05-final-verification.txt
    └── 05-rca-summary.txt
```

The screenshots directory was created locally but no screenshot files appeared in the provided inventory. Add only real captures if available (up to five per the assignment): image pull events, crash logs/events, selector mismatch, recovered workloads, and RCA summary.

---

**Winter Arc progress: 50/90 days (55.6%).**

**Observe → Investigate → Diagnose → Remediate → Verify → Document.**
