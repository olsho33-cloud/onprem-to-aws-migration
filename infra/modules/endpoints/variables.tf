variable "name_prefix" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "private_app_subnet_ids" {
  type = list(string)
}

variable "private_app_route_table_id" {
  type = string
}

variable "app_security_group_id" {
  type = string
}

# Security Module에서 전달받는 Migration Worker SG ID
variable "migration_security_group_id" {
  type = string
}
