# -----------------------------------------------------------------------------
# IAM Roles & Policies for Argo CD (IRSA)
#
# Argo CD may need AWS permissions for:
#   1. Pulling container images from private ECR registries
#   2. Accessing S3 buckets (for Helm chart storage or cross-cluster state)
#   3. Managing AWS resources via Argo CD Workflows / Crossplane
#
# This module creates IAM roles with OIDC trust scoped to Argo CD
# ServiceAccounts, following the principle of least privilege.
# -----------------------------------------------------------------------------

# ── 1. IAM Policy Document – ECR read access ────────────────────────────
# Allows Argo CD pods to pull images from ECR (for Image Updater or
# direct ECR integration).

data "aws_iam_policy_document" "argocd_ecr" {
  statement {
    sid    = "ECRReadAccess"
    effect = "Allow"
    actions = [
      "ecr:GetAuthorizationToken",
      "ecr:BatchCheckLayerAvailability",
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage",
      "ecr:DescribeImages",
      "ecr:DescribeRepositories",
      "ecr:ListImages",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "argocd_ecr" {
  name        = "${var.project_name}-argocd-ecr-policy"
  description = "Allows Argo CD to pull images from ECR"
  policy      = data.aws_iam_policy_document.argocd_ecr.json

  tags = local.common_tags
}

# ── 2. IAM Role for Argo CD Application Controller (IRSA) ──────────────
# The Application Controller is the core reconciliation engine that
# monitors Git state and applies changes to the cluster.

module "argocd_controller_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.50"

  role_name = "${var.project_name}-argocd-controller"

  attach_custom_iam_policy = true
  custom_iam_policy_arns   = {
    ecr = aws_iam_policy.argocd_ecr.arn
  }

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = [local.argocd_controller_sa]
    }
  }

  tags = local.common_tags
}

# ── 3. IAM Role for Argo CD Server (IRSA) ──────────────────────────────
# The Server component serves the UI and API. It may need ECR access
# for image tag resolution via the Argo CD Image Updater.

module "argocd_server_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.50"

  role_name = "${var.project_name}-argocd-server"

  attach_custom_iam_policy = true
  custom_iam_policy_arns   = {
    ecr = aws_iam_policy.argocd_ecr.arn
  }

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = [local.argocd_server_sa]
    }
  }

  tags = local.common_tags
}

# ── 4. IAM Role for Argo CD Repo Server (IRSA) ────────────────────────
# The Repo Server clones Git repositories and generates Kubernetes
# manifests. It may need ECR access for Helm charts referencing ECR images.

module "argocd_repo_server_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.50"

  role_name = "${var.project_name}-argocd-repo-server"

  attach_custom_iam_policy = true
  custom_iam_policy_arns   = {
    ecr = aws_iam_policy.argocd_ecr.arn
  }

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = [local.argocd_repo_server]
    }
  }

  tags = local.common_tags
}
