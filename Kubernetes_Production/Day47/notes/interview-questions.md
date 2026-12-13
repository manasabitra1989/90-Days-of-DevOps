# Day 47 – Kubernetes Storage Interview Questions

## 1. What is the difference between PV and PVC?

PV represents allocated storage in Kubernetes. PVC is a workload's request for storage that binds to a suitable PV.

## 2. What is a StorageClass?

A StorageClass defines storage provisioning behavior, provisioner, reclaim policy, volume binding mode and other storage-specific settings.

## 3. What does ReadWriteOnce mean?

A volume can be mounted in read-write mode by one node. Multiple Pods on that same node may access the volume.

## 4. Why can a PVC remain Pending?

Possible reasons include:

- Missing StorageClass
- Unhealthy provisioner
- Unsupported access mode
- Insufficient compatible storage
- WaitForFirstConsumer without a consumer Pod

Always inspect PVC events before troubleshooting.

## 5. What does a CSI driver do?

The Container Storage Interface allows Kubernetes to integrate with compatible storage systems and perform operations such as provisioning, mounting and expanding volumes, depending on driver support.

## 6. Why should you check the reclaim policy before deleting a PVC?

The Delete policy normally removes the PV and its backing storage. Retain preserves the backing storage for manual management.

Deleting a claim without checking the policy can result in permanent data loss.

## 7. Does a Bound PVC guarantee data persistence?

No. The application must write to the correct mounted directory. Verify the mount and perform actual read/write and Pod recreation tests.

## 8. What happens when a Pod using a PVC is deleted?

The Pod is removed, but the PVC and backing storage can remain available. A new Pod referencing the same PVC can access the existing data.

## 9. What is WaitForFirstConsumer?

It delays volume binding and provisioning until a Pod requires the storage, helping Kubernetes select storage compatible with the Pod's scheduling requirements.

## 10. Why did a 1 GiB PVC report approximately 1007 GiB using df?

The local-path provisioner uses a directory on the underlying node filesystem. The requested capacity is not necessarily enforced as a dedicated filesystem quota.

## 11. What is HostPath?

HostPath exposes a file or directory from the Kubernetes node filesystem to a Pod.

## 12. What is the difference between persistence and backup?

Persistence allows data to survive application or Pod replacement. Backups provide separate recoverable copies that protect against accidental deletion, corruption and infrastructure failure.

## Practical Interview Explanation

I implemented a 1 GiB PVC using the default StorageClass in a local Kind cluster. I mounted the PVC at /data inside a BusyBox Pod.

I created both temporary and persistent files, deleted the Pod and recreated it using the same PVC.

The Pod UID and IP changed, but the PVC UID remained unchanged. The persistent file survived while the temporary file disappeared.

I also investigated a Pending PVC caused by WaitForFirstConsumer and verified the Delete reclaim policy during safe cleanup.
