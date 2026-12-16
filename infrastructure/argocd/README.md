# Argo CD

Non-HA Argo CD installation, based on the official [`argo-cd` Helm chart](https://github.com/argoproj/argo-helm/tree/main/charts/argo-cd).

| | |
|---|---|
| Chart version | pinned in `bootstrap.sh` |
| Namespace | `argocd` |
| Helm release | `argocd` |
| Access | `ClusterIP`, through port-forward only |

## Files

- `bootstrap.sh`: installs or upgrades the release; holds the pinned chart version
- `values.yaml`: overrides on top of the chart defaults
- `../../namespaces/argocd.yaml`: namespace definition

## Installation

Requires `kubectl` with cluster-admin access, and `helm`.

Optionally, review the manifests first. This does not touch the cluster:

```bash
helm template argocd argo-cd \
  --repo https://argoproj.github.io/argo-helm \
  --version <CHART_VERSION> \
  --namespace argocd \
  --values infrastructure/argocd/values.yaml
```

Install, from the repository root. The script shows the target context and asks for confirmation:

```bash
./infrastructure/argocd/bootstrap.sh
```

Verify:

```bash
kubectl get pods -n argocd
```

The application controller, server, repo server and Redis should be running. The ApplicationSet controller is scaled to zero on purpose.

## Local access

```bash
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

Open <https://localhost:8080>. The browser warns about the certificate because it is self-signed.

`port-forward` listens on `127.0.0.1` by default. Do not add `--address 0.0.0.0` or a router port forwarding rule for this service.

## Initial authentication

The user is `admin`. Argo CD generates the password on first start and stores it in a Secret:

```bash
kubectl get secret argocd-initial-admin-secret -n argocd \
  -o jsonpath='{.data.password}' | base64 -d; echo
```

1. Log in and change the password under **User Info > Update Password**.
2. Delete the initial Secret, which is no longer used:

   ```bash
   kubectl delete secret argocd-initial-admin-secret -n argocd
   ```

The new password is stored as a hash in the `argocd-secret` Secret, in the cluster only. Do not commit it, and do not set it in `values.yaml`.

## Upgrade

1. Read the [chart changelog](https://github.com/argoproj/argo-helm/tree/main/charts/argo-cd#changelog) and the [Argo CD upgrade notes](https://argo-cd.readthedocs.io/en/stable/operator-manual/upgrading/overview/).
2. Change `CHART_VERSION` in `bootstrap.sh`, and commit it.
3. Run `./infrastructure/argocd/bootstrap.sh` again. The CRDs are upgraded with the chart.

To undo an upgrade, revert the commit and run the script again, or:

```bash
helm history argocd -n argocd
helm rollback argocd <REVISION> -n argocd
```

## Moving to self-management

Not configured yet. When the time comes, add an Argo CD `Application` that uses:

- the same chart, with `targetRevision` set to the version in `bootstrap.sh`
- this `values.yaml`, through a second source with a `ref`
- release name `argocd` and namespace `argocd`, so it adopts the existing resources

From then on, upgrades happen by changing `targetRevision` in Git, and `bootstrap.sh` is only needed to rebuild the cluster. Keep both versions equal.
