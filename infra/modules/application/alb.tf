# ==========================================
# 1. Application Load Balancer
# ==========================================

resource "aws_lb" "main" {

  name = "${var.name_prefix}-alb"

  internal           = false
  load_balancer_type = "application"

  # Security Module의 ALB SG ID
  security_groups = [
    var.alb_security_group_id
  ]

  # Network Module의 Public Subnet 2개
  subnets = var.public_subnet_ids

  enable_deletion_protection = false

  # 비정상 HTTP Header 제거
  drop_invalid_header_fields = true

  tags = {
    Name = "${var.name_prefix}-alb"
  }
}

# ==========================================
# 2. Target Group
# ==========================================

resource "aws_lb_target_group" "main" {

  name = "${var.name_prefix}-app-tg"

  # Flask 컨테이너의 서비스 포트
  port = var.container_port

  protocol = "HTTP"

  # Fargate awsvpc 모드는 IP Target 사용
  target_type = "ip"

  # Network Module의 VPC ID
  vpc_id = var.vpc_id

  deregistration_delay = 30

  health_check {
    enabled = true

    # DB 연결까지 검증하는 Flask Endpoint
    path = "/ready"

    protocol = "HTTP"
    port     = "traffic-port"

    matcher = "200"

    interval            = 30
    timeout             = 10
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = {
    Name = "${var.name_prefix}-app-tg"
  }
}

# ==========================================
# 3. HTTP Listener
# ==========================================

resource "aws_lb_listener" "http" {

  # 위에서 생성한 ALB ARN
  load_balancer_arn = aws_lb.main.arn

  port     = 80
  protocol = "HTTP"

  default_action {
    type = "forward"

    # 위에서 생성한 Target Group ARN
    target_group_arn = aws_lb_target_group.main.arn
  }
}
