# ==========================================
# 1. Interface Endpoint 서비스 목록
# ==========================================

locals {
  interface_services = toset([
    "ecr.api",
    "ecr.dkr",
    "logs",
    "secretsmanager"
  ])
}

# ==========================================
# 2. Endpoint Security Group
# ==========================================

resource "aws_security_group" "endpoint" {
  name_prefix = "${var.name_prefix}-endpoint-"

  description = "Private AWS service endpoints"

  # Root Module에서 전달받은 Network Module의 VPC ID
  vpc_id = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-endpoint-sg"
  }
}

# Application SG에서 Endpoint로 HTTPS 접근 허용
resource "aws_vpc_security_group_ingress_rule" "endpoint_from_app" {

  # 위에서 생성한 Endpoint SG의 ID
  security_group_id = aws_security_group.endpoint.id

  # Security Module에서 전달받은 Application SG ID
  referenced_security_group_id = var.app_security_group_id

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443

  description = "HTTPS from application tasks"
}

# Application SG의 HTTPS Outbound 허용
resource "aws_vpc_security_group_egress_rule" "app_to_endpoint" {

  # 기존 Application SG에 Outbound 규칙 추가
  security_group_id = var.app_security_group_id

  # 위에서 생성한 Endpoint SG를 목적지로 지정
  referenced_security_group_id = aws_security_group.endpoint.id

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443

  description = "HTTPS to private AWS endpoints"
}

# ==========================================
# 3. Interface VPC Endpoints
# ==========================================

resource "aws_vpc_endpoint" "interface" {

  # locals의 서비스 목록을 반복하여 4개 생성
  for_each = local.interface_services

  # Network Module의 VPC ID
  vpc_id = var.vpc_id

  service_name = "com.amazonaws.${var.aws_region}.${each.key}"

  vpc_endpoint_type = "Interface"

  # 실습 비용 절감을 위해 첫 번째 AZ에만 배치
  # 운영 환경에서는 전체 Private App Subnet 사용 권장
  subnet_ids = [
    var.private_app_subnet_ids[0]
  ]

  # 위에서 생성한 Endpoint SG 연결
  security_group_ids = [
    aws_security_group.endpoint.id
  ]

  # 기존 AWS 서비스 DNS 이름으로 사설 연결
  private_dns_enabled = true

  tags = {
    Name = "${var.name_prefix}-${replace(each.key, ".", "-")}-endpoint"
  }
}

# ==========================================
# 4. S3 Gateway Endpoint
# ==========================================

resource "aws_vpc_endpoint" "s3" {

  # Network Module의 VPC ID
  vpc_id = var.vpc_id

  service_name = "com.amazonaws.${var.aws_region}.s3"

  vpc_endpoint_type = "Gateway"

  # Private Application Route Table에
  # S3 Prefix List 목적지 경로를 자동 추가
  route_table_ids = [
    var.private_app_route_table_id
  ]

  tags = {
    Name = "${var.name_prefix}-s3-endpoint"
  }
}

# ==========================================
# 5. Application → S3 HTTPS 허용
# ==========================================

resource "aws_vpc_security_group_egress_rule" "app_to_s3" {

  # 기존 Application SG
  security_group_id = var.app_security_group_id

  # 위 S3 Gateway Endpoint의 AWS 관리형 Prefix List ID
  prefix_list_id = aws_vpc_endpoint.s3.prefix_list_id

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443

  description = "HTTPS to regional S3"
}

# ==========================================
# Migration Worker → Interface Endpoint
# ==========================================

resource "aws_vpc_security_group_ingress_rule" "endpoint_from_migration" {

  # 같은 파일의 aws_security_group.endpoint에서
  # 생성한 Endpoint Security Group ID 참조
  security_group_id = aws_security_group.endpoint.id

  # Root Module을 통해 전달받은
  # Security Module의 Migration SG ID 참조
  referenced_security_group_id = var.migration_security_group_id

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443

  description = "HTTPS from migration tasks"
}
