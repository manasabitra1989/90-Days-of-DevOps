# Day 49/90 — Kubernetes Production: NetworkPolicy 🔐

**DevOps Winter Arc | Hands-on Kubernetes network security | 18 December 2026**

## Overview

This lab demonstrates least-privilege network access using Kubernetes NetworkPolicies. It also documents a real enforcement failure on the previous WSL2 kernel and the verification performed after updating WSL.

**Outcome:** 11/11 connectivity test outcomes matched expectations (six ingress and five egress-related tests). Both test namespaces were deleted at the end. The separate OpsPulse cluster remained available, with its PostgreSQL PVC bound.

## Learning objectives

- Understand ingress versus egress isolation and label-based selection.
- Implement default-deny and selective allow policies.
- Verify network enforcement with actual HTTP requests rather than relying on resource creation alone.
- Permit DNS separately from application traffic.
- Troubleshoot CNI, kernel, label, port and connectivity issues.
- Preserve existing workloads by explicitly targeting a disposable cluster and namespaces.

## Environment

| Component | Lab environment |
|---|---|
| Host | Windows + WSL2, Debian 13.8 (Trixie) |
| WSL kernel | 6.18.58.1-microsoft-standard-WSL2 |
| Docker | 29.9.2 |
| Kind | v0.33.0 (CLI) |
| Kubernetes | v1.34.11 |
| kubectl used | v1.35.12 (binary: kubectl-1.35) |
| Network implementation | Kindnet |
| Cluster/context | day49 / kind-day49 |
| Ingress namespace | day49-lab |
| Egress namespace | day49-egress |

All resources ran locally. No AWS resources were created. The default kubectl v1.36.1 was outside the supported one-minor-version skew for the v1.34 server; v1.35.12 was used instead.

## Architecture

### Ingress: only the authorized client can access NGINX

```mermaid
flowchart LR
  subgraph N["day49-lab"]
    C["client<br/>app=client"] -->|"TCP 80 allowed"| W["web / NGINX<br/>app=web"]
    O["other<br/>app=other"] -->|"TCP 80 blocked"| P["Ingress isolation"]
    P -.-> W
  end
```

### Egress: allow only required destinations

```mermaid
flowchart LR
  subgraph E["day49-egress"]
    C["client<br/>app=client"]
    S["web Service"]
    W["web Pod<br/>app=web"]
    C -->|"TCP 80"| S --> W
  end
  C -->|"UDP/TCP 53"| D["CoreDNS<br/>kube-system"]
  C -.->|"Other outbound traffic blocked"| X["Other destinations"]
```

## Directory structure

```text
Day49/
├── README.md
├── day49.yaml
├── deny-ingress.yaml
├── allow-client.yaml
├── deny-egress.yaml
├── allow-dns.yaml
├── allow-web-egress.yaml
├── notes/
│   ├── previous-deny-policy.yaml
│   ├── ingress-final.txt
│   ├── egress-final.txt
│   ├── ingress-policy-details.txt
│   ├── egress-policy-details.txt
│   └── kernel-verification.txt
└── screenshots/
```

The second namespace was created imperatively; reproduction commands are included below. The screenshots directory is intended for the lab evidence; its actual contents were not verified.

## 1. Environment and cluster health

From the Day49 directory, run:

```bash
kind get clusters
kubectl-1.35 --context kind-day49 get --raw='/readyz'
kubectl-1.35 --context kind-day49 get nodes -o wide
kubectl-1.35 --context kind-day49 get pods -A
docker stats --no-stream
```

The API returned `ok`, the control plane was Ready and the lab Pods and networking components were Running. The historical restart counts were not zero after the WSL recovery, so Running should not be interpreted as proof of uninterrupted availability.

If reproducing on a different system, first create a disposable Kind cluster with a compatible NetworkPolicy-capable network implementation and kernel. Do not assume policy enforcement merely because the API accepts NetworkPolicy resources. In this lab, an existing cluster was reused.

## 2. Ingress lab: baseline

`day49.yaml` declares a Namespace and three standalone Pods: NGINX (`nginx:1.27`) and two curl clients (`curlimages/curl:8.10.1`).

