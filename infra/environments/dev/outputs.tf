# ==========================================
# Network Outputs
# ==========================================

output "vpc_id" {
  # Network Module의 vpc_id 출력 참조
  value = module.network.vpc_id
}

output "public_subnet_ids" {
  # Network Module의 public_subnet_ids 출력 참조
  value = module.network.public_subnet_ids
}

output "private_app_subnet_ids" {
  # Network Module의 private_app_subnet_ids 출력 참조
  value = module.network.private_app_subnet_ids
}

output "private_db_subnet_ids" {
  # Network Module의 private_db_subnet_ids 출력 참조
  value = module.network.private_db_subnet_ids
}

output "private_app_route_table_id" {
  # Network Module의 Application Route Table 출력 참조
  value = module.network.private_app_route_table_id
}

output "private_db_route_table_id" {
  # Network Module의 Database Route Table 출력 참조
  value = module.network.private_db_route_table_id
}

output "availability_zones" {
  # Network Module의 availability_zones 출력 참조
  value = module.network.availability_zones
}

# ==========================================
# Security Outputs
# ==========================================

output "alb_security_group_id" {
  # Security Module의 ALB SG 출력 참조
  value = module.security.alb_security_group_id
}

output "app_security_group_id" {
  # Security Module의 Application SG 출력 참조
  value = module.security.app_security_group_id
}

output "db_security_group_id" {
  # Security Module의 Database SG 출력 참조
  value = module.security.db_security_group_id
}

output "migration_security_group_id" {
  # Security Module의 Migration SG 출력 참조
  value = module.security.migration_security_group_id
}
