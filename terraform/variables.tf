# -----------------------------------------------------------------------------
# Global Variables
# -----------------------------------------------------------------------------

variable "aws_region" {
  description = "AWS region to deploy all resources into"
  type        = string
  default     = "us-east-1"
}

variable "aws_account_id" {
  description = "AWS Account ID. Auto-detected if left empty."
  type        = string
  default     = ""
}

variable "project_name" {
  description = "Project name used as a prefix for all resources"
  type        = string
  default     = "eks-argocd"
}

variable "environment" {
  description = "Environment name (dev, staging, production)"
  type        = string
  default     = "dev"
}

# ── VPC Variables ────────────────────────────────────────────────────────────

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "List of availability zones for subnets"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b", "us-east-1c"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets (EKS worker nodes)"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets (load balancers, NAT)"
  type        = list(string)
  default     = ["10.0.101.0/24", "10.0.102.0/24", "10.0.103.0/24"]
}

variable "single_nat_gateway" {
  description = "Use a single NAT Gateway to reduce costs (set false for production HA)"
  type        = bool
  default     = true
}

# ── EKS Variables ────────────────────────────────────────────────────────────

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
  default     = "argocd-cluster"
}

variable "cluster_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
  default     = "1.31"
}

variable "cluster_endpoint_public_access" {
  description = "Enable public API server endpoint (true for dev, false for production)"
  type        = bool
  default     = true
}

# ── Node Group Variables ─────────────────────────────────────────────────────

variable "node_group_desired_size" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 3
}

variable "node_group_min_size" {
  description = "Minimum number of worker nodes"
  type        = number
  default     = 2
}

variable "node_group_max_size" {
  description = "Maximum number of worker nodes"
  type        = number
  default     = 6
}

variable "node_group_instance_types" {
  description = "EC2 instance types for the EKS managed node group"
  type        = list(string)
  default     = ["m6i.large"]
}

variable "node_group_capacity_type" {
  description = "Capacity type for the node group: ON_DEMAND or SPOT"
  type        = string
  default     = "ON_DEMAND"
}

# ── Argo CD Variables ────────────────────────────────────────────────────────

variable "argocd_namespace" {
  description = "Kubernetes namespace for Argo CD"
  type        = string
  default     = "argocd"
}

variable "argocd_helm_chart_version" {
  description = "Helm chart version for Argo CD"
  type        = string
  default     = "7.7.16"
}

variable "argocd_server_replicas" {
  description = "Number of Argo CD server replicas (2+ for HA)"
  type        = number
  default     = 2
}

variable "argocd_repo_server_replicas" {
  description = "Number of Argo CD repo server replicas (2+ for HA)"
  type        = number
  default     = 2
}

# ── Argo CD IAM / ECR Variables ──────────────────────────────────────────────

variable "argocd_service_account_name" {
  description = "Kubernetes ServiceAccount name for Argo CD"
  type        = string
  default     = "argocd-application-controller"
}

variable "create_ecr_repository" {
  description = "Create an ECR repository for Argo CD image pulling demo"
  type        = bool
  default     = true
}

variable "ecr_repository_name" {
  description = "Name of the ECR repository to create"
  type        = string
  default     = "guestbook"
}

# ── Git Repository Variables ─────────────────────────────────────────────────

variable "git_repo_url" {
  description = "Git repository URL for Argo CD to watch (change to your own repo)"
  type        = string
  default     = "https://github.com/argoproj/argocd-example-apps.git"
}

variable "git_revision" {
  description = "Git branch or tag to watch"
  type        = string
  default     = "HEAD"
}
