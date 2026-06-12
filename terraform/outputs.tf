# -----------------------------------------------------------------------------
# Outputs – values needed by the Kubernetes / Argo CD layer
# -----------------------------------------------------------------------------

# ── VPC ──────────────────────────────────────────────────────────────────

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs (used by EKS node groups)"
  value       = module.vpc.private_subnets
}

output "public_subnet_ids" {
  description = "Public subnet IDs (used by load balancers)"
  value       = module.vpc.public_subnets
}

# ── EKS Cluster ──────────────────────────────────────────────────────────

output "cluster_name" {
  description = "EKS cluster name (use with `aws eks update-kubeconfig`)"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "EKS cluster API server endpoint"
  value       = module.eks.cluster_endpoint
}

output "cluster_oidc_issuer_url" {
  description = "OIDC issuer URL for the EKS cluster"
  value       = module.eks.cluster_oidc_issuer_url
}

output "oidc_provider_arn" {
  description = "IAM OIDC provider ARN"
  value       = module.eks.oidc_provider_arn
}

# ── Argo CD IAM Roles ───────────────────────────────────────────────────

output "argocd_controller_role_arn" {
  description = "IAM Role ARN for Argo CD Application Controller"
  value       = module.argocd_controller_irsa.iam_role_arn
}

output "argocd_server_role_arn" {
  description = "IAM Role ARN for Argo CD Server"
  value       = module.argocd_server_irsa.iam_role_arn
}

output "argocd_repo_server_role_arn" {
  description = "IAM Role ARN for Argo CD Repo Server"
  value       = module.argocd_repo_server_irsa.iam_role_arn
}

# ── ECR ──────────────────────────────────────────────────────────────────

output "ecr_repository_url" {
  description = "ECR repository URL for the guestbook app"
  value       = var.create_ecr_repository ? aws_ecr_repository.guestbook[0].repository_url : ""
}

# ── Quick-start Commands ─────────────────────────────────────────────────

output "kubeconfig_command" {
  description = "Command to update kubeconfig for the new cluster"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "argocd_helm_install_command" {
  description = "Helm command to install Argo CD with IRSA annotations"
  value = <<-EOT
    helm repo add argo https://argoproj.github.io/argo-helm && \
    helm repo update && \
    helm upgrade --install argocd argo/argo-cd \
      --namespace ${var.argocd_namespace} \
      --create-namespace \
      --set server.replicas=${var.argocd_server_replicas} \
      --set repoServer.replicas=${var.argocd_repo_server_replicas} \
      --set controller.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${module.argocd_controller_irsa.iam_role_arn}" \
      --set server.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${module.argocd_server_irsa.iam_role_arn}" \
      --set repoServer.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"="${module.argocd_repo_server_irsa.iam_role_arn}" \
      --version ${var.argocd_helm_chart_version}
  EOT
}

output "argocd_admin_password_command" {
  description = "Command to retrieve the initial Argo CD admin password"
  value       = "kubectl -n ${var.argocd_namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
}

output "argocd_port_forward_command" {
  description = "Command to port-forward the Argo CD server for local access"
  value       = "kubectl port-forward svc/argocd-server -n ${var.argocd_namespace} 8080:443"
}
