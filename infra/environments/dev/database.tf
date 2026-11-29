module "database" {

  # infra/modules/database 디렉터리 참조
  source = "../../modules/database"

  # locals.tf의 name_prefix 참조
  name_prefix = local.name_prefix

  # Network Module의 outputs.tf에 정의된
  # private_db_subnet_ids 출력 참조
  # RDS를 기존 Private DB Subnet에 배치
  private_db_subnet_ids = module.network.private_db_subnet_ids

  # Security Module의 outputs.tf에 정의된
  # db_security_group_id 출력 참조
  # 기존 RDS 전용 Security Group 연결
  db_security_group_id = module.security.db_security_group_id

  # database-variables.tf의 변수 참조
  engine_version = var.db_engine_version

  # PostgreSQL 16 -> postgres16
  parameter_group_family = "postgres${split(".", var.db_engine_version)[0]}"

  instance_class    = var.db_instance_class
  allocated_storage = var.db_allocated_storage

  db_name         = var.db_name
  master_username = "migration_admin"

  multi_az                = var.db_multi_az
  backup_retention_period = var.db_backup_retention_period
  deletion_protection     = var.db_deletion_protection
  skip_final_snapshot     = var.db_skip_final_snapshot
}
