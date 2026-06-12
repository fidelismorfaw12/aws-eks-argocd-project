#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# install-argocd.sh – Deploy Argo CD and all GitOps resources on EKS
#
# Prerequisites:
#   - kubectl configured with EKS cluster access
#   - helm 3 installed
#   - Terraform outputs available (run from project root)
#
# Usage:
#   ./install-argocd.sh <CONTROLLER_ROLE_ARN> <SERVER_ROLE_ARN> <REPO_SERVER_ROLE_ARN> <AWS_REGION>
# -----------------------------------------------------------------------------

set -euo pipefail

CONTROLLER_ROLE="${1:?Usage: $0 <CONTROLLER_ROLE_ARN> <SERVER_ROLE_ARN> <REPO_SERVER_ROLE_ARN> <AWS_REGION>}"
SERVER_ROLE="${2:?Missing SERVER_ROLE_ARN}"
REPO_SERVER_ROLE="${3:?Missing REPO_SERVER_ROLE_ARN}"
AWS_REGION="${4:-us-east-1}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "============================================="
echo " Argo CD – EKS GitOps Deployment"
echo "============================================="
echo ""
echo "Controller Role : ${CONTROLLER_ROLE}"
echo "Server Role     : ${SERVER_ROLE}"
echo "Repo Server Role: ${REPO_SERVER_ROLE}"
echo "AWS Region      : ${AWS_REGION}"
echo ""

# ── Step 1: Add Argo CD Helm Repository ──────────────────────────────────
echo ">>> Adding Argo CD Helm repository..."
helm repo add argo https://argoproj.github.io/argo-helm 2>/dev/null || true
helm repo update

# ── Step 2: Install Argo CD via Helm ─────────────────────────────────────
echo ">>> Installing Argo CD via Helm..."
helm upgrade --install argocd argo/argo-cd \
  --namespace argocd \
  --create-namespace \
  --set controller.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${CONTROLLER_ROLE}" \
  --set server.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${SERVER_ROLE}" \
  --set repoServer.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${REPO_SERVER_ROLE}" \
  --set server.service.type=NodePort \
  --set server.replicas=2 \
  --set repoServer.replicas=2 \
  --set configs.params."server\.insecure"=true \
  --version 7.7.16 \
  --wait \
  --timeout 10m

echo ">>> Argo CD installation complete."
echo ""

# ── Step 3: Verify Argo CD pods are running ──────────────────────────────
echo ">>> Checking Argo CD pod status..."
kubectl get pods -n argocd
echo ""

# ── Step 4: Apply Argo CD Configuration (RBAC, Notifications) ────────────
echo ">>> Applying Argo CD RBAC and notification configuration..."
if [ -d "${SCRIPT_DIR}/argocd-config" ]; then
  kubectl apply -f "${SCRIPT_DIR}/argocd-config/"
  echo ">>> Configuration applied."
else
  echo "WARNING: argocd-config/ directory not found. Apply manually."
fi
echo ""

# ── Step 5: Apply AppProjects ────────────────────────────────────────────
echo ">>> Applying AppProjects..."
if [ -d "${SCRIPT_DIR}/argocd-apps/projects" ]; then
  kubectl apply -k "${SCRIPT_DIR}/argocd-apps/projects"
  echo ">>> AppProjects applied."
else
  echo "WARNING: projects directory not found. Apply manually."
fi
echo ""

# ── Step 6: Apply Applications (App of Apps) ─────────────────────────────
echo ">>> Applying Argo CD Applications (App of Apps pattern)..."
if [ -d "${SCRIPT_DIR}/argocd-apps/applications" ]; then
  kubectl apply -k "${SCRIPT_DIR}/argocd-apps/applications"
  echo ">>> Applications applied."
else
  echo "WARNING: applications directory not found. Apply manually."
fi
echo ""

# ── Step 7: Apply ApplicationSets ────────────────────────────────────────
echo ">>> Applying ApplicationSets..."
if [ -d "${SCRIPT_DIR}/argocd-apps/applicationsets" ]; then
  kubectl apply -k "${SCRIPT_DIR}/argocd-apps/applicationsets"
  echo ">>> ApplicationSets applied."
else
  echo "WARNING: applicationsets directory not found. Apply manually."
fi
echo ""

# ── Step 8: Get Argo CD admin password ───────────────────────────────────
echo ">>> Retrieving Argo CD admin password..."
ARGO_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' 2>/dev/null | base64 -d || echo "NOT_AVAILABLE")
echo "    Admin password: ${ARGO_PASSWORD}"
echo ""

# ── Step 9: Port-forward instructions ────────────────────────────────────
echo "============================================="
echo " Argo CD Deployment Complete!"
echo "============================================="
echo ""
echo "Access Argo CD UI:"
echo "  kubectl port-forward svc/argocd-server -n argocd 8080:443"
echo "  Open: https://localhost:8080"
echo "  Username: admin"
echo "  Password: ${ARGO_PASSWORD}"
echo ""
echo "Install Argo CD CLI:"
echo "  brew install argocd  # or download from https://github.com/argoproj/argo-cd/releases"
echo "  argocd login localhost:8080 --username admin --password '${ARGO_PASSWORD}' --insecure"
echo ""
echo "Check application status:"
echo "  kubectl get applications -n argocd"
echo "  kubectl get applicationsets -n argocd"
echo "  argocd app list"
echo ""
echo "Useful commands:"
echo "  argocd app get guestbook-dev              # View app details"
echo "  argocd app sync guestbook-dev             # Trigger manual sync"
echo "  argocd app diff guestbook-dev             # View drift from Git"
echo "  kubectl logs -n argocd -l app.kubernetes.io/name=argocd-application-controller --tail=50"
