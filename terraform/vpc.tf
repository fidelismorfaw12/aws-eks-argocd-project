# -----------------------------------------------------------------------------
# VPC – using terraform-aws-modules/vpc/aws
# Source : https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws
# -----------------------------------------------------------------------------

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "${var.project_name}-vpc"
  cidr = var.vpc_cidr

  azs             = var.availability_zones
  private_subnets = var.private_subnet_cidrs
  public_subnets  = var.public_subnet_cidrs

  # ── NAT Gateway ────────────────────────────────────────────────────────
  enable_nat_gateway     = true
  single_nat_gateway     = var.single_nat_gateway
  one_nat_gateway_per_az = !var.single_nat_gateway

  # ── DNS (required by EKS) ─────────────────────────────────────────────
  enable_dns_hostnames = true
  enable_dns_support   = true

  # ── Subnet tags for Kubernetes AWS Load Balancer Controller ────────────
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = "1"
  }

  public_subnet_tags = {
    "kubernetes.io/role/elb" = "1"
  }

  tags = local.common_tags
}
