# Argo CD

Non-HA Argo CD installation, based on the official [`argo-cd` Helm chart](https://github.com/argoproj/argo-helm/tree/main/charts/argo-cd).

| | |
|---|---|
| Chart version | pinned in `bootstrap.sh` |
| Namespace | `argocd` |
| Helm release | `argocd` |
| Access | `NodePort` 30443 (HTTPS), local network only |

## Files

- `bootstrap.sh`: installs or upgrades the release; holds the pinned chart version
- `values.yaml`: overrides on top of the chart defaults
- `root-application.yaml`: root of the App of Apps, applied after the installation (see [GitOps](../../README.md#gitops))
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

Get the IP of any node:

```bash
kubectl get nodes -o wide
```

Open `https://<NODE_IP>:30443` from a machine on the local network. The browser warns about the certificate because it is self-signed. Port 30080 only redirects to HTTPS.

Do not create router port forwarding rules for ports 30080 and 30443: Argo CD must not be reachable from the internet.

If the NodePort is not reachable, use a port-forward and open <https://localhost:8080>:

```bash
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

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

Not configured yet. When the time comes, add an Argo CD `Application` in `applications/infrastructure/` that uses:

- the same chart, with `targetRevision` set to the version in `bootstrap.sh`
- this `values.yaml`, through a second source with a `ref`
- release name `argocd` and namespace `argocd`, so it adopts the existing resources

From then on, upgrades happen by changing `targetRevision` in Git, and `bootstrap.sh` is only needed to rebuild the cluster. Keep both versions equal.
