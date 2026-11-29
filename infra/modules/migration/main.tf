# ==========================================
# 1. ECS Cluster
# ==========================================

resource "aws_ecs_cluster" "main" {
  name = "${var.name_prefix}-cluster"

  # 추가 모니터링 비용 방지
  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  tags = {
    Name = "${var.name_prefix}-cluster"
  }
}

# ==========================================
# 2. CloudWatch Log Group
# ==========================================

resource "aws_cloudwatch_log_group" "main" {
  name = "/ecs/${var.name_prefix}/migration"

  # 실습 로그 장기 보관 방지
  retention_in_days = 7
}

# ==========================================
# 3. ECS Task Definition
# ==========================================

resource "aws_ecs_task_definition" "main" {
  family = "${var.name_prefix}-migration"

  requires_compatibilities = ["FARGATE"]

  network_mode = "awsvpc"

  # 0.25 vCPU / 0.5 GiB
  cpu    = "256"
  memory = "512"

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  # iam.tf의 aws_iam_role.execution ARN 참조
  execution_role_arn = aws_iam_role.execution.arn

  # iam.tf의 aws_iam_role.task ARN 참조
  task_role_arn = aws_iam_role.task.arn

  container_definitions = jsonencode([
    {
      name = "migration"

      # Registry Module에서 전달받은 ECR URL과
      # variables.tf의 image_tag 조합
      image = "${var.migration_repository_url}:${var.image_tag}"

      essential = true

      user = "10001:10001"

      # 작업용 임시 파일 저장을 위해 쓰기 허용
      readonlyRootFilesystem = false

      linuxParameters = {
        capabilities = {
          drop = ["ALL"]
        }
      }

      environment = [
        {
          name  = "AWS_REGION"
          value = var.aws_region
        },
        {
          name = "MIGRATION_BUCKET"

          # Storage Module에서 전달받은 버킷 이름
          value = var.migration_bucket_name
        },
        {
          name = "DB_HOST"

          # Database Module에서 전달받은 RDS 주소
          value = var.db_host
        },
        {
          name  = "DB_PORT"
          value = tostring(var.db_port)
        },
        {
          name  = "DB_NAME"
          value = var.db_name
        },
        {
          name = "DB_SECRET_ARN"

          # Database Module에서 전달받은 Secret ARN
          # 비밀번호 자체를 Task Definition에 저장하지 않음
          value = var.master_secret_arn
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          # 위 aws_cloudwatch_log_group.main 이름 참조
          awslogs-group = aws_cloudwatch_log_group.main.name

          awslogs-region        = var.aws_region
          awslogs-stream-prefix = "worker"
        }
      }
    }
  ])

  # IAM 정책 연결 완료 후 Task Definition 등록
  depends_on = [
    aws_iam_role_policy.execution,
    aws_iam_role_policy.task
  ]
}
