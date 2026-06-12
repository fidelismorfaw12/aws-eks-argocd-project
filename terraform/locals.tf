# -----------------------------------------------------------------------------
# Locals – derived values used across modules
# -----------------------------------------------------------------------------

data "aws_caller_identity" "current" {}

locals {
  account_id = var.aws_account_id != "" ? var.aws_account_id : data.aws_caller_identity.current.account_id

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
  }

  # Argo CD service account references for IRSA
  argocd_controller_sa = "${var.argocd_namespace}:${var.argocd_service_account_name}"
  argocd_server_sa     = "${var.argocd_namespace}:argocd-server"
  argocd_repo_server   = "${var.argocd_namespace}:argocd-repo-server"
}
