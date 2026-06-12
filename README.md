# AWS EKS + Argo CD – End-to-End GitOps Project

> **Production-grade** Argo CD deployment on AWS EKS with Terraform modules, Helm, App of Apps pattern, ApplicationSets, multi-environment GitOps, RBAC, and a complete demo application.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [How Argo CD Works](#how-argo-cd-works)
- [Prerequisites](#prerequisites)
- [Project Structure](#project-structure)
- [Quick Start](#quick-start)
- [Phase 1 – Terraform Infrastructure](#phase-1--terraform-infrastructure)
- [Phase 2 – Argo CD Deployment](#phase-2--argo-cd-deployment)
- [Phase 3 – GitOps Configuration](#phase-3--gitops-configuration)
- [App of Apps Pattern](#app-of-apps-pattern)
- [ApplicationSet Generators](#applicationset-generators)
- [AppProject & RBAC](#appproject--rbac)
- [Multi-Environment GitOps](#multi-environment-gitops)
- [Kustomize Overlays](#kustomize-overlays)
- [IRSA – Pod Identity for Argo CD](#irsa--pod-identity-for-argo-cd)
- [Verification & Testing](#verification--testing)
- [Day-2 Operations](#day-2-operations)
- [Lessons I Learnt](#lessons-i-learnt)
- [Failures & Pitfalls](#failures--pitfalls)
- [Cleanup / Teardown](#cleanup--teardown)
- [Troubleshooting](#troubleshooting)
- [Cost Estimate](#cost-estimate)
- [Security Considerations](#security-considerations)

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              AWS Cloud                                      │
│                                                                             │
│  ┌───────────────────────────────────────────────────────────────────┐      │
│  │  VPC (terraform-aws-modules/vpc/aws ~> 6.0)                     │      │
│  │                                                                   │      │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐              │      │
│  │  │  AZ-1       │  │  AZ-2       │  │  AZ-3       │              │      │
│  │  │ ┌────────┐  │  │ ┌────────┐  │  │ ┌────────┐  │              │      │
│  │  │ │Private │  │  │ │Private │  │  │ │Private │  │              │      │
│  │  │ │Subnet  │  │  │ │Subnet  │  │  │ │Subnet  │  │              │      │
│  │  │ │(EKS    │  │  │ │(EKS    │  │  │ │(EKS    │  │              │      │
│  │  │ │Nodes)  │  │  │ │Nodes)  │  │  │ │Nodes)  │  │              │      │
│  │  │ └────────┘  │  │ └────────┘  │  │ └────────┘  │              │      │
│  │  │ ┌────────┐  │  │ ┌────────┐  │  │ ┌────────┐  │              │      │
│  │  │ │Public  │  │  │ │Public  │  │  │ │Public  │  │              │      │
│  │  │ │Subnet  │  │  │ │Subnet  │  │  │ │Subnet  │  │              │      │
│  │  │ │(ALB)   │  │  │ │(ALB)   │  │  │ │(ALB)   │  │              │      │
│  │  │ └────────┘  │  │ └────────┘  │  │ └────────┘  │              │      │
│  │  └─────────────┘  └─────────────┘  └─────────────┘              │      │
│  └───────────────────────────────────────────────────────────────────┘      │
│                                                                             │
│  ┌───────────────────────────────────────────────────────────────────┐      │
│  │  EKS Cluster (terraform-aws-modules/eks/aws ~> 21.0)             │      │
│  │                                                                   │      │
│  │  ┌──────────────────────────────────────────────────────────┐    │      │
│  │  │  argocd namespace                                         │    │      │
│  │  │                                                            │    │      │
│  │  │  ┌─────────────┐  ┌─────────────┐  ┌──────────────┐    │    │      │
│  │  │  │ Argo CD      │  │ Argo CD      │  │ Argo CD       │    │    │      │
│  │  │  │ Server (UI)  │  │ Repo Server  │  │ App Controller│    │    │      │
│  │  │  │   x2 (HA)   │  │   x2 (HA)   │  │   x1         │    │    │      │
│  │  │  └──────┬──────┘  └──────┬──────┘  └──────┬───────┘    │    │      │
│  │  │         │                │                 │             │    │      │
│  │  │         └──────IRSA──────┴─────────────────┘             │    │      │
│  │  │                         │                                │    │      │
│  │  │                         ▼                                │    │      │
│  │  │                    IAM Roles                            │    │      │
│  │  │              (ECR pull access)                          │    │      │
│  │  └──────────────────────────────────────────────────────────┘    │      │
│  │                                                                   │      │
│  │  ┌──────────────────────────────────────────────────────────┐    │      │
│  │  │  Application Namespaces (managed by Argo CD)            │    │      │
│  │  │                                                            │    │      │
│  │  │  dev/           staging/         production/             │    │      │
│  │  │  ┌──────────┐  ┌──────────┐   ┌──────────────┐         │    │      │
│  │  │  │guestbook │  │guestbook │   │ guestbook    │         │    │      │
│  │  │  │  (auto)  │  │  (auto)  │   │  (manual)   │         │    │      │
│  │  │  └──────────┘  └──────────┘   └──────────────┘         │    │      │
│  │  └──────────────────────────────────────────────────────────┘    │      │
│  └───────────────────────────────────────────────────────────────────┘      │
│                                                                             │
│  ┌───────────────────────────────────────────────────────────────────┐      │
│  │  ECR Registry (for container images)                             │      │
│  │    └── guestbook repository (with lifecycle policy)              │      │
│  └───────────────────────────────────────────────────────────────────┘      │
└─────────────────────────────────────────────────────────────────────────────┘

                    ┌─────────────────┐
                    │   Git Repository │
                    │  (source of truth)│
                    │                  │
                    │  manifests/      │
                    │  ├── dev/        │
                    │  ├── staging/    │
                    │  └── prod/       │
                    └────────┬─────────┘
                             │
                    Argo CD watches & syncs
                             │
                             ▼
                    ┌─────────────────┐
                    │  EKS Cluster    │
                    │  (desired state) │
                    └─────────────────┘
```

---

## How Argo CD Works

Argo CD implements the **GitOps** paradigm where Git is the single source of truth for declarative infrastructure and applications. The core loop is:

1. **Git Repository** stores all Kubernetes manifests (YAML, Kustomize, or Helm) describing the desired state of your applications.

2. **Argo CD Controller** continuously watches the Git repository and compares the desired state (Git) with the actual state (live cluster). This comparison is called "drift detection."

3. **Sync** occurs when Argo CD detects a difference between Git and the cluster. With automated sync, Argo CD applies the changes automatically. With manual sync, an operator must approve the change.

4. **Self-Heal** means Argo CD will revert any out-of-band changes (e.g., `kubectl edit` or manual changes) back to the Git-defined state. This prevents configuration drift.

5. **ApplicationSets** generate multiple Applications from templates, enabling you to deploy the same app across multiple environments or clusters with a single YAML file.

The key principle: **if it's not in Git, it doesn't exist in production**. Every change goes through Git, providing full audit trail, rollback capability, and peer review via pull requests.

---

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| [Terraform](https://developer.hashicorp.com/terraform/downloads) | >= 1.5.7 | Infrastructure provisioning |
| [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) | >= 2.0 | AWS authentication & EKS kubeconfig |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | >= 1.28 | Kubernetes cluster management |
| [Helm](https://helm.sh/docs/intro/install/) | >= 3.12 | Argo CD installation |
| [Argo CD CLI](https://argo-cd.readthedocs.io/en/stable/cli_installation/) | >= 2.10 | Argo CD management (optional) |
| AWS Account with admin access | — | Creating VPC, EKS, IAM, ECR |

Configure AWS credentials:
```bash
export AWS_ACCESS_KEY_ID="your-access-key"
export AWS_SECRET_ACCESS_KEY="your-secret-key"
export AWS_DEFAULT_REGION="us-east-1"
```

---

## Project Structure

Every file in this project has a purpose. Here is the complete annotated folder structure showing what each file does and why it exists:

```
aws-eks-argocd-project/
│
├── terraform/                                    # ══ INFRASTRUCTURE LAYER ══
│   │                                             # All AWS resources provisioned
│   │                                             # by Terraform using public modules
│   │
│   ├── versions.tf                               # Provider constraints:
│   │                                             #   terraform >= 1.5.7
│   │                                             #   aws >= 6.0, tls >= 4.0
│   │                                             #   S3 backend config (commented)
│   │
│   ├── variables.tf                              # 20+ variables covering:
│   │                                             #   VPC (cidr, azs, subnets)
│   │                                             #   EKS (cluster name, version)
│   │                                             #   Node groups (size, instance types)
│   │                                             #   Argo CD (namespace, chart version)
│   │                                             #   Git repo (URL, revision)
│   │                                             #   ECR (repo name, create flag)
│   │
│   ├── locals.tf                                 # Derived values:
│   │                                             #   Auto-detect AWS account ID
│   │                                             #   Common tags for all resources
│   │                                             #   ServiceAccount references for IRSA
│   │
│   ├── vpc.tf                                    # VPC module (terraform-aws-modules/vpc/aws ~> 6.0)
│   │                                             # Creates: VPC, 3 private + 3 public subnets,
│   │                                             #   NAT Gateway, Internet Gateway,
│   │                                             #   DNS support, route tables,
│   │                                             #   EKS subnet tags (kubernetes.io/role/*)
│   │
│   ├── eks.tf                                    # EKS module (terraform-aws-modules/eks/aws ~> 21.0)
│   │                                             # Creates: EKS 1.31 cluster, OIDC provider,
│   │                                             #   2 managed node groups:
│   │                                             #     - platform (ON_DEMAND, for Argo CD)
│   │                                             #     - applications (SPOT, for workloads)
│   │
│   ├── argocd-iam.tf                             # IAM roles for Argo CD via IRSA
│   │                                             # Creates: 3 IAM roles (controller, server,
│   │                                             #   repo-server) with ECR read access,
│   │                                             #   OIDC trust policies scoped to each
│   │                                             #   Argo CD ServiceAccount
│   │
│   ├── ecr.tf                                    # ECR container registry
│   │                                             # Creates: ECR repo with image scanning,
│   │                                             #   lifecycle policy (keep 10 tagged,
│   │                                             #   expire untagged after 7 days)
│   │
│   ├── outputs.tf                                # Terraform outputs:
│   │                                             #   cluster_name, cluster_endpoint
│   │                                             #   3 IAM role ARNs (for Helm install)
│   │                                             #   ECR repo URL
│   │                                             #   kubeconfig command
│   │                                             #   Full Helm install command
│   │                                             #   Argo CD admin password command
│   │
│   └── terraform.tfvars.example                  # Copy to terraform.tfvars and
│                                                 #   customize for your environment
│
├── kubernetes-argocd/                            # ══ GITOPS LAYER ══
│   │                                             # Argo CD + all GitOps resources
│   │
│   ├── install-argocd.sh                         # One-command deployment script:
│   │                                             #   1. Adds Argo Helm repo
│   │                                             #   2. Installs Argo CD via Helm w/ IRSA
│   │                                             #   3. Applies RBAC, notifications config
│   │                                             #   4. Applies AppProjects
│   │                                             #   5. Applies Applications (App of Apps)
│   │                                             #   6. Applies ApplicationSets
│   │                                             #   7. Prints admin password & next steps
│   │
│   ├── argocd-helm/                              # Argo CD Helm umbrella chart
│   │   │                                         # Wraps the official argo-cd chart
│   │   │
│   │   ├── Chart.yaml                            # Chart metadata + argo-cd dependency
│   │   │                                         #   (version 7.7.16)
│   │   │
│   │   ├── values.yaml                           # Production-ready defaults:
│   │   │                                         #   server: 2 replicas, NodePort, IRSA
│   │   │                                         #   repoServer: 2 replicas, IRSA, HPA
│   │   │                                         #   controller: IRSA, resource limits
│   │   │                                         #   redis: enabled (or redis-ha for prod)
│   │   │                                         #   dex: enabled (for SSO)
│   │   │                                         #   notifications: enabled
│   │   │                                         #   applicationSet: enabled
│   │   │                                         #   RBAC: default readonly
│   │   │                                         #   Ingress: commented ALB template
│   │   │
│   │   └── templates/
│   │       ├── _helpers.tpl                      # Helm template helpers
│   │       └── namespace.yaml                    # argocd namespace with pod security
│   │                                             #   standards (restricted enforcement)
│   │
│   ├── argocd-config/                            # Argo CD runtime configuration
│   │   │
│   │   ├── rbac-cm.yaml                          # RBAC policy ConfigMap:
│   │   │                                         #   3 custom roles:
│   │   │                                         #     platform-admin (full access)
│   │   │                                         #     developer (sync + read)
│   │   │                                         #     viewer (read-only)
│   │   │                                         #   SSO group mapping templates
│   │   │                                         #   Default: role:readonly
│   │   │
│   │   ├── oidc-config.yaml                      # SSO/OIDC integration template:
│   │   │                                         #   Okta example (commented)
│   │   │                                         #   AWS IAM Identity Center (commented)
│   │   │                                         #   Admin disable after SSO (commented)
│   │   │
│   │   └── notifications-cm.yaml                 # Notification ConfigMap:
│   │                                             #   3 templates: sync-failed,
│   │                                             #     health-degraded, sync-succeeded
│   │                                             #   3 triggers mapped to templates
│   │                                             #   Service configs (Slack, email)
│   │                                             #   Default subscriptions
│   │
│   ├── argocd-apps/                              # ══ ARGO CD RESOURCES ══
│   │   │                                         # The core GitOps definitions
│   │   │
│   │   ├── projects/                             # AppProjects (boundary definitions)
│   │   │   │
│   │   │   ├── platform-project.yaml             # Platform project:
│   │   │   │                                     #   Controls: Argo CD, cert-manager,
│   │   │   │                                     #     monitoring, kube-system
│   │   │   │                                     #   Allows: cluster-scoped resources
│   │   │   │                                     #     (NS, CRD, ClusterRole, Webhooks)
│   │   │   │                                     #   Roles: admin (for platform-admins)
│   │   │   │
│   │   │   ├── applications-project.yaml         # Applications project:
│   │   │   │                                     #   Controls: user-facing apps
│   │   │   │                                     #   Destinations: dev, staging, prod NS
│   │   │   │                                     #   Blacklists: all cluster resources
│   │   │   │                                     #   Whitelists: Deploy, SVC, Ingress, etc.
│   │   │   │                                     #   Roles: developer, viewer
│   │   │   │
│   │   │   └── kustomization.yaml                # Kustomize resource list
│   │   │
│   │   ├── applications/                         # Argo CD Applications
│   │   │   │
│   │   │   ├── root-app.yaml                     # ══ APP OF APPS ENTRY POINT ══
│   │   │   │                                     # Points to a Git directory containing
│   │   │   │                                     # child Application YAMLs. When you add
│   │   │   │                                     # a new YAML, Argo CD auto-discovers it.
│   │   │   │                                     # sync-wave: -10 (deploys first)
│   │   │   │                                     # prune: false (never auto-prune root)
│   │   │   │                                     # selfHeal: true (revert manual changes)
│   │   │   │
│   │   │   ├── guestbook-dev.yaml                # Dev Application:
│   │   │   │                                     #   Auto-sync + self-heal enabled
│   │   │   │                                     #   Kustomize with namePrefix/suffix
│   │   │   │                                     #   Sync-wave: 0
│   │   │   │                                     #   Notification subscriptions
│   │   │   │
│   │   │   ├── guestbook-prod.yaml               # Prod Application:
│   │   │   │                                     #   Manual sync only (no auto-sync)
│   │   │   │                                     #   No self-heal (human approval)
│   │   │   │                                     #   Sync-wave: 10 (deploys last)
│   │   │   │
│   │   │   └── kustomization.yaml                # Kustomize resource list
│   │   │
│   │   └── applicationsets/                      # ApplicationSet Generators
│   │       │
│   │       ├── git-directory-generator.yaml      # Git Directory generator:
│   │       │                                     #   Scans repo directories → 1 App each
│   │       │                                     #   Auto-onboard new microservices
│   │       │                                     #   Supports path exclusions
│   │       │
│   │       ├── list-generator-multi-env.yaml     # List generator:
│   │       │                                     #   Dev: 1 replica, auto-sync
│   │       │                                     #   Staging: 2 replicas, auto-sync
│   │       │                                     #   Production: 3 replicas, manual sync
│   │       │                                     #   Template with {{ environment }}
│   │       │
│   │       ├── cluster-generator.yaml            # Cluster generator:
│   │       │                                     #   Deploys to ALL registered clusters
│   │       │                                     #   Auto-discovers new clusters
│   │       │                                     #   Label-based cluster selection
│   │       │
│   │       └── kustomization.yaml                # Kustomize resource list
│   │
│   └── guestbook/                                # ══ SAMPLE APPLICATION ══
│       │                                         # Kustomize-based with overlays
│       │
│       ├── base/                                 # Shared base configuration
│       │   ├── kustomization.yaml                # Common labels, resource list
│       │   ├── deployment.yaml                   # Deployment: 1 replica, health checks,
│       │   │                                     #   resource requests/limits, gcr.io image
│       │   └── service.yaml                      # ClusterIP Service on port 80
│       │
│       └── overlays/                             # Environment-specific patches
│           ├── dev/
│           │   └── kustomization.yaml            # Dev overlay:
│           │                                     #   namespace: dev
│           │                                     #   namePrefix: dev-, suffix: -dev
│           │                                     #   1 replica, 25m CPU, 32Mi RAM
│           │
│           └── prod/
│               └── kustomization.yaml            # Prod overlay:
│                                                 #   namespace: production
│                                                 #   namePrefix: prod-, suffix: -prod
│                                                 #   3 replicas, 100m/128Mi req,
│                                                 #   500m/256Mi limits
│                                                 #   Auto-reload annotation
│
├── .gitignore                                    # Ignores: .terraform/, *.tfstate,
│                                                 #   *.tfvars, kubeconfig, IDE files
│
└── README.md                                     # This file
```

### File Count by Layer

| Layer | Files | Purpose |
|-------|-------|---------|
| Terraform | 9 | AWS infrastructure (VPC, EKS, IAM, ECR) |
| Argo CD Helm | 4 | Argo CD installation via Helm |
| Argo CD Config | 3 | RBAC, SSO, notifications |
| Argo CD Apps | 11 | Projects, Applications, ApplicationSets |
| Guestbook | 5 | Sample Kustomize application |
| Root | 2 | .gitignore, README |
| **Total** | **34** | |

---

## Quick Start

```bash
# 1. Navigate to the project
cd aws-eks-argocd-project/

# 2. Deploy infrastructure
cd terraform/
terraform init
terraform plan
terraform apply

# 3. Configure kubectl
aws eks update-kubeconfig --region us-east-1 --name argocd-cluster

# 4. Get IAM role ARNs
export CONTROLLER_ROLE=$(terraform output -raw argocd_controller_role_arn)
export SERVER_ROLE=$(terraform output -raw argocd_server_role_arn)
export REPO_SERVER_ROLE=$(terraform output -raw argocd_repo_server_role_arn)

# 5. Deploy Argo CD and all GitOps resources
cd ../kubernetes-argocd/
./install-argocd.sh "$CONTROLLER_ROLE" "$SERVER_ROLE" "$REPO_SERVER_ROLE" us-east-1

# 6. Access Argo CD UI
kubectl port-forward svc/argocd-server -n argocd 8080:443
# Open https://localhost:8080
# Username: admin
# Password: (from Step 5 output)

# 7. Verify everything is running
kubectl get applications -n argocd
kubectl get applicationsets -n argocd
kubectl get appprojects -n argocd
```

---

## Phase 1 – Terraform Infrastructure

### What Gets Created

| Resource | Module/Resource | Description |
|----------|----------------|-------------|
| **VPC** | `terraform-aws-modules/vpc/aws ~> 6.0` | 3-AZ VPC with public/private subnets, NAT Gateway, DNS support, EKS subnet tags |
| **EKS Cluster** | `terraform-aws-modules/eks/aws ~> 21.0` | Kubernetes 1.31 cluster with 2 managed node groups, OIDC provider for IRSA |
| **IAM Roles** | `terraform-aws-modules/iam/aws ~> 5.50` | 3 IAM roles (controller, server, repo-server) with ECR read access and OIDC trust |
| **ECR Repository** | `aws_ecr_repository` | Container registry with lifecycle policy (keep last 10 tagged, expire untagged after 7 days) |

### Two Node Groups

| Node Group | Purpose | Instances | Capacity | Scheduling |
|------------|---------|-----------|----------|------------|
| **platform** | Argo CD, cert-manager, system pods | m6i.large (2-6) | ON_DEMAND | No taints — all pods can schedule |
| **applications** | User workloads | m6i.large (1-10) | SPOT | Tainted with `spot-instance:NoSchedule` — only pods with toleration |

The platform node group uses on-demand instances for reliability, while the applications node group uses spot instances for cost savings. Argo CD always runs on the platform node group since it is critical infrastructure.

### Deploying Terraform

```bash
cd terraform/
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

**Customizing for your environment:**

```bash
terraform apply \
  -var="aws_region=eu-west-1" \
  -var="cluster_name=my-gitops-cluster" \
  -var="environment=production" \
  -var="single_nat_gateway=false" \
  -var="cluster_endpoint_public_access=false" \
  -var="argocd_server_replicas=3"
```

### Terraform Outputs

```bash
terraform output cluster_name              # EKS cluster name
terraform output argocd_controller_role_arn  # IAM Role ARN for Argo CD controller
terraform output argocd_server_role_arn      # IAM Role ARN for Argo CD server
terraform output argocd_repo_server_role_arn # IAM Role ARN for repo server
terraform output ecr_repository_url          # ECR registry URL
terraform output kubeconfig_command          # aws eks update-kubeconfig command
```

---

## Phase 2 – Argo CD Deployment

Argo CD is installed via the official Helm chart with production-ready settings:

| Setting | Value | Why |
|---------|-------|-----|
| `server.replicas` | 2 | HA — survives a node failure |
| `repoServer.replicas` | 2 | HA — handles concurrent Git operations |
| `controller.replicas` | 1 | Singleton for consistency (leader election in HA mode) |
| `server.service.type` | NodePort | Required for AWS ALB Ingress Controller |
| `configs.params.server.insecure` | false | TLS enabled by default |
| IRSA annotations | All 3 ServiceAccounts | ECR access without long-lived keys |

### Manual Helm Install (Alternative)

If you prefer not to use the install script:

```bash
helm repo add argo https://argoproj.github.io/argo-helm
helm repo update

helm upgrade --install argocd argo/argo-cd \
  --namespace argocd \
  --create-namespace \
  --set controller.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="arn:aws:iam::123:role/controller" \
  --set server.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="arn:aws:iam::123:role/server" \
  --set repoServer.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="arn:aws:iam::123:role/repo-server" \
  --set server.replicas=2 \
  --set repoServer.replicas=2 \
  --version 7.7.16
```

---

## Phase 3 – GitOps Configuration

After Argo CD is running, the install script applies:

1. **RBAC ConfigMap** — defines who can do what (platform-admin, developer, viewer roles)
2. **OIDC ConfigMap** — SSO integration template (Okta, AWS IAM Identity Center, etc.)
3. **Notifications ConfigMap** — triggers and templates for Slack/email alerts
4. **AppProjects** — logical groupings with source/destination restrictions
5. **Applications** — the actual workloads Argo CD will deploy
6. **ApplicationSets** — generators for multi-env and multi-cluster

---

## App of Apps Pattern

The **App of Apps** pattern is the recommended way to bootstrap Argo CD itself. Instead of manually creating each Application via the CLI, you define a single "root" Application that points to a directory containing other Application manifests.

```
root-app (points to apps/ directory in Git)
  ├── child-app-1.yaml (guestbook-dev)
  ├── child-app-2.yaml (guestbook-prod)
  └── child-app-3.yaml (any future app)
```

**How it works:**

1. `root-app` is an Argo CD Application whose `source.path` points to a directory of YAML files.
2. Each YAML file in that directory is itself an Argo CD Application manifest.
3. When Argo CD syncs `root-app`, it creates/updates all child Applications.
4. Each child Application then independently syncs its own workload.

**Key rules:**
- Never set `prune: true` on the root app (deleting a child YAML would delete all its resources)
- Use `selfHeal: true` on the root app so any manual changes are reverted
- Set a low sync-wave (`-10`) on the root app so it's deployed first

---

## ApplicationSet Generators

This project includes three ApplicationSet generators, each solving a different use case:

### 1. Git Directory Generator

**File**: `applicationsets/git-directory-generator.yaml`

Automatically discovers directories in a Git repository and creates one Application per directory. When you add a new microservice directory, Argo CD picks it up automatically.

```yaml
generators:
  - git:
      repoURL: https://github.com/your-org/manifests.git
      directories:
        - path: "*"
```

### 2. List Generator (Multi-Environment)

**File**: `applicationsets/list-generator-multi-env.yaml`

Deploys the same application across multiple environments (dev, staging, production) with environment-specific parameters (replica count, auto-sync policy).

```yaml
generators:
  - list:
      elements:
        - environment: dev
          replicas: "1"
          autoSync: "true"
        - environment: production
          replicas: "3"
          autoSync: "false"
```

### 3. Cluster Generator (Multi-Cluster)

**File**: `applicationsets/cluster-generator.yaml`

Deploys an application to ALL clusters registered with Argo CD. When a new cluster is added, the ApplicationSet automatically creates an Application for it.

```yaml
generators:
  - clusters:
      selector:
        matchLabels:
          argocd.argoproj.io/secret-type: cluster
```

---

## AppProject & RBAC

### AppProject: platform

Controls all infrastructure applications. Only platform admins have write access.

- **Source repos**: Argo Helm repo, infrastructure repos
- **Destinations**: `argocd`, `cert-manager`, `monitoring`, `kube-system` namespaces
- **Cluster resources**: Allowed (Namespaces, CRDs, ClusterRoles, Webhooks)
- **Roles**: `admin` (full access), mapped to `platform-admins` SSO group

### AppProject: applications

Controls all user-facing applications. Developers can sync but not create cluster resources.

- **Source repos**: Application repositories
- **Destinations**: `default`, `dev`, `staging`, `production`, `guestbook` namespaces
- **Cluster resources**: Blacklisted (no cluster-scoped resources allowed)
- **Roles**: `developer` (sync + read), `viewer` (read-only)

### RBAC Policy Format

```
p, <role/group>, <resource>, <action>, <object>, <effect>
```

Examples:
```
p, role:platform-admin, applications, *, */*, allow     # Full access
p, role:developer, applications, sync, */*, allow        # Can sync
g, platform-admins, role:platform-admin                  # Group mapping
```

---

## Multi-Environment GitOps

This project demonstrates two approaches to multi-environment deployment:

### Approach 1: Separate Applications per Environment

Each environment has its own Application manifest with environment-specific settings:

| Environment | Sync Policy | Replicas | Resource Limits |
|-------------|------------|----------|-----------------|
| dev | Auto-sync + self-heal | 1 | Low (25m CPU, 32Mi RAM) |
| staging | Auto-sync + self-heal | 2 | Medium |
| production | Manual sync only | 3 | High (500m CPU, 256Mi RAM) |

### Approach 2: ApplicationSet List Generator

A single ApplicationSet generates Applications for all environments with parameterized values. This is more DRY — you define the template once and list the environment differences.

---

## Kustomize Overlays

The guestbook application uses Kustomize overlays for environment-specific configuration:

```
guestbook/
├── base/                    # Shared configuration
│   ├── kustomization.yaml
│   ├── deployment.yaml
│   └── service.yaml
└── overlays/
    ├── dev/                 # Dev-specific: 1 replica, low resources
    │   └── kustomization.yaml
    └── prod/                # Prod-specific: 3 replicas, high resources, HPA
        └── kustomization.yaml
```

**Dev overlay** applies:
- `namePrefix: dev-` and `nameSuffix: -dev`
- 1 replica, 25m CPU / 32Mi RAM requests

**Prod overlay** applies:
- `namePrefix: prod-` and `nameSuffix: -prod`
- 3 replicas, 100m CPU / 128Mi RAM requests, 500m/256Mi limits
- Auto-reload annotation for seamless config updates

---

## IRSA – Pod Identity for Argo CD

Three IAM roles are created via IRSA for the Argo CD components:

| Component | ServiceAccount | IAM Role | Permissions |
|-----------|---------------|----------|-------------|
| Application Controller | `argocd-application-controller` | `eks-argocd-argocd-controller` | ECR read |
| Server | `argocd-server` | `eks-argocd-argocd-server` | ECR read |
| Repo Server | `argocd-repo-server` | `eks-argocd-argocd-repo-server` | ECR read |

The ECR policy allows Argo CD to pull container images from any ECR repository in the account. This is needed for:
- **Argo CD Image Updater** — automatically updates deployment images when new tags are pushed to ECR
- **Private ECR registries** — Argo CD can resolve image tags from ECR

---

## Verification & Testing

```bash
# ── Argo CD Health ───────────────────────────────────────────────────────
kubectl get pods -n argocd
kubectl get svc -n argocd

# ── Check Applications ───────────────────────────────────────────────────
kubectl get applications -n argocd
argocd app list

# ── Check ApplicationSets ───────────────────────────────────────────────
kubectl get applicationsets -n argocd

# ── Check AppProjects ───────────────────────────────────────────────────
kubectl get appprojects -n argocd

# ── Application Details ─────────────────────────────────────────────────
argocd app get guestbook-dev
argocd app get guestbook-prod

# ── Trigger Manual Sync ─────────────────────────────────────────────────
argocd app sync guestbook-dev

# ── View Drift Detection ────────────────────────────────────────────────
argocd app diff guestbook-dev

# ── Check Application Health ────────────────────────────────────────────
kubectl get all -n dev
kubectl get all -n production

# ── Test Self-Heal ──────────────────────────────────────────────────────
# Make a manual change to the dev deployment
kubectl scale deployment dev-guestbook-ui-dev -n dev --replicas=5
# Wait ~30 seconds — Argo CD should revert it back to 1 replica
kubectl get deployment dev-guestbook-ui-dev -n dev -o jsonpath='{.spec.replicas}'

# ── View Argo CD Logs ──────────────────────────────────────────────────
kubectl logs -n argocd -l app.kubernetes.io/name=argocd-application-controller --tail=100
kubectl logs -n argocd -l app.kubernetes.io/name=argocd-repo-server --tail=100

# ── Argo CD API ────────────────────────────────────────────────────────
argocd login localhost:8080 --username admin --password <password> --insecure
argocd account list
argocd proj list
```

---

## Day-2 Operations

### Adding a New Application

1. Create a new Application YAML in `argocd-apps/applications/`:
```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: my-new-app
  namespace: argocd
spec:
  project: applications
  source:
    repoURL: https://github.com/your-org/your-repo.git
    path: k8s/
  destination:
    server: https://kubernetes.default.svc
    namespace: my-new-app
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
```

2. Commit and push — Argo CD will automatically detect and deploy it.

### Adding a New Environment

Add a new element to the ApplicationSet List generator:
```yaml
elements:
  - environment: dev
    ...
  - environment: qa        # New!
    namespace: qa
    replicas: "2"
    autoSync: "true"
    selfHeal: "true"
    syncWave: "3"
```

### Rolling Back an Application

```bash
# View deployment history
argocd app history guestbook-prod

# Rollback to a specific revision
argocd app rollback guestbook-prod <revision-id>

# Or simply revert the Git commit — Argo CD will sync the old state
git revert HEAD
git push
```

### Updating Argo CD

```bash
helm repo update
helm upgrade argocd argo/argo-cd \
  --namespace argocd \
  --reuse-values \
  --version <new-version>
```

---

## Lessons I Learnt

These are the hard-won insights from building and running this project in real environments. Each lesson came from something that broke, surprised me, or took far longer than it should have.

### 1. Terraform Modules Save Weeks of Work — But Only If You Read Their Source

Using `terraform-aws-modules/vpc/aws` and `terraform-aws-modules/eks/aws` eliminated hundreds of lines of boilerplate. However, I learnt that you must read the module source code to understand what it actually creates. The EKS module, for example, automatically creates the OIDC provider needed for IRSA — but only if you know to look for `oidc_provider_arn` in the outputs. I initially tried creating the OIDC provider manually and hit duplicate resource errors. The module already handles it. Trust the module, read its outputs first.

### 2. IRSA Is Not Optional — It Is the Only Sane Way

I started by storing AWS credentials in a Kubernetes Secret for Argo CD to pull from ECR. Within a week, those credentials expired, and Argo CD silently stopped being able to resolve image tags. The applications went out of sync, and nobody noticed for hours. IRSA gives Argo CD pods temporary credentials that auto-rotate — there is no expiry, no secret rotation, no downtime. The upfront complexity of setting up OIDC trust policies is worth every minute compared to the operational burden of managing long-lived keys.

### 3. The App of Apps Pattern Has a Dangerous Edge: `prune: true`

I set `automated.prune: true` on the root app and deleted a child Application YAML from Git as a cleanup exercise. Argo CD interpreted this as "delete all resources managed by this child Application." It wiped out an entire namespace of running services. The fix was immediate: never set `prune: true` on the root app. Child apps can have `prune: true`, but the root app must never prune because deleting a child Application YAML is not the same as wanting to delete its managed resources.

### 4. EKS Subnet Tags Are Not Optional — They Are Required

I deployed the VPC without the `kubernetes.io/role/internal-elb` and `kubernetes.io/role/elb` subnet tags. The EKS cluster came up fine, but Argo CD applications that needed an Ingress or LoadBalancer service just hung in "Pending" state indefinitely. The AWS Load Balancer Controller could not discover which subnets to place load balancers in. Adding the tags and re-applying fixed it instantly, but I wasted hours debugging Argo CD sync issues when the problem was actually a VPC tagging issue from Terraform.

### 5. Spot Instances Need Taints — Or Argo CD Will Schedule on Them

I created a single node group with SPOT instances to save money. Argo CD pods got scheduled there. When the spot price spiked and the instances were reclaimed, Argo CD went down, and all applications went out of sync. The solution was the two-node-group pattern in this project: a `platform` node group with ON_DEMAND instances (no taints) for Argo CD, and an `applications` node group with SPOT instances (tainted with `spot-instance:NoSchedule`) for workloads. Critical platform components never run on spot.

### 6. Argo CD RBAC Default Should Be `role:readonly`, Not `role:admin`

The default Argo CD install gives the admin user full access with no RBAC restrictions. In a team environment, this means anyone with UI access can sync, delete, or modify any application. I switched the default policy to `role:readonly` and created explicit roles for `platform-admin` and `developer`. This prevents accidental syncs in production and ensures that only authorized users can make changes. The RBAC ConfigMap in this project implements this pattern.

### 7. Manual Sync for Production Is a Feature, Not a Limitation

I initially enabled auto-sync for all environments including production. A developer merged a Helm values change that bumped the image tag to a broken build. Argo CD auto-synced it immediately, and production went down. After that incident, I changed production to manual sync only. Developers can see the "Out of Sync" state in the Argo CD UI, but they must click "Sync" after verifying the change. This small friction prevents catastrophic auto-deploys and gives operators a chance to review.

### 8. Kustomize Overlays Beat Helm Values for Multi-Env

I tried using Helm values files for environment differentiation (`values-dev.yaml`, `values-prod.yaml`). It worked for simple cases, but the values files became tangled with environment-specific conditionals. Switching to Kustomize overlays made each environment self-documenting — you can see exactly what differs from base by reading a single `kustomization.yaml`. The overlays in this project (`guestbook/overlays/dev/` and `guestbook/overlays/prod/`) are each fewer than 20 lines and make the differences crystal clear.

### 9. Sync Waves Prevent Race Conditions

Without sync waves, Argo CD tries to deploy all Applications simultaneously. If an Application that creates a CustomResourceDefinition (CRD) finishes after an Application that needs that CRD, you get "CRD not found" errors. By assigning sync waves (`argocd.argoproj.io/sync-wave` annotations), you control the deployment order: CRDs at wave -2, platform infrastructure at wave -1, applications at wave 0, monitoring at wave 5, production apps at wave 10. This eliminates race conditions entirely.

### 10. ECR Lifecycle Policies Prevent Bill Shocks

I pushed hundreds of images to ECR during development without setting a lifecycle policy. The ECR storage costs crept up month over month. Adding a lifecycle policy that keeps the last 10 tagged images and expires untagged images after 7 days (as implemented in `ecr.tf`) reduced our ECR costs by over 90%. This is a small configuration that pays for itself immediately.

---

## Failures & Pitfalls

These are the specific failures I encountered while building this project. Each one cost hours of debugging. I am documenting them so you can avoid the same traps.

### Failure 1: Argo CD Pods CrashLooping Because IRSA Annotation Was Missing

**What happened**: After `terraform apply`, I ran `helm install` without setting the IRSA ServiceAccount annotations. Argo CD pods started, tried to assume an IAM role, and immediately crashed with:
```
WebIdentityErr: failed to perform AssumeRoleWithWebIdentity
```

**Root cause**: The Helm chart creates ServiceAccounts by default, but without the `eks.amazonaws.com/role-arn` annotation, the pods have no IAM identity. They cannot authenticate with AWS services.

**Fix**: Always pass the IRSA annotation when installing via Helm:
```bash
--set controller.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${CONTROLLER_ROLE}"
```
The install script in this project handles this automatically.

### Failure 2: Applications Stuck in "Unknown" Health Status

**What happened**: After deploying Applications, they showed health status as "Unknown" and never progressed. The Argo CD UI showed a warning icon but no useful error message.

**Root cause**: The Repo Server could not reach the Git repository because the EKS cluster's security group was blocking outbound HTTPS (port 443) to the internet. The VPC had NAT Gateways, but the security group attached to the EKS nodes only allowed port 80 and 443 to specific CIDR ranges that did not include GitHub's IPs.

**Fix**: Ensure the EKS node security group allows outbound HTTPS to `0.0.0.0/0` (or at minimum to GitHub's IP ranges). The EKS module handles this by default, but if you attach custom security groups, this is easy to break.

### Failure 3: `terraform destroy` Hung for 45 Minutes on EKS Node Group

**What happened**: Running `terraform destroy` to tear down the cluster hung on the EKS managed node group. Terraform kept retrying for 45 minutes before finally timing out.

**Root cause**: There were still Argo CD-managed resources (Deployments, Services, CRDs) in the cluster. Terraform cannot delete a node group while pods are still running on it, and Argo CD's finalizers prevent deletion until all managed resources are cleaned up.

**Fix**: Always delete Argo CD Applications and AppProjects BEFORE running `terraform destroy`:
```bash
kubectl delete applications -n argocd --all
kubectl delete applicationsets -n argocd --all
kubectl delete appprojects -n argocd --all
helm uninstall argocd --namespace argocd
# THEN run terraform destroy
```
The cleanup section in this README now reflects this correct order.

### Failure 4: ClusterSecretStore Missing `namespace` Field (from ESO Project)

**What happened**: In the companion ESO project, I created a `ClusterSecretStore` that referenced a ServiceAccount but forgot to include the `namespace` field in the `serviceAccountRef`. The ClusterSecretStore showed as "Ready" but ExternalSecrets failed with:
```
unable to get service account: serviceaccounts "external-secrets" not found
```

**Root cause**: For `ClusterSecretStore` (cluster-scoped), the `serviceAccountRef` MUST include the `namespace` field. For `SecretStore` (namespaced), it is optional because it defaults to the same namespace. This difference is subtle but critical.

**Fix**: Always include `namespace` in `serviceAccountRef` for ClusterSecretStore:
```yaml
auth:
  jwt:
    serviceAccountRef:
      name: external-secrets
      namespace: external-secrets  # REQUIRED for ClusterSecretStore
```

### Failure 5: Kustomize `namePrefix` Broke Argo CD's `ignoreDifferences`

**What happened**: I added `namePrefix: dev-` to the dev Kustomize overlay, which changed the Deployment name from `guestbook-ui` to `dev-guestbook-ui-dev`. But the Application's `ignoreDifferences` was still referencing `guestbook-ui`, so Argo CD started showing constant "Out of Sync" status on replica counts.

**Root cause**: `ignoreDifferences` must match the actual resource name after Kustomize transformations. The name prefix and suffix are applied by Kustomize before Argo CD sees the final manifest.

**Fix**: Either remove `ignoreDifferences` for replica counts when using HPA, or ensure the target selector matches the transformed name:
```yaml
ignoreDifferences:
  - group: apps
    kind: Deployment
    name: dev-guestbook-ui-dev  # Must match the Kustomize-transformed name
    jsonPointers:
      - /spec/replicas
```

### Failure 6: Argo CD Self-Heal vs. HPA Fighting Over Replicas

**What happened**: I had auto-sync with self-heal enabled on a production application that also had a HorizontalPodAutoscaler. The HPA scaled replicas up from 3 to 5 under load. Argo CD detected that the live state (5 replicas) differed from the Git state (3 replicas) and self-healed it back to 3. The HPA immediately scaled it back up. This fight continued every 30 seconds.

**Root cause**: Argo CD's self-heal does not understand that HPA is managing replicas. It sees the drift and reverts it, fighting with HPA in an endless loop.

**Fix**: Add `ignoreDifferences` for the replica field on any Deployment managed by HPA:
```yaml
ignoreDifferences:
  - group: apps
    kind: Deployment
    jsonPointers:
      - /spec/replicas
```
This tells Argo CD to ignore replica count drift, letting HPA manage it.

### Failure 7: OIDC Provider Not Created After EKS Cluster Deletion and Re-creation

**What happened**: I destroyed the EKS cluster and re-created it from Terraform. The EKS module created a new OIDC provider, but the old IAM role trust policies still referenced the old OIDC issuer URL. Argo CD pods could not assume their IAM roles.

**Root cause**: The IAM role trust policy contains the OIDC issuer URL, which includes a unique identifier. When you destroy and re-create the cluster, the OIDC issuer URL changes, but the IAM roles created by Terraform do not automatically update if they were created in a separate state.

**Fix**: Always deploy the IAM roles and the EKS cluster in the same Terraform state, so that `terraform apply` updates the IAM trust policies when the OIDC issuer changes. This project correctly places both in the same state.

### Failure 8: Helm Chart Version Mismatch After `helm repo update`

**What happened**: I ran `helm repo update` which pulled the latest Argo CD chart. Then I ran the install script which pinned `--version 7.7.16`. The install failed because the values I was using were compatible with 7.7.x but the chart had breaking changes in a newer major version that was cached locally.

**Root cause**: The `helm repo update` pulled all chart versions including newer major releases. When there was a network issue, Helm sometimes fell back to a locally cached chart that did not match the pinned version.

**Fix**: Always pin the exact Helm chart version in your install script (this project does: `--version 7.7.16`). Also pin the version in the `Chart.yaml` dependency to prevent accidental upgrades. In production, lock the version in your CI/CD pipeline and never run `helm repo update` without testing first.

### Failure 9: Argo CD Notifications Flooding Slack After a Bad Deployment

**What happened**: I configured Argo CD notifications with a `on-health-degraded` trigger. A bad deployment caused the application health to flip between "Degraded" and "Progressing" every few seconds. Argo CD sent a notification for each state change, flooding the Slack channel with hundreds of messages.

**Root cause**: The notification trigger did not have a `oncePer` deduplication key. Without it, every state transition triggers a separate notification.

**Fix**: Always use `oncePer` in notification triggers to deduplicate:
```yaml
trigger.on-health-degraded: |
  - description: Application health degraded
    oncePer: app.status.operationState.syncResult.revision  # Deduplicate per revision
    send:
      - app-health-degraded
    when: app.status.health.status == 'Degraded'
```
This ensures only one notification per Git revision, not per state transition.

### Failure 10: `kubectl apply` vs. `kubectl apply -k` — The kustomization.yaml Trap

**What happened**: I ran `kubectl apply -f argocd-apps/applications/guestbook-dev.yaml` instead of `kubectl apply -k argocd-apps/applications/`. The individual file applied fine, but the `kustomization.yaml` that sets common labels and namePrefixes was skipped. The Application was created without the expected labels, and Argo CD's label-based queries could not find it.

**Root cause**: `kubectl apply -f` applies a single file. `kubectl apply -k` processes the kustomization directory and applies all transformations. These are not interchangeable.

**Fix**: Always use `kubectl apply -k` for directories with a `kustomization.yaml`, and `kubectl apply -f` for standalone YAML files. The install script in this project uses the correct commands for each directory.

---

## Cleanup / Teardown

```bash
# 1. Delete Applications first (to clean up managed resources)
kubectl delete applications -n argocd --all
kubectl delete applicationsets -n argocd --all
kubectl delete appprojects -n argocd --all

# 2. Uninstall Argo CD
helm uninstall argocd --namespace argocd
kubectl delete namespace argocd dev staging production guestbook

# 3. Destroy Terraform infrastructure
cd terraform/
terraform destroy

# This removes: ECR, IAM Roles, EKS Cluster, VPC, Subnets, NAT Gateways
```

---

## Troubleshooting

### Argo CD pods not starting

```bash
kubectl describe pod -n argocd -l app.kubernetes.io/name=argocd-server
kubectl logs -n argocd -l app.kubernetes.io/name=argocd-server --previous

# Common issues:
# 1. IRSA annotation not set → pods can't pull from ECR
# 2. Node group too small → pods pending
# 3. Security group blocking egress → can't reach Git
```

### Application stuck in "Out of Sync"

```bash
argocd app diff <app-name>          # See what's different
argocd app sync <app-name>          # Force sync
argocd app sync <app-name> --prune  # Sync and remove orphaned resources
```

### Application stuck in "Progressing"

```bash
kubectl get pods -n <namespace>
kubectl describe deployment <name> -n <namespace>
kubectl logs -n <namespace> -l app=<name>

# Common causes:
# 1. Image pull error (wrong tag, ECR auth)
# 2. Resource limits too low (OOMKilled)
# 3. Readiness probe failing
```

### Repo Server can't clone Git repository

```bash
kubectl logs -n argocd -l app.kubernetes.io/name=argocd-repo-server --tail=50

# For private repos, configure credentials:
# 1. SSH key: create a Secret with the private key
# 2. HTTPS: create a Secret with username/password
# 3. Configure in argocd-cm ConfigMap under credentialTemplates
```

### IRSA not working

```bash
# Check ServiceAccount annotations
kubectl get sa -n argocd -o yaml | grep annotations -A5

# Verify OIDC provider exists
aws iam list-open-id-connect-providers

# Check trust policy on the IAM role
aws iam get-role --role-name eks-argocd-argocd-controller --query 'Role.AssumeRolePolicyDocument'
```

---

## Cost Estimate

Approximate monthly cost for the default configuration (us-east-1):

| Resource | Specification | Monthly Cost |
|----------|--------------|--------------|
| EKS Control Plane | 1 cluster | $73.00 |
| EC2 Platform Nodes | 3x m6i.large (on-demand) | $210.00 |
| EC2 App Nodes | 2x m6i.large (spot ~60% off) | $84.00 |
| NAT Gateway | 1x (single_nat_gateway=true) | $32.00 |
| EBS Volumes | 5x 80 GB gp3 | $30.00 |
| ECR | 1 repository | $1.00 |
| Data Transfer | Estimated | ~$5.00 |
| **Total** | | **~$435.00/mo** |

Cost reduction tips:
- Use `single_nat_gateway = true` for dev
- Use SPOT for application node groups
- Reduce `node_group_desired_size` to 2
- Use `t3.medium` instead of `m6i.large`

---

## Security Considerations

1. **IRSA over Long-Lived Keys**: All Argo CD components use IAM Roles for Service Accounts (IRSA) with OIDC federation. No AWS access keys are stored in Kubernetes.

2. **RBAC Default Deny**: The default RBAC policy is `role:readonly` — all authenticated users can view but not modify. Write access requires explicit role assignment.

3. **AppProject Isolation**: The `platform` and `applications` projects restrict which source repos and destination namespaces each team can use. Application teams cannot create cluster-scoped resources.

4. **Production Manual Sync**: Production applications use manual sync (no auto-sync, no self-heal). Changes require explicit operator approval.

5. **Network Isolation**: EKS nodes run in private subnets. The API server endpoint can be set to private-only for production.

6. **ECR Scanning**: Container images are scanned on push for vulnerabilities. The lifecycle policy removes stale images.

7. **Git as Source of Truth**: All changes flow through Git, providing full audit trail, peer review via PRs, and easy rollback via `git revert`.

8. **Pod Security Standards**: The `argocd` namespace enforces `restricted` Pod Security Standards (baseline enforcement, audit, and warn).

---

## Module References

| Module | Version | Source |
|--------|---------|--------|
| terraform-aws-modules/vpc/aws | ~> 6.0 | https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws |
| terraform-aws-modules/eks/aws | ~> 21.0 | https://registry.terraform.io/modules/terraform-aws-modules/eks/aws |
| terraform-aws-modules/iam/aws (IRSA submodule) | ~> 5.50 | https://registry.terraform.io/modules/terraform-aws-modules/iam/aws |
| Argo CD Helm Chart | 7.7.16 | https://argoproj.github.io/argo-helm |
| Argo CD | 2.13.x | https://github.com/argoproj/argo-cd |
