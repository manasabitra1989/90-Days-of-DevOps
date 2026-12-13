# Day 47 – Kubernetes Production: Persistent Storage

## Objective

Understand Kubernetes persistent storage and demonstrate that application data survives Pod deletion and recreation.

## Environment

| Component | Configuration |
|---|---|
| Platform | WSL2 / Debian |
| Docker | 29.9.2 |
| Kind | v0.24.0 |
| Kubernetes | v1.34.11 |
| Cluster | kind-opspulse |
| Namespace | day47-lab |
| Container image | busybox:1.36 |
| StorageClass | standard |
| Provisioner | rancher.io/local-path |
| Requested storage | 1 GiB |
| Access mode | ReadWriteOnce |
| Reclaim policy | Delete |
| Binding mode | WaitForFirstConsumer |

## Concepts Learned

- PV: Represents allocated storage in Kubernetes.
- PVC: A workload's request for persistent storage.
- StorageClass: Defines how storage is dynamically provisioned.
- Provisioner: Creates backing storage and PersistentVolumes.
- CSI Driver: Connects Kubernetes to compatible storage systems.
- HostPath: Provides access to a directory on the Kubernetes node.
- ReadWriteOnce: Allows read-write mounting by one node.
- Reclaim Policy: Determines what happens to storage after its claim is released.
- WaitForFirstConsumer: Delays volume binding until a consumer Pod requires storage.

## Storage Architecture

```text
Pod: storage-demo
       |
MountPath: /data
       |
PVC: demo-pvc
       |
PersistentVolume
       |
HostPath backing storage
       |
proof.txt
```

## Step 1 – Environment Verification

```bash
docker --version
kind version
kubectl get nodes
kubectl get storageclass
kubectl get pods -n local-path-storage
```

Verified that the Kubernetes node and local-path provisioner were running.

## Step 2 – Create an Isolated Namespace

```bash
kubectl create namespace day47-lab
```

The isolated namespace prevented interference with existing OpsPulse resources.

## Step 3 – Create PVC and Pod

```bash
kubectl apply --dry-run=client -f storage-lab.yaml
kubectl apply -f storage-lab.yaml -n day47-lab
```

The PVC requested 1 GiB of persistent storage, which was dynamically provisioned using the default StorageClass.

## Step 4 – Verify Storage

```bash
kubectl get pvc -n day47-lab
kubectl get pv
kubectl get pods -n day47-lab -o wide
kubectl describe pvc demo-pvc -n day47-lab
kubectl describe pod storage-demo -n day47-lab
```

Results:

- PVC status: Bound
- Pod status: Running
- Mount path: /data
- Access mode: ReadWriteOnce
- Volume mode: Filesystem

## Step 5 – Write Temporary and Persistent Data

```bash
kubectl exec -n day47-lab storage-demo -- sh -c \
'echo Day47-temporary-test > /tmp/temporary.txt'
```

```bash
kubectl exec -n day47-lab storage-demo -- sh -c \
'echo Day47-storage-test > /data/proof.txt'
```

Both files were successfully created and verified.

## Step 6 – Delete and Recreate the Pod

```bash
kubectl delete pod storage-demo -n day47-lab
kubectl apply -f storage-lab.yaml -n day47-lab
```

```bash
kubectl wait --for=condition=Ready pod/storage-demo \
  -n day47-lab --timeout=120s
```

The existing PVC remained unchanged while a new Pod was created.

## Step 7 – Verify Data Persistence

```bash
kubectl exec -n day47-lab storage-demo -- cat /data/proof.txt
```

Output:

```text
Day47-storage-test
```

Temporary file verification:

```bash
kubectl exec -n day47-lab storage-demo -- cat /tmp/temporary.txt
```

Output:

```text
No such file or directory
```

## Experiment Results

| Property | Before | After |
|---|---|---|
| Pod name | storage-demo | storage-demo |
| Pod IP | 10.244.0.20 | 10.244.0.21 |
| Pod UID | 3018cd2f... | b6282434... |
| PVC UID | 5f5cc3ea... | 5f5cc3ea... |
| PVC status | Bound | Bound |
| Persistent file | Exists | Preserved |
| Temporary file | Exists | Lost |

The experiment confirmed that PVC-backed data survives Pod recreation.

## Step 8 – Verify Actual Backing Storage

```bash
PV_NAME=$(kubectl get pvc demo-pvc -n day47-lab \
  -o jsonpath='{.spec.volumeName}')

PV_PATH=$(kubectl get pv "$PV_NAME" \
  -o jsonpath='{.spec.hostPath.path}')

docker exec opspulse-control-plane \
  cat "$PV_PATH/proof.txt"
```

Output:

```text
Day47-storage-test
```

Verified that the same file was accessible directly from the Kind node filesystem.

## Step 9 – Troubleshooting Pending PVC

Created a separate PVC requesting 100 MiB without creating a consumer Pod.

```bash
kubectl apply -f pending-test.yaml -n day47-lab
kubectl describe pvc pending-demo -n day47-lab
```

Observed:

```text
Status: Pending
Used By: none
Reason: WaitForFirstConsumer
```

Root cause:

The default StorageClass uses WaitForFirstConsumer. The PVC was waiting for a Pod that required its storage.

This was expected behavior rather than a provisioning failure.

Removed the test claim:

```bash
kubectl delete pvc pending-demo -n day47-lab
```

## Step 10 – Safe Cleanup

Recorded the PV name, reclaim policy and backing directory before cleanup.

```bash
kubectl --context kind-opspulse delete namespace day47-lab
```

Verified cleanup:

```bash
kubectl get pvc -A
kubectl get pv
kubectl get pv "$PV_NAME"
```

The lab PV returned NotFound.

Verified backing storage removal:

```bash
docker exec opspulse-control-plane \
  test ! -e "$PV_PATH" && echo "Lab storage removed"
```

Output:

```text
Lab storage removed
```

Verified existing application resources:

```bash
kubectl get pvc -n opspulse
kubectl get pods -n opspulse
```

The existing PostgreSQL PVC remained Bound, and both OpsPulse and PostgreSQL Pods were Running.

Restored the default namespace:

```bash
kubectl config set-context kind-opspulse --namespace=default
```

## Production Lessons

1. Pods are replaceable, but important application data needs persistent storage.
2. A Bound PVC does not prove the application writes to the correct mount path.
3. Pending PVC status does not always indicate failure.
4. ReadWriteOnce means one node, not necessarily one Pod.
5. Local-path storage may not enforce the requested capacity as a filesystem quota.
6. Local storage depends on the availability of its node and backing filesystem.
7. Always inspect the reclaim policy before deleting a PVC.
8. Persistent storage is not a replacement for backups.
9. Investigate Kubernetes events before attempting corrective actions.
10. Verify that unrelated application resources remain intact after cleanup.

## Screenshots

- StorageClass configuration
- PVC Bound and PV details
- Pod volume mount
- Persistent data before Pod deletion
- Persistent data after Pod recreation

## Conclusion

Successfully implemented and verified Kubernetes persistent storage using PVs, PVCs and StorageClasses.

Demonstrated dynamic provisioning, data persistence, Pod recreation, node-level storage inspection, Pending PVC troubleshooting and safe storage reclamation.

All experiments were performed using a local Kind cluster without provisioning additional cloud storage.

**Day 47 Practical Lab: Successfully Completed.**
