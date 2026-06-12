# -----------------------------------------------------------------------------
# ECR Repository – for Argo CD Image Updater demo
# Argo CD can watch ECR for new image tags and automatically update
# Application manifests (GitOps-driven continuous deployment).
# -----------------------------------------------------------------------------

resource "aws_ecr_repository" "guestbook" {
  count = var.create_ecr_repository ? 1 : 0

  name                 = var.ecr_repository_name
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-ecr-${var.ecr_repository_name}"
  })
}

resource "aws_ecr_lifecycle_policy" "guestbook" {
  count = var.create_ecr_repository ? 1 : 0

  repository = aws_ecr_repository.guestbook[0].name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep last 10 images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["v"]
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2
        description  = "Remove untagged images older than 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