```bash
kubectl-1.35 --context kind-day49 apply -f day49.yaml --dry-run=server
kubectl-1.35 --context kind-day49 apply -f day49.yaml
kubectl-1.35 --context kind-day49 -n day49-lab wait --for=condition=Ready pod --all --timeout=120s
kubectl-1.35 --context kind-day49 -n day49-lab get pods -o wide --show-labels
kubectl-1.35 --context kind-day49 -n day49-lab get networkpolicy
```

For the restart of this lab, the old deny policy was backed up before being deleted to restore the unrestricted baseline. On a fresh lab, no NetworkPolicy should exist at this stage.

```bash
WEB_IP=$(kubectl-1.35 --context kind-day49 -n day49-lab get pod web -o jsonpath='{.status.podIP}')
test_ingress() {
  for p in client other; do
    echo "=== $p -> $WEB_IP ==="
    kubectl-1.35 --context kind-day49 -n day49-lab exec "$p" -- \
      curl -sS --connect-timeout 3 --max-time 5 -o /dev/null \
      -w 'HTTP: %{http_code}\n' "http://$WEB_IP"
  done
}
test_ingress
```

**Observed:** both returned HTTP 200. The observed web IP was 10.244.0.7; discover it dynamically on future runs.

## 3. Default-deny ingress

`deny-ingress.yaml` selects `app: web`, declares `policyTypes: [Ingress]` and contains `ingress: []`.

```bash
kubectl-1.35 --context kind-day49 apply -f deny-ingress.yaml --dry-run=server
kubectl-1.35 --context kind-day49 apply -f deny-ingress.yaml
kubectl-1.35 --context kind-day49 -n day49-lab describe networkpolicy deny-web-ingress
test_ingress
```

Allow time for policy reconciliation before testing.

**Observed:** both clients received HTTP 000 and curl exit code 28 (connection timeout). HTTP 000 is curl's indication that no HTTP response was received, not a server status code.

## 4. Selective ingress

`allow-client.yaml` selects the web Pod as the destination, allows sources labeled `app: client` in the same namespace and permits TCP port 80.

```bash
kubectl-1.35 --context kind-day49 apply -f allow-client.yaml --dry-run=server
kubectl-1.35 --context kind-day49 apply -f allow-client.yaml
kubectl-1.35 --context kind-day49 -n day49-lab get networkpolicy
kubectl-1.35 --context kind-day49 -n day49-lab describe networkpolicy allow-client-to-web
test_ingress
```

**Observed:** client HTTP 200; other HTTP 000 / curl exit 28.

The default-deny policy was kept active. Policies are additive: the effective ingress permissions are the union of applicable allow rules. An empty allow list does not override another matching allow rule.

## 5. Egress lab: create isolated workloads

Run in the separate disposable namespace:

```bash
kubectl-1.35 --context kind-day49 create namespace day49-egress
kubectl-1.35 --context kind-day49 -n day49-egress run web --image=nginx:1.27 --labels=app=web --port=80
kubectl-1.35 --context kind-day49 -n day49-egress run client --image=curlimages/curl:8.10.1 --labels=app=client --command -- sleep 36000
kubectl-1.35 --context kind-day49 -n day49-egress expose pod web --name=web --port=80 --target-port=80
kubectl-1.35 --context kind-day49 -n day49-egress wait --for=condition=Ready pod --all --timeout=120s
kubectl-1.35 --context kind-day49 -n day49-egress get pods,svc -o wide

test_service() {
  kubectl-1.35 --context kind-day49 -n day49-egress exec client -- \
    curl -v --connect-timeout 3 --max-time 5 http://web
}
test_service
```

**Observed:** DNS resolved to ClusterIP 10.96.251.172 and NGINX returned HTTP 200. The web Pod IP was 10.244.0.8.

## 6. Deny client egress

`deny-egress.yaml` selects only the client and grants no outbound permissions.

```bash
kubectl-1.35 --context kind-day49 apply -f deny-egress.yaml --dry-run=server
kubectl-1.35 --context kind-day49 apply -f deny-egress.yaml
kubectl-1.35 --context kind-day49 -n day49-egress describe networkpolicy deny-client-egress
test_service
EGRESS_WEB_IP=$(kubectl-1.35 --context kind-day49 -n day49-egress get pod web -o jsonpath='{.status.podIP}')
kubectl-1.35 --context kind-day49 -n day49-egress exec client -- \
  curl -v --connect-timeout 3 --max-time 5 "http://$EGRESS_WEB_IP"
```

**Observed:** hostname resolution timed out; the direct IP connection also timed out. These are two distinct failure stages.

