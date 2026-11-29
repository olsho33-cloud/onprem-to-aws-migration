variable "name_prefix" {
  description = "Resource name prefix"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "account_id" {
  description = "AWS account ID"
  type        = string
}

variable "migration_bucket_name" {
  description = "Migration S3 bucket name"
  type        = string
}

variable "migration_bucket_arn" {
  description = "Migration S3 bucket ARN"
  type        = string
}

variable "migration_repository_url" {
  description = "Migration ECR repository URL"
  type        = string
}

variable "migration_repository_arn" {
  description = "Migration ECR repository ARN"
  type        = string
}

variable "master_secret_arn" {
  description = "RDS managed master secret ARN"
  type        = string
}

variable "db_host" {
  description = "RDS hostname"
  type        = string
}

variable "db_port" {
  description = "RDS PostgreSQL port"
  type        = number
}

variable "db_name" {
  description = "Database name"
  type        = string
}

variable "image_tag" {
  description = "Migration worker image tag"
  type        = string
  default     = "v1"
}
