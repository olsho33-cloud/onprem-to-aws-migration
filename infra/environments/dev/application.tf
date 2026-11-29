module "application" {

  source = "../../modules/application"

  # locals.tf의 프로젝트 이름
  name_prefix = local.name_prefix

  aws_region = var.aws_region

  # storage.tf의 현재 AWS 계정 ID
  account_id = data.aws_caller_identity.current.account_id

  # ========================================
  # Network Module 참조
  # ========================================

  vpc_id = module.network.vpc_id

  public_subnet_ids = module.network.public_subnet_ids

  private_app_subnet_ids = module.network.private_app_subnet_ids

  # ========================================
  # Security Module 참조
  # ========================================

  alb_security_group_id = module.security.alb_security_group_id

  app_security_group_id = module.security.app_security_group_id

  # ========================================
  # 기존 ECS Cluster 참조
  # ========================================

  cluster_arn = module.migration.cluster_arn

  # ========================================
  # Registry Module 참조
  # ========================================

  repository_url = module.registry.application_repository_url

  repository_arn = module.registry.application_repository_arn

  image_tag = var.application_image_tag

  # ========================================
  # Storage Module 참조
  # ========================================

  application_bucket_name = module.storage.application_bucket_name

  application_bucket_arn = module.storage.application_bucket_arn

  # ========================================
  # Application Secret 참조
  # ========================================

  # application-secret.tf의 전용 Secret ARN
  application_db_secret_arn = aws_secretsmanager_secret.application_db.arn

  # ========================================
  # Database Module 참조
  # ========================================

  # RDS 주소만 사용하며 포트는 별도 전달
  db_host = module.database.db_address

  db_port = module.database.db_port

  db_name = module.database.db_name

  # ========================================
  # Application 설정
  # ========================================

  desired_count = var.application_desired_count

  read_only = var.application_read_only

  cpu    = 256
  memory = 512

  container_port = 8080

  # Private AWS 서비스 접근 환경이 완성된 후
  # Application Module 생성
  depends_on = [
    module.endpoints
  ]
}
