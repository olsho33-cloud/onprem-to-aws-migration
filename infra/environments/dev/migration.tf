variable "migration_image_tag" {
  description = "Migration worker image tag"
  type        = string
  default     = "v1"
}

module "migration" {
  # Migration Module 디렉터리 참조
  source = "../../modules/migration"

  # locals.tf의 name_prefix 참조
  name_prefix = local.name_prefix

  # variables.tf의 AWS 리전 참조
  aws_region = var.aws_region

  # storage.tf의 AWS 계정 정보 참조
  account_id = data.aws_caller_identity.current.account_id

  # Storage Module의 migration 버킷 출력 참조
  migration_bucket_name = module.storage.migration_bucket_name
  migration_bucket_arn  = module.storage.migration_bucket_arn

  # Registry Module의 migration Repository 출력 참조
  migration_repository_url = module.registry.migration_repository_url
  migration_repository_arn = module.registry.migration_repository_arn

  # Database Module의 관리자 Secret ARN 출력 참조
  master_secret_arn = module.database.master_secret_arn

  # Database Module의 RDS 주소, 포트, DB 이름 참조
  db_host = module.database.db_address
  db_port = module.database.db_port
  db_name = module.database.db_name

  # 상단 migration_image_tag 변수 참조
  image_tag = var.migration_image_tag
}

# ==========================================
# Migration Task HTTPS Outbound
# ==========================================

resource "aws_vpc_security_group_egress_rule" "migration_https" {
  # Security Module의 migration SG 출력 참조
  security_group_id = module.security.migration_security_group_id

  # ECR, S3, Secrets Manager, CloudWatch 접근
  cidr_ipv4 = "0.0.0.0/0"

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443

  description = "Temporary migration AWS API access"
}
