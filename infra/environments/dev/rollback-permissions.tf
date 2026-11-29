# Reverse Migration을 수행할 때만 활성화
variable "enable_rollback_export" {
  type    = bool
  default = false
}

resource "aws_iam_role_policy" "migration_export" {

  count = var.enable_rollback_export ? 1 : 0

  name = "${local.name_prefix}-migration-export"

  # Migration Module의 Task Role ARN에서 Role 이름 추출
  role = element(
    reverse(split("/", module.migration.task_role_arn)),
    0
  )

  policy = jsonencode({

    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "WriteRollbackBackups"
        Effect = "Allow"

        Action = [
          "s3:PutObject",
          "s3:AbortMultipartUpload"
        ]

        # Storage Module의 Migration Bucket ARN 참조
        Resource = [
          "${module.storage.migration_bucket_arn}/rollback/*"
        ]
      }
    ]
  })
}
