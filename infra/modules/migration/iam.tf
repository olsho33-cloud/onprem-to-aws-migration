# ==========================================
# 1. ECS Task Trust Policy
# ==========================================

data "aws_iam_policy_document" "ecs_assume_role" {
  statement {
    effect = "Allow"

    actions = [
      "sts:AssumeRole"
    ]

    principals {
      type = "Service"

      identifiers = [
        "ecs-tasks.amazonaws.com"
      ]
    }

    # 다른 AWS 계정에서의 역할 사용 방지
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"

      values = [
        "arn:aws:ecs:${var.aws_region}:${var.account_id}:*"
      ]
    }
  }
}

# ==========================================
# 2. Execution Role
# ==========================================

resource "aws_iam_role" "execution" {
  name = "${var.name_prefix}-migration-execution"

  # 위 data.aws_iam_policy_document.ecs_assume_role의
  # json 속성 참조
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

# ==========================================
# 3. Execution Role Policy
# ==========================================

resource "aws_iam_role_policy" "execution" {
  name = "migration-execution-policy"

  # aws_iam_role.execution의 id 참조
  role = aws_iam_role.execution.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ECRAuthorization"
        Effect = "Allow"
        Action = "ecr:GetAuthorizationToken"

        # GetAuthorizationToken은 리소스 범위 제한 불가
        Resource = "*"
      },
      {
        Sid    = "PullMigrationImage"
        Effect = "Allow"

        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]

        # Registry Module에서 전달받은
        # migration Repository ARN만 허용
        Resource = var.migration_repository_arn
      },
      {
        Sid    = "WriteMigrationLogs"
        Effect = "Allow"

        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]

        # main.tf의 aws_cloudwatch_log_group.main ARN 참조
        Resource = "${aws_cloudwatch_log_group.main.arn}:*"
      }
    ]
  })
}

# ==========================================
# 4. Migration Task Role
# ==========================================

resource "aws_iam_role" "task" {
  name = "${var.name_prefix}-migration-task"

  # 위 ECS Trust Policy의 json 참조
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

# ==========================================
# 5. Migration Task Policy
# ==========================================

resource "aws_iam_role_policy" "task" {
  name = "migration-task-policy"

  # aws_iam_role.task의 id 참조
  role = aws_iam_role.task.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ReadDatabaseBackups"
        Effect = "Allow"

        Action = [
          "s3:GetObject"
        ]

        # Storage Module에서 전달받은
        # migration 버킷의 database 경로만 접근 허용
        Resource = "${var.migration_bucket_arn}/database/*"
      },
      {
        Sid    = "ReadDatabaseMasterSecret"
        Effect = "Allow"

        Action = [
          "secretsmanager:GetSecretValue"
        ]

        # Database Module에서 전달받은
        # RDS 관리자 Secret ARN만 허용
        Resource = var.master_secret_arn
      }
    ]
  })
}
