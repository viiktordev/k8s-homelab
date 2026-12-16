# Kubernetes Homelab

A bare-metal Kubernetes cluster built from scratch for hands-on experimentation with Kubernetes administration, networking, storage, observability, security, and workload orchestration.

The cluster is bootstrapped with `kubeadm` and runs across multiple physical machines in my homelab.

This repository contains the declarative configuration used to manage the cluster and serves as both a learning environment and a practical platform for self-hosted workloads.

## Architecture

```text id="q1mzfv"
                         Internet
                            |
                     Router / NAT
                            |
                      Local Network
                            |
            +---------------+---------------+
            |                               |
     Control Plane                     Worker Nodes
            |                               |
            +--------- Kubernetes ----------+
                            |
                         Cilium
                            |
                    Cluster Workloads
```

The cluster currently consists of:

- 1 control-plane node
- 2 worker nodes
- Bare-metal infrastructure
- Debian Linux
- Kubernetes bootstrapped with `kubeadm`
- `containerd` as the container runtime
- Cilium as the CNI
- CoreDNS for cluster DNS

## Repository Structure

```text id="e29rkl"
k8s-homelab/
├── applications/
│   ├── README.md
│   ├── apps/
│   │   └── cypher-ai.yaml
│   └── infrastructure/
│
├── apps/
│   └── teamspeak/
│       ├── deployment.yaml
│       ├── service.yaml
│       ├── pv.yaml
│       └── pvc.yaml
│
├── infrastructure/
│   └── argocd/
│       ├── README.md
│       ├── bootstrap.sh
│       ├── root-application.yaml
│       └── values.yaml
│
├── namespaces/
│   ├── argocd.yaml
│   ├── production.yaml
│   └── sandbox.yaml
│
└── README.md
```

### `applications/`

