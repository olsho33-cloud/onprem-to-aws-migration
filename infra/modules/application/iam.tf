# ==========================================
# 1. ECS Task Trust Policy
# ==========================================

data "aws_iam_policy_document" "ecs_assume_role" {

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }

    # 다른 AWS 계정의 Role 사용 방지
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

  name = "${var.name_prefix}-app-execution"

  # 위 IAM Policy Document의 JSON 참조
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

resource "aws_iam_role_policy" "execution" {

  name = "application-execution-policy"

  # 위에서 생성한 Execution Role ID
  role = aws_iam_role.execution.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid      = "ECRAuthentication"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "PullApplicationImage"
        Effect = "Allow"

        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]

        # Registry Module의 Application Repository ARN
        Resource = var.repository_arn
      },
      {
        Sid    = "WriteApplicationLogs"
        Effect = "Allow"

        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]

        # main.tf의 Application Log Group ARN
        Resource = "${aws_cloudwatch_log_group.main.arn}:*"
      },
      {
        Sid    = "ReadApplicationDatabaseSecret"
        Effect = "Allow"

        Action = [
          "secretsmanager:GetSecretValue"
        ]

        # Application Secret만 조회 허용
        # RDS Master Secret 접근은 허용하지 않음
        Resource = var.application_db_secret_arn
      }
    ]
  })
}

# ==========================================
# 3. Application Task Role
# ==========================================

resource "aws_iam_role" "task" {

  name = "${var.name_prefix}-app-task"

  # 동일한 ECS Task Trust Policy 사용
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

resource "aws_iam_role_policy" "task" {

  name = "application-task-policy"

  # 위 Application Task Role ID
  role = aws_iam_role.task.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ReadApplicationAttachments"
        Effect = "Allow"

        Action = [
          "s3:GetObject"
        ]

        # Storage Module의 Application Bucket ARN
        # attachments 경로만 접근 허용
        Resource = "${var.application_bucket_arn}/attachments/*"
      }
    ]
  })
}
