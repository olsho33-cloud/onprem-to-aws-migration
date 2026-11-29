variable "name_prefix" {
  description = "Resource name prefix"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID from network module"
  type        = string
}

variable "allowed_client_cidrs" {
  description = "Allowed ALB client CIDRs"
  type        = list(string)
}
