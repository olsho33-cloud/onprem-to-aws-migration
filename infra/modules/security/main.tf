# ==========================================
# 1. Security Group 생성
# ==========================================

resource "aws_security_group" "alb" {
  name_prefix = "${var.name_prefix}-alb-"
  description = "ALB security group"

  # Network Module에서 전달받은 VPC ID 참조
  vpc_id = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-alb-sg"
  }
}

resource "aws_security_group" "app" {
  name_prefix = "${var.name_prefix}-app-"
  description = "ECS application security group"

  # Network Module에서 전달받은 VPC ID 참조
  vpc_id = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-app-sg"
  }
}

resource "aws_security_group" "db" {
  name_prefix = "${var.name_prefix}-db-"
  description = "RDS database security group"

  # Network Module에서 전달받은 VPC ID 참조
  vpc_id = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-db-sg"
  }
}

resource "aws_security_group" "migration" {
  name_prefix = "${var.name_prefix}-migration-"
  description = "Temporary migration workload security group"

  # Network Module에서 전달받은 VPC ID 참조
  vpc_id = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-migration-sg"
  }
}

# ==========================================
# 2. ALB Inbound
# ==========================================

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  # 허용된 IP 목록만큼 규칙 생성
  for_each = toset(var.allowed_client_cidrs)

  # aws_security_group.alb의 id 참조
  security_group_id = aws_security_group.alb.id

  # 현재 반복 중인 허용 CIDR 참조
  cidr_ipv4 = each.value

  ip_protocol = "tcp"
  from_port   = 80
  to_port     = 80

  description = "HTTP from approved client"
}

# ==========================================
# 3. ALB -> ECS
# ==========================================

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  # 출발지: aws_security_group.alb의 id 참조
  security_group_id = aws_security_group.alb.id

  # 목적지: aws_security_group.app의 id 참조
  referenced_security_group_id = aws_security_group.app.id

  ip_protocol = "tcp"
  from_port   = 8080
  to_port     = 8080

  description = "ALB to ECS application"
}

resource "aws_vpc_security_group_ingress_rule" "app_from_alb" {
  # 접근 대상: aws_security_group.app의 id 참조
  security_group_id = aws_security_group.app.id

  # 접근 허용 출발지: aws_security_group.alb의 id 참조
  referenced_security_group_id = aws_security_group.alb.id

  ip_protocol = "tcp"
  from_port   = 8080
  to_port     = 8080

  description = "Application traffic from ALB"
}

# ==========================================
# 4. ECS -> RDS
# ==========================================

resource "aws_vpc_security_group_egress_rule" "app_to_db" {
  # 출발지: aws_security_group.app의 id 참조
  security_group_id = aws_security_group.app.id

  # 목적지: aws_security_group.db의 id 참조
  referenced_security_group_id = aws_security_group.db.id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432

  description = "Application to PostgreSQL"
}

resource "aws_vpc_security_group_ingress_rule" "db_from_app" {
  # 접근 대상: aws_security_group.db의 id 참조
  security_group_id = aws_security_group.db.id

  # 접근 허용 출발지: aws_security_group.app의 id 참조
  referenced_security_group_id = aws_security_group.app.id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432

  description = "PostgreSQL from application"
}

# ==========================================
# 5. Migration Workload -> RDS
# ==========================================

resource "aws_vpc_security_group_egress_rule" "migration_to_db" {
  # 출발지: aws_security_group.migration의 id 참조
  security_group_id = aws_security_group.migration.id

  # 목적지: aws_security_group.db의 id 참조
  referenced_security_group_id = aws_security_group.db.id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432

  description = "Migration workload to PostgreSQL"
}

resource "aws_vpc_security_group_ingress_rule" "db_from_migration" {
  # 접근 대상: aws_security_group.db의 id 참조
  security_group_id = aws_security_group.db.id

  # 접근 허용 출발지: aws_security_group.migration의 id 참조
  referenced_security_group_id = aws_security_group.migration.id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432

  description = "PostgreSQL from migration workload"
}

# AWS 서비스 접근을 위한 HTTPS Outbound 규칙은
# NAT Gateway 또는 VPC Endpoint 방식 결정 후 추가
