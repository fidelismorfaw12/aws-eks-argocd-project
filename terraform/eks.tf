# -----------------------------------------------------------------------------
# EKS Cluster – using terraform-aws-modules/eks/aws
# Source : https://registry.terraform.io/modules/terraform-aws-modules/eks/aws
# -----------------------------------------------------------------------------

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version

  # ── Networking ─────────────────────────────────────────────────────────
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # ── Cluster Access ─────────────────────────────────────────────────────
  authentication_mode       = "API_AND_CONFIG_MAP"
  endpoint_public_access    = var.cluster_endpoint_public_access
  endpoint_private_access   = true

  # Allow the Terraform runner to administer the cluster
  enable_cluster_creator_admin_permissions = true

  # ── Cluster Logging ────────────────────────────────────────────────────
  enabled_log_types = ["audit", "api", "authenticator"]

  # ── Managed Node Groups ────────────────────────────────────────────────
  eks_managed_node_groups = {
    # Core platform node group — runs Argo CD, cert-manager, LB controller
    platform = {
      min_size       = var.node_group_min_size
      max_size       = var.node_group_max_size
      desired_size   = var.node_group_desired_size
      instance_types = var.node_group_instance_types
      capacity_type  = var.node_group_capacity_type

      labels = {
        workload = "platform"
      }

      tags = merge(local.common_tags, {
        Name = "${var.project_name}-platform-ng"
      })
    }

    # Application workloads node group
    applications = {
      min_size       = 1
      max_size       = 10
      desired_size   = 2
      instance_types = ["m6i.large"]
      capacity_type  = "SPOT"

      labels = {
        workload = "applications"
      }

      taints = {
        spot = {
          key    = "spot-instance"
          effect = "NO_SCHEDULE"
        }
      }

      tags = merge(local.common_tags, {
        Name = "${var.project_name}-apps-ng"
      })
    }
  }

  # ── OIDC Provider (required for IRSA) ──────────────────────────────────
  # Auto-created by the module — enables IAM Roles for Service Accounts

  tags = local.common_tags
}
