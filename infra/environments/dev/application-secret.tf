# ==========================================
# 1. Application Database Secret
# ==========================================

resource "aws_secretsmanager_secret" "application_db" {
  # locals.tf의 name_prefix 참조
  name = "${local.name_prefix}/application/database"

  description = "Application PostgreSQL credentials"

  # 실습 종료 시 즉시 삭제 가능하도록 설정
  # 실제 운영 환경에서는 7~30일 복구 기간 권장
  recovery_window_in_days = 0

  tags = {
    Name = "${local.name_prefix}-application-db"
  }
}

# ==========================================
# 2. Migration Worker Secret Permission
# ==========================================

resource "aws_iam_role_policy" "migration_application_secret" {
  name = "configure-application-db-secret"

  # Migration Module의 task_role_arn Output 참조
  # IAM Role ARN에서 마지막 Role 이름 추출
  role = element(
    reverse(split("/", module.migration.task_role_arn)),
    0
  )

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ManageApplicationDatabaseSecret"
        Effect = "Allow"

        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:PutSecretValue"
        ]

        # 위에서 생성한 Application Secret ARN만 허용
        Resource = aws_secretsmanager_secret.application_db.arn
      }
    ]
  })
}

# ==========================================
# 3. Outputs
# ==========================================

output "application_db_secret_arn" {
  # 위 Application Secret의 ARN 참조
  # 비밀번호 자체는 출력하지 않음
  value = aws_secretsmanager_secret.application_db.arn
}