## 7. Allow DNS only

Inspect actual DNS labels and Service:

```bash
kubectl-1.35 --context kind-day49 -n kube-system get pods -l k8s-app=kube-dns --show-labels
kubectl-1.35 --context kind-day49 -n kube-system get svc kube-dns
kubectl-1.35 --context kind-day49 get namespace kube-system --show-labels
kubectl-1.35 --context kind-day49 apply -f allow-dns.yaml --dry-run=server
kubectl-1.35 --context kind-day49 apply -f allow-dns.yaml
test_service
```

The DNS policy combines a namespace selector for `kube-system` and a Pod selector for `k8s-app: kube-dns` in the same peer entry. Both conditions must match. UDP and TCP port 53 are permitted.

**Observed:** `Host web:80 was resolved`, followed by a TCP connection timeout. DNS alone was restored. This behavior was verified on this network implementation; Service address translation and DNS topology can vary in other environments.

## 8. Allow application egress

`allow-web-egress.yaml` allows the selected client to connect to the web Pods in the same namespace on TCP 80.

```bash
kubectl-1.35 --context kind-day49 apply -f allow-web-egress.yaml --dry-run=server
kubectl-1.35 --context kind-day49 apply -f allow-web-egress.yaml
kubectl-1.35 --context kind-day49 -n day49-egress get networkpolicy
kubectl-1.35 --context kind-day49 -n day49-egress exec client -- \
  curl -sS --connect-timeout 3 --max-time 5 -o /dev/null -w 'HTTP: %{http_code}\n' http://web
```

**Observed:** HTTP 200 with all three egress policies active. No claim is made that every possible unauthorized destination was independently tested.

## 9. Verified test matrix (11/11)

| # | Scenario | Source → destination | Actual result | Match |
|---:|---|---|---|---|
| 1 | No ingress policy | client → web | HTTP 200 | Pass |
| 2 | No ingress policy | other → web | HTTP 200 | Pass |
| 3 | Deny ingress | client → web | HTTP 000 / exit 28 | Pass |
| 4 | Deny ingress | other → web | HTTP 000 / exit 28 | Pass |
| 5 | Selective ingress | client → web | HTTP 200 | Pass |
| 6 | Selective ingress | other → web | HTTP 000 / exit 28 | Pass |
| 7 | No egress policy | client → web Service | DNS resolved; HTTP 200 | Pass |
| 8 | Deny egress | client → web name | DNS resolution timeout | Pass |
| 9 | Deny egress | client → web Pod IP | TCP timeout | Pass |
| 10 | DNS-only allow | client → web name | DNS resolved; TCP timeout | Pass |
| 11 | DNS + web allow | client → web Service | HTTP 200 | Pass |

The count is per connectivity request, not per individual DNS/TCP observation. Server dry-runs and earlier troubleshooting checks are not counted.

## 10. Real troubleshooting: NetworkPolicy existed but did not enforce

### Incident and recovery

- On the previous WSL kernel (5.15.146.1), both clients still received HTTP 200 despite default-deny ingress.
- Policy selection and syntax were correct. Kindnet reported nftables synchronization errors, and NFQUEUE-related kernel options were missing.
- After WSL was updated to kernel 6.18.58.1, the rebuilt Debian environment was validated. Docker retained the previous Kind node containers, and the Git repository was restored through Day 48.
- Day49 manifests had not been pushed and were recreated. The existing test Pods were reused successfully.
- The new kernel configuration included the required queue features as modules; two relevant modules were observed loaded. Repeated baseline, deny and allow tests verified enforcement.

```bash
uname -r
zcat /proc/config.gz | grep -E '^(# )?CONFIG_(NF_TABLES|NETFILTER_NETLINK_QUEUE|NFT_QUEUE|NETFILTER_XT_TARGET_NFQUEUE)(=| is not set)'
docker exec day49-control-plane lsmod | grep -E 'nft_queue|nfnetlink_queue|xt_NFQUEUE|nf_tables'
kubectl-1.35 --context kind-day49 -n kube-system logs daemonset/kindnet --since=30m --tail=100
```

Observed updated kernel options:
```text
CONFIG_NETFILTER_NETLINK_QUEUE=m
CONFIG_NF_TABLES=y
CONFIG_NFT_QUEUE=m
CONFIG_NETFILTER_XT_TARGET_NFQUEUE=m
```