Contains the Argo CD Applications, managed by the root Application. See [GitOps](#gitops).

### `apps/`

Contains Kubernetes manifests for workloads deployed to the cluster.

Each application is isolated in its own directory and can contain its own documentation and Kubernetes resources.

### `infrastructure/`

Contains the components that support the cluster itself, separated from application workloads.

- [`argocd`](infrastructure/argocd/README.md) — GitOps controller, installed with Helm

### `namespaces/`

Contains the namespace definitions used to logically organize workloads.

Currently:

- `production` — stable workloads
- `sandbox` — experiments and temporary workloads
- `argocd` — Argo CD

## GitOps

Argo CD follows the App of Apps pattern. A root Application watches [`applications/`](applications/README.md) on `main` and creates the Applications defined there, so none of them is registered by hand in the UI.

```text
root
 |
 v
applications/
 ├── apps/            -> cypher-ai (manifests in its own repository)
 └── infrastructure/  -> reserved for cluster components
```

TeamSpeak, the namespaces and Argo CD itself are not managed by the root yet, and are still applied by hand.

### Bootstrap

1. Install Argo CD, as described in [its README](infrastructure/argocd/README.md):

   ```bash
   ./infrastructure/argocd/bootstrap.sh
   ```

2. Create the [credentials](#credentials) that are not stored in Git.
3. Apply the root Application:

   ```bash
   kubectl apply -f infrastructure/argocd/root-application.yaml
   kubectl get applications -n argocd
   ```

If the Cypher Application already exists in the cluster, follow the [migration steps](applications/README.md#migrating-the-existing-cypher-application) instead of step 3.

### Adding an Application

1. Copy `applications/apps/cypher-ai.yaml` to `applications/apps/<name>.yaml`, or to `applications/infrastructure/<name>.yaml` for a cluster component.
2. Adjust the name, repository, path and destination namespace. Keep the `sync-options` annotation. If no manifest creates the namespace, add `CreateNamespace=true` to `spec.syncPolicy.syncOptions`.
3. For a private repository, register its credentials in the cluster first.
4. Open a Pull Request. After the merge, the root creates the Application.

For a Helm chart, pin the version and keep the values in `infrastructure/<name>/values.yaml`:

```yaml
spec:
  sources:
    - repoURL: <CHART_REPOSITORY>
      chart: <CHART>
      targetRevision: <CHART_VERSION>
      helm:
        valueFiles:
          - $values/infrastructure/<name>/values.yaml
    - repoURL: https://github.com/viiktordev/k8s-homelab.git
      targetRevision: main
      ref: values
```

### Credentials

Never commit these. Keep a copy in a password manager, since Git cannot restore them:

| Secret | Namespace | Purpose |
|---|---|---|
| Repository credential | `argocd` | Read the private `cypher-ai` repository |
| `cypher-ai` | `cypher-ai` | Application variables (template in `deploy/secret.example.yaml` of its repository) |
| `ghcr-pull` | `cypher-ai` | Pull the image from GHCR |
| `argocd-server-tls` | `argocd` | Optional, trusted certificate for the UI |

The repository credential can be registered in the UI, under **Settings > Repositories**, with a fine-grained token limited to read access to the contents of that repository.

For the other two, create the namespace first. `read -rs` keeps the token out of the shell history:

```bash
kubectl create namespace cypher-ai
kubectl apply -f <PATH_TO>/secret.yaml

read -rs GHCR_TOKEN
kubectl create secret docker-registry ghcr-pull -n cypher-ai \
  --docker-server=ghcr.io --docker-username=<GITHUB_USER> \
  --docker-password="$GHCR_TOKEN"
unset GHCR_TOKEN
```

### Rebuilding the cluster

1. Create the cluster with `kubeadm` and install Cilium.
2. Clone this repository and follow the [bootstrap](#bootstrap), including the credentials. Argo CD generates a new admin password.
3. Wait for the Applications to become `Synced` and `Healthy`.
4. Apply what the root does not manage:

   ```bash
   kubectl apply -f namespaces/
   kubectl apply -f apps/teamspeak/
   ```

Git restores configuration, not data. The TeamSpeak data is in `/data/teamspeak` on `k8s-worker-1` and needs its own backup. Cypher uses an `emptyDir`, so its snapshots are lost whenever the pod is recreated.

## Networking

The cluster uses **Cilium** as its Container Network Interface (CNI).

Cilium provides pod networking and connectivity between workloads running across the physical nodes.

Cluster networking has been validated using the Cilium connectivity test suite.

```bash id="4sr0q9"
cilium connectivity test
```

External services are currently exposed through Kubernetes Services and router-level NAT/port forwarding.

Future improvements will include dedicated load balancing and ingress infrastructure.

## Storage

Because the cluster runs on bare-metal infrastructure, there is no cloud-provided storage layer.

Persistent workloads currently use Kubernetes:

```text id="6k70sm"
Pod
 |
 v
PersistentVolumeClaim
 |
 v
PersistentVolume
 |
 v
Physical Storage
```

Local PersistentVolumes can use node affinity to ensure workloads are scheduled on the physical node containing their data.

This provides basic persistence while keeping the storage architecture simple and transparent.

A future iteration of the cluster may introduce dynamic provisioning and shared or distributed storage.

## Namespaces

Workloads are separated using Kubernetes namespaces.

```text id="t41s5g"
Cluster
├── argocd
│   └── Argo CD
│
├── production
│   └── Stable workloads
│
└── sandbox
    └── Experiments and testing
```

Additional namespaces will be introduced as infrastructure components such as monitoring and observability are added.

## Applications

Applications deployed to the cluster are stored under:

```text id="ljc2m4"
apps/
```

Each application is responsible for defining its own Kubernetes resources and documentation.

Currently deployed:

- TeamSpeak

Application-specific architecture and deployment instructions should be documented inside the corresponding application directory.

## Cluster Operations

Some useful commands for operating the cluster:

Check node status:

```bash id="z9g7mo"
kubectl get nodes -o wide
```

Check workloads across the cluster:

```bash id="s68v4v"
kubectl get pods -A -o wide
```

Check services:

```bash id="20fcdw"
kubectl get svc -A
```

Check persistent storage:

```bash id="9hiyxs"
kubectl get pv
kubectl get pvc -A
```

Check Cilium:

```bash id="sncjsl"
cilium status
```

Check cluster events:

```bash id="uxufmm"
kubectl get events -A --sort-by='.lastTimestamp'
```

## Current Stack

| Layer | Technology |
|---|---|
| Operating System | Debian Linux |
| Kubernetes | kubeadm |
| Container Runtime | containerd |
| Networking / CNI | Cilium |
| Cluster DNS | CoreDNS |
| Storage | Local PersistentVolumes |
| Workload Management | Kubernetes Deployments |
| Configuration | Kubernetes manifests |
| GitOps | Argo CD |

## Roadmap

The cluster will evolve as new Kubernetes concepts and infrastructure components are introduced.

Planned improvements include:

- Dynamic storage provisioning
- Shared or distributed persistent storage
- MetalLB
- Ingress Controller
- TLS certificate management
- Prometheus
- Grafana
- Centralized logging
- Resource requests and limits
- Liveness and readiness probes
- Network Policies
- Secrets management
- Backup and disaster recovery
- Cluster security improvements

The repository structure will evolve alongside the cluster, with infrastructure components eventually separated from application workloads.

## Goals

The primary goal of this homelab is to gain practical experience operating Kubernetes outside of a managed cloud environment.

Building the cluster from the ground up provides hands-on experience with:

- Cluster bootstrapping
- Node management
- Container runtimes
- Pod networking
- DNS
- Scheduling
- Persistent storage
- Service exposure
- Troubleshooting
- Cluster operations

The environment is also used for hands-on preparation for the **Certified Kubernetes Administrator (CKA)** certification.

## Philosophy

Instead of abstracting infrastructure behind managed services, this homelab intentionally exposes the underlying Kubernetes components.

The goal is not only to deploy applications, but to understand how the cluster behaves when nodes fail, Pods are recreated, storage moves, networking breaks, and infrastructure changes.
