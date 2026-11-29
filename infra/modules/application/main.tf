# ==========================================
# 1. CloudWatch Log Group
# ==========================================

resource "aws_cloudwatch_log_group" "main" {

  name = "/ecs/${var.name_prefix}/application"

  retention_in_days = 7

  tags = {
    Name = "${var.name_prefix}-application-logs"
  }
}

# ==========================================
# 2. ECS Task Definition
# ==========================================

resource "aws_ecs_task_definition" "main" {

  family = "${var.name_prefix}-application"

  requires_compatibilities = ["FARGATE"]

  network_mode = "awsvpc"

  cpu    = tostring(var.cpu)
  memory = tostring(var.memory)

  # iam.tf의 Execution Role ARN
  execution_role_arn = aws_iam_role.execution.arn

  # iam.tf의 Application Task Role ARN
  task_role_arn = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name = "application"

      # Registry Module의 Repository URL 및 이미지 태그
      image = "${var.repository_url}:${var.image_tag}"

      essential = true

      # Dockerfile의 Non-root 사용자
      user = "10001:10001"

      # Gunicorn 임시 파일 사용을 위해 writable 유지
      readonlyRootFilesystem = false

      linuxParameters = {
        capabilities = {
          drop = ["ALL"]
        }
      }

      portMappings = [
        {
          containerPort = var.container_port
          hostPort      = var.container_port
          protocol      = "tcp"
        }
      ]

      # ====================================
      # 일반 환경 변수
      # ====================================

      environment = [
        {
          name  = "APP_ENV"
          value = "aws"
        },
        {
          name  = "AWS_REGION"
          value = var.aws_region
        },
        {
          name  = "DB_HOST"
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
          name  = "DB_SSLMODE"
          value = "verify-full"
        },
        {
          name  = "DB_SSLROOTCERT"
          value = "/etc/ssl/certs/rds-global-bundle.pem"
        },
        {
          name  = "STORAGE_BACKEND"
          value = "s3"
        },
        {
          name  = "S3_BUCKET"
          value = var.application_bucket_name
        },
        {
          name  = "S3_PREFIX"
          value = "attachments"
        },
        {
          name  = "READ_ONLY"
          value = tostring(var.read_only)
        },
        {
          name  = "LOG_LEVEL"
          value = "INFO"
        }
      ]

      # ====================================
      # Secrets Manager 인증 정보 주입
      # ====================================

      secrets = [
        {
          name = "DB_USER"

          # Application Secret JSON의 username 키
          valueFrom = "${var.application_db_secret_arn}:username::"
        },
        {
          name = "DB_PASSWORD"

          # Application Secret JSON의 password 키
          valueFrom = "${var.application_db_secret_arn}:password::"
        }
      ]

      # ====================================
      # CloudWatch Logs
      # ====================================

      logConfiguration = {

        logDriver = "awslogs"

        options = {

          # 위에서 생성한 Log Group 이름
          "awslogs-group" = aws_cloudwatch_log_group.main.name

          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "app"
        }
      }
    }
  ])

  # IAM 정책 생성 이후 Task Definition 등록
  depends_on = [
    aws_iam_role_policy.execution,
    aws_iam_role_policy.task
  ]

  tags = {
    Name = "${var.name_prefix}-application"
  }
}

# ==========================================
# 3. ECS Service
# ==========================================

resource "aws_ecs_service" "main" {

  name = "${var.name_prefix}-application"

  # 기존 Migration Module의 ECS Cluster ARN
  cluster = var.cluster_arn

  # 위에서 생성한 Application Task Definition ARN
  task_definition = aws_ecs_task_definition.main.arn

  desired_count = var.desired_count

  launch_type      = "FARGATE"
  platform_version = "1.4.0"

  enable_execute_command = false

  health_check_grace_period_seconds = 90

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {

    # Network Module의 Private Application Subnet 목록
    subnets = var.private_app_subnet_ids

    # Security Module의 Application SG ID
    security_groups = [
      var.app_security_group_id
    ]

    # Public IP 할당 금지
    assign_public_ip = false
  }

  load_balancer {

    # alb.tf에서 생성한 Target Group ARN
    target_group_arn = aws_lb_target_group.main.arn

    # Task Definition 내부의 Container 이름
    container_name = "application"

    container_port = var.container_port
  }

  # ALB Listener 및 IAM 정책 생성 완료 후 Service 생성
  depends_on = [
    aws_lb_listener.http,
    aws_iam_role_policy.execution,
    aws_iam_role_policy.task
  ]

  tags = {
    Name = "${var.name_prefix}-application"
  }
}
