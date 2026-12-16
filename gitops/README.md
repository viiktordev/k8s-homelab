# GitOps

Argo CD `Application` resources, managed by the [root Application](../infrastructure/argocd/root-application.yaml) (App of Apps). Any manifest added here is created in the cluster after it reaches `main`.

Each Application has one file, named after it, directly in this directory: subdirectories are not read. This applies to workloads and to cluster components, such as the future ingress controller, local DNS and monitoring.

Only `Application` manifests belong here. Kubernetes manifests and Helm values stay in `apps/`, `infrastructure/` or the repository of the application.

Bootstrap, new Applications and disaster recovery are documented in the [main README](../README.md#gitops).

## Deletion safety

| Setting | Effect |
|---|---|
| Root with `prune: false` | Removing a file from Git leaves the Application running, and the root `OutOfSync` |
| Root without finalizer | `kubectl delete application root` keeps the children |
| Children with `Prune=false,Delete=false` | The root does not delete them, even in a cascading delete |

Delete the root only with `kubectl`. The UI and `argocd app delete` use cascading deletion by default.

`prune: true` in a child is a separate setting: it removes resources of that workload when they leave its own repository.

With `selfHeal: true` in the root, changes made to an Application in the UI are reverted. This includes turning off Auto-Sync: do it in Git.

To remove an Application for good:

1. Remove its file from Git and merge.
2. Check whether it has a finalizer:

   ```bash
   kubectl get application <NAME> -n argocd -o jsonpath='{.metadata.finalizers}'; echo
   ```

3. Run `kubectl delete application <NAME> -n argocd`. With `resources-finalizer.argocd.argoproj.io`, the workload is deleted too; without it, the workload keeps running and must be deleted separately.

## Migrating the existing Cypher Application

The Application was created in the UI. The root adopts it because the name and namespace match: Argo CD updates the existing object instead of creating another one. The workload is not touched as long as the `spec` is equivalent.

> The Application is named `cypher`; its repository and destination namespace are named `cypher-ai`. The name, project, destination, path, branch and sync policy were checked against the cluster. The `repoURL` and any extra field still have to be compared: steps 1 and 2 are mandatory before applying the root.

1. Export the live Application, outside this repository:

   ```bash
   kubectl get applications -n argocd
   kubectl get application cypher -n argocd -o yaml > ~/cypher-application.yaml
   ```

   `cypher` must be the only Application for this workload. With a different name in Git, the root would create a second one.

2. Compare it with Git. Neither command changes the cluster:

   ```bash
   kubectl diff -f gitops/cypher.yaml
   kubectl get application cypher -n argocd -o jsonpath='{.spec}'; echo
   ```

   The only expected difference is the `sync-options` annotation. `kubectl diff` does not show fields that exist only in the cluster, so also check the `spec` for `syncOptions`, `kustomize` or `ignoreDifferences`. Where they differ, the manifest must follow the cluster, through a commit. Do not copy `status`, `uid`, `resourceVersion` or credentials.

3. Merge the Pull Request. This alone changes nothing in the cluster.

4. Record the current pod, then apply the root from an updated `main`:

   ```bash
   kubectl get pods -n cypher-ai
   kubectl apply -f infrastructure/argocd/root-application.yaml
   ```

5. Verify. Both Applications should be `Synced` and `Healthy`, and the pod should have the same name and age:

   ```bash
   kubectl get applications -n argocd
   kubectl get pods -n cypher-ai
   ```

   A new pod is expected only if the Cypher pipeline deployed a new image in the meantime.

### Rollback

1. Confirm that the root has no finalizer, then delete it. Cypher keeps running and syncing from its own repository:

   ```bash
   kubectl get application root -n argocd -o jsonpath='{.metadata.finalizers}'; echo
   kubectl delete application root -n argocd
   ```

2. If the Cypher Application was changed, remove `status`, `metadata.uid`, `metadata.resourceVersion`, `metadata.generation` and `metadata.creationTimestamp` from the exported file, and run `kubectl apply -f ~/cypher-application.yaml`.
3. Revert the Pull Request, if the structure is no longer wanted.

Delete the root before reverting. Never delete the `cypher` Application as part of a rollback.
