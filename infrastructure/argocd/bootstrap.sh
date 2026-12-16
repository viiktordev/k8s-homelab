#!/usr/bin/env bash
#
# Installs or upgrades Argo CD in the cluster of the current kubectl context.
# Safe to run again.

set -euo pipefail

CHART_VERSION="10.20.12" # Argo CD v3.6.6

cd "$(dirname "${BASH_SOURCE[0]}")"

echo "Context: $(kubectl config current-context)"
echo "Chart:   argo-cd ${CHART_VERSION}"
read -r -p "Continue? [y/N] " answer
[[ "${answer}" == "y" ]] || exit 1

kubectl apply -f ../../namespaces/argocd.yaml

helm upgrade --install argocd argo-cd \
  --repo https://argoproj.github.io/argo-helm \
  --version "${CHART_VERSION}" \
  --namespace argocd \
  --values values.yaml \
  --wait \
  --timeout 10m
