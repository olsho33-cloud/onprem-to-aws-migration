# ==========================================
# 1. 사용 가능한 Availability Zone 조회
# ==========================================

data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

# ==========================================
# 2. Network Module 호출
# ==========================================

module "network" {
  # infra/modules/network 디렉터리 참조
  source = "../../modules/network"

  # locals.tf의 name_prefix 참조
  name_prefix = local.name_prefix

  # variables.tf의 vpc_cidr 참조
  vpc_cidr = var.vpc_cidr

  # 위 data.aws_availability_zones.available의
  # names 속성에서 AZ 2개 선택
  availability_zones = slice(
    sort(data.aws_availability_zones.available.names),
    0,
    2
  )
}

# ==========================================
# 3. Security Module 호출
# ==========================================

module "security" {
  # infra/modules/security 디렉터리 참조
  source = "../../modules/security"

  # locals.tf의 name_prefix 참조
  name_prefix = local.name_prefix

  # Network Module의 outputs.tf에 정의된
  # output "vpc_id" 참조
  # Security Group을 생성된 VPC에 배치
  vpc_id = module.network.vpc_id

  # variables.tf의 허용 IP 목록 참조
  allowed_client_cidrs = var.allowed_client_cidrs
}