Loaded modules observed: `nfnetlink_queue` and `nft_queue`. The configuration of `xt_NFQUEUE` as a module does not prove it was loaded. The before/after controlled tests, not just module presence, established working policy enforcement.

### Production troubleshooting guide

| Symptom | Investigation |
|---|---|
| NetworkPolicy accepted but traffic still passes | Network implementation support, policy selectors, applicable allow policies, kernel capabilities and CNI logs |
| DNS timeout | Pod resolver configuration, DNS service/endpoints, UDP/TCP 53, egress peer selectors |
| TCP timeout | Source egress, destination ingress, target port, routing and packet filtering |
| Connection refused | Application listener, target port and endpoint health |
| HTTP 403 | Application/proxy authorization (HTTP response received) |
| Some clients allowed unexpectedly | Namespace and Pod labels; additive policies |
| API timeout | API endpoint reachability, node status, resource pressure, kubeconfig and compatible client version |

## 11. Key interview questions

1. **What is NetworkPolicy?** A Kubernetes resource that defines permitted network connections for selected Pods, when enforced by a compatible network implementation.
2. **Ingress vs egress?** Ingress controls incoming connections; egress controls outgoing connections initiated by selected Pods.
3. **What does an empty target podSelector select?** All Pods in the policy namespace.
4. **What is the default behavior?** Pods are not isolated in a direction until a policy selecting them declares that direction.
5. **Does default deny override a separate allow rule?** No. Applicable policy permissions are additive.
6. **Which side must permit communication?** If both directions are isolated, the source egress and the destination ingress must allow the connection. Reply traffic for allowed connections is implicitly allowed.
7. **What happens when namespaceSelector and podSelector appear in the same peer?** Both conditions must match; separate peer entries are alternatives.
8. **Why can DNS stop after denying egress?** DNS queries are network traffic. Add targeted UDP/TCP 53 permissions if needed.
9. **Why is curl HTTP 000 different from 403?** HTTP 000 indicates no HTTP response was received; 403 is an HTTP response indicating access refused.
10. **Why is CNI support important?** Kubernetes accepts policy definitions independently of whether the installed networking implementation enforces them.

## 12. Cleanup and verification

Before cleanup, policy descriptions, resource listings and kernel data were written to the notes directory.

```bash
kubectl-1.35 --context kind-day49 delete namespace day49-lab day49-egress
kubectl-1.35 --context kind-day49 get namespaces
kubectl-1.35 --context kind-opspulse get nodes
kubectl-1.35 --context kind-opspulse get pods -n opspulse
kubectl-1.35 --context kind-opspulse get pvc -n opspulse
```

Verified on 18 December 2026:

- Both test namespaces were deleted.
- The Day49 cluster retained only the standard/system and local-path-storage namespaces.
- OpsPulse control-plane node was Ready.
- OpsPulse app and postgres-0 Pods were Running and 1/1 Ready.
- PostgreSQL PVC postgres-data-postgres-0 was Bound (1Gi, RWO, standard).
- Both Kind clusters were retained. OpsPulse application-level HTTP and database read/write tests were not performed in this cleanup check. Historical restarts (app 99, postgres 22) were observed and warrant separate investigation if they continue increasing.

## 13. Production lessons

- Verify policy enforcement with both positive and negative tests.
- Separate workload identities and network permissions: RBAC is not a substitute for NetworkPolicy.
- Inventory required application destinations, DNS, monitoring and other dependencies before introducing production isolation.
- Use explicit cluster contexts, a disposable namespace and staged changes.
- Keep reproducible manifests and notes in version control. Review staged content before pushing and exclude credentials or sensitive data.
- NetworkPolicy is a network-level control, not HTTP authentication, encryption or comprehensive application security.

## References

- [Kubernetes Network Policies](https://kubernetes.io/docs/concepts/services-networking/network-policies/)
- [Kubernetes version skew policy](https://kubernetes.io/releases/version-skew-policy/)
- [Kind configuration](https://kind.sigs.k8s.io/docs/user/configuration/)

**Memory formula:** WHO (Pod labels) + WHERE (namespace) + DIRECTION (Ingress/Egress) + DESTINATION/SOURCE + PROTOCOL/PORT + VERIFY (real traffic).

**Learn → Implement → Test → Troubleshoot → Verify → Document → Repeat.**
