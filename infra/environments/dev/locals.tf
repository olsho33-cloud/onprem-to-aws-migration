locals {
  # variables.tf의 프로젝트명과 환경명 조합
  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
    Purpose     = "OnPremMigration"
  }
}
