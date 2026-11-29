# ==========================================
# Storage Outputs
# ==========================================

output "migration_bucket_name" {
  # Storage Module의 migration 버킷 이름 참조
  value = module.storage.migration_bucket_name
}

output "application_bucket_name" {
  # Storage Module의 application 버킷 이름 참조
  value = module.storage.application_bucket_name
}

# ==========================================
# Registry Outputs
# ==========================================

output "migration_repository_url" {
  # Registry Module의 migration Repository URL 참조
  value = module.registry.migration_repository_url
}

output "application_repository_url" {
  # Registry Module의 application Repository URL 참조
  value = module.registry.application_repository_url
}

# ==========================================
# Migration Outputs
# ==========================================

output "ecs_cluster_name" {
  # Migration Module의 ECS Cluster 이름 참조
  value = module.migration.cluster_name
}

output "migration_task_definition_arn" {
  # Migration Module의 Task Definition ARN 참조
  value = module.migration.task_definition_arn
}

output "migration_task_role_arn" {
  # Migration Module의 Task Role ARN 참조
  value = module.migration.task_role_arn
}

output "migration_log_group_name" {
  # Migration Module의 CloudWatch Log Group 이름 참조
  value = module.migration.log_group_name
}
