# ==========================================
# 공통 리소스 설정
# ==========================================

variable "name_prefix" {
  description = "Resource name prefix"
  type        = string
}

# ==========================================
# 네트워크 설정
# ==========================================

variable "private_db_subnet_ids" {
  description = "Private database subnet IDs"
  type        = list(string)

  validation {
    condition = (
      length(var.private_db_subnet_ids) >= 2 &&
      length(distinct(var.private_db_subnet_ids)) >= 2
    )

    error_message = "At least two distinct database subnets are required."
  }
}

variable "db_security_group_id" {
  description = "Database security group ID"
  type        = string
}

# ==========================================
# PostgreSQL 설정
# ==========================================

# [프로젝트별 수정] PostgreSQL 메이저 버전
variable "engine_version" {
  description = "PostgreSQL engine version"
  type        = string
  default     = "16"
}

# [프로젝트별 수정] Parameter Group Family
# PostgreSQL 메이저 버전과 일치해야 함
variable "parameter_group_family" {
  description = "RDS parameter group family"
  type        = string
  default     = "postgres16"
}

# [비용 관련 수정] DB 인스턴스 유형
variable "instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t4g.micro"
}

# [비용 관련 수정] 스토리지 용량
variable "allocated_storage" {
  description = "Allocated storage in GiB"
  type        = number
  default     = 20

  validation {
    condition     = var.allocated_storage >= 20
    error_message = "Storage must be at least 20 GiB."
  }
}

# [프로젝트별 수정] 데이터베이스 이름
variable "db_name" {
  description = "Initial database name"
  type        = string
  default     = "orders"
}

# [프로젝트별 수정] DB 관리자 계정
# 애플리케이션에서는 별도의 제한된 계정 사용 예정
variable "master_username" {
  description = "RDS master username"
  type        = string
  default     = "migration_admin"
}

# ==========================================
# 운영 및 비용 설정
# ==========================================

variable "multi_az" {
  description = "Enable Multi-AZ deployment"
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "Automated backup retention in days"
  type        = number
  default     = 1

  validation {
    condition = (
      var.backup_retention_period >= 0 &&
      var.backup_retention_period <= 35
    )

    error_message = "Backup retention must be between 0 and 35 days."
  }
}

variable "deletion_protection" {
  description = "Prevent accidental RDS deletion"
  type        = bool
  default     = false
}

variable "skip_final_snapshot" {
  description = "Skip final snapshot when deleting RDS"
  type        = bool
  default     = true
}
