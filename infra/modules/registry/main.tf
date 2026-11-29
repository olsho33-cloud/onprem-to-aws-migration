# ==========================================
# 1. ECR Repository
# ==========================================

resource "aws_ecr_repository" "main" {
  # 애플리케이션과 마이그레이션 Repository 분리
  for_each = toset([
    "application",
    "migration"
  ])

  # variables.tf의 name_prefix 및 현재 항목 참조
  name = "${var.name_prefix}-${each.key}"

  # 동일 태그로 이미지 덮어쓰기 방지
  image_tag_mutability = "IMMUTABLE"

  # 실습 종료 시 이미지가 있어도 삭제 가능
  force_delete = var.force_delete

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name = "${var.name_prefix}-${each.key}"
  }
}

# ==========================================
# 2. ECR Lifecycle Policy
# ==========================================

resource "aws_ecr_lifecycle_policy" "main" {
  # aws_ecr_repository.main 전체 참조
  for_each = aws_ecr_repository.main

  # 현재 ECR Repository의 name 참조
  repository = each.value.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Remove old untagged images"

        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }

        action = {
          type = "expire"
        }
      }
    ]
  })
}
